// Lagopus Optics — Mesh Surface CDF Sampler & Dual-Face Refractive Crystal Shading

struct MeshTri {
  a: vec4f,          // xyz: vertex A, w: mat_id
  b: vec4f,          // xyz: vertex B, w: tri_area
  c: vec4f,          // xyz: vertex C, w: roughness
  normal_cdf: vec4f, // xyz: face normal, w: cumulative area CDF in (0, 1]
};

@group(2) @binding(2) var mesh_front_tex: texture_2d<f32>;
@group(2) @binding(3) var mesh_back_tex: texture_2d<f32>;
@group(2) @binding(4) var mesh_id_tex: texture_2d<f32>;
@group(3) @binding(0) var<storage, read> mesh_triangles: array<MeshTri>;

struct SurfaceSample {
  pos: vec3f,
  normal: vec3f,
  mat_id: f32,
};

fn mesh_rot_y(p: vec3f, a: f32) -> vec3f {
  let c = cos(a);
  let s = sin(a);
  return vec3f(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);
}

fn mesh_rot_x(p: vec3f, a: f32) -> vec3f {
  let c = cos(a);
  let s = sin(a);
  return vec3f(p.x, c * p.y - s * p.z, s * p.y + c * p.z);
}

// O(log M) binary search over triangle area CDF for uniform GPU mesh surface sampling
fn sample_mesh_surface(u_cdf: f32, u1: f32, u2: f32, apply_showcase_rot: bool) -> SurfaceSample {
  let tri_count = arrayLength(&mesh_triangles);
  var lo = 0u;
  var hi = select(0u, tri_count - 1u, tri_count > 1u);
  for (var iter = 0u; iter < 16u; iter++) {
    if (lo >= hi) {
      break;
    }
    let mid = (lo + hi) >> 1u;
    if (mesh_triangles[mid].normal_cdf.w < u_cdf) {
      lo = mid + 1u;
    } else {
      hi = mid;
    }
  }
  let tri = mesh_triangles[lo];
  let su = sqrt(clamp(u1, 0.0, 1.0));
  let b0 = 1.0 - su;
  let b1 = su * (1.0 - clamp(u2, 0.0, 1.0));
  let b2 = su * clamp(u2, 0.0, 1.0);
  var pos = tri.a.xyz * b0 + tri.b.xyz * b1 + tri.c.xyz * b2;
  var n = normalize(tri.normal_cdf.xyz);
  if (apply_showcase_rot) {
    let ang_y = frame.time * 0.28;
    let ang_x = sin(frame.time * 0.19) * 0.18;
    pos = mesh_rot_x(mesh_rot_y(pos, ang_y), ang_x);
    n = normalize(mesh_rot_x(mesh_rot_y(n, ang_y), ang_x));
  }
  return SurfaceSample(pos, n, tri.a.w);
}

struct MeshRefractResult {
  hit: bool,
  color: vec3f,
  thickness: f32,
  mat_id: f32,
};

// Dual-Face Thickness Crystal Shader:
// Uses Front + Back G-Buffer normals & linear depth for two-interface chromatic refraction,
// Beer-Lambert volumetric color absorption, Total Internal Reflection (TIR), & mipmap frosting!
fn shade_refractive_mesh(
  uv: vec2f,
  ray_origin: vec3f,
  ray_dir: vec3f,
  base_ior: f32,
  dispersion: f32,
  roughness_ctrl: f32,
  absorb_tint: vec3f,
  t: f32
) -> MeshRefractResult {
  let id_info = textureSampleLevel(mesh_id_tex, scene_sampler, uv, 0.0);
  if (id_info.a < 0.5) {
    return MeshRefractResult(false, vec3f(0.0), 0.0, 0.0);
  }

  let front_nd = textureSampleLevel(mesh_front_tex, scene_sampler, uv, 0.0);
  let back_nd = textureSampleLevel(mesh_back_tex, scene_sampler, uv, 0.0);

  let n_front = normalize(front_nd.xyz + vec3f(0.0, 0.0001, 0.0));
  let r_front = front_nd.w;
  let has_back = length(back_nd.xyz) > 0.1;
  let n_back = select(-n_front, normalize(back_nd.xyz), has_back);
  let r_back = select(r_front + 0.18, back_nd.w, has_back);

  let thickness = clamp((r_back - r_front) * frame.look_distance, 6.0, 320.0);
  let view_dir = -ray_dir;
  let ndotv = max(dot(n_front, view_dir), 0.0);
  let fresnel = fresnel_schlick(ndotv, 0.05);

  // Reconstruct approximate world entry position along the camera ray
  let denom_f = max(dot(ray_dir, frame.forward), 0.05);
  let t_entry = (r_front + frame.cone_back_scale) * frame.look_distance / denom_f;
  let p_entry = ray_origin + ray_dir * max(t_entry, 1.0);

  // Mipmap level driven by roughness & physical thickness for realistic frosted crystal!
  let mip_level = clamp(roughness_ctrl * 2.8 + (thickness / 320.0) * roughness_ctrl * 1.4, 0.0, 3.0);

  // 3-wavelength two-interface chromatic refraction (Front entry -> internal travel -> Back exit/TIR)
  var refr_rgb = vec3f(0.0);
  let iors = array<f32, 3>(
    max(1.02, base_ior - dispersion * 0.09),
    max(1.02, base_ior),
    max(1.02, base_ior + dispersion * 0.11)
  );

  for (var c = 0u; c < 3u; c++) {
    let ior_c = iors[c];
    let enter_step = step_dielectric(ray_dir, n_front, ior_c);
    let p_exit = p_entry + enter_step.dir * thickness;
    let exit_step = step_dielectric(enter_step.dir, n_back, ior_c);

    var channel_val = 0.0;
    if (exit_step.refracted) {
      let sample_uv = clamp(world_to_uv(p_exit + exit_step.dir * 200.0), vec2f(0.002), vec2f(0.998));
      let bg = textureSampleLevel(scene_tex, scene_sampler, sample_uv, mip_level);
      let raw_c = select(select(bg.b, bg.g, c == 1u), bg.r, c == 0u);
      channel_val = raw_c / (1.0 + raw_c * 0.45) * 1.45;
    } else {
      // Total Internal Reflection (TIR) sparkling inside the sculpture facets!
      let tir_uv = clamp(world_to_uv(p_exit + exit_step.dir * 160.0), vec2f(0.002), vec2f(0.998));
      let bg = textureSampleLevel(scene_tex, scene_sampler, tir_uv, max(0.0, mip_level - 0.5));
      let raw_c = select(select(bg.b, bg.g, c == 1u), bg.r, c == 0u);
      let ap = apollonian_aura(p_exit * 0.7, t);
      let sparkle = exp(-ap.x * 4.0) * 0.55;
      channel_val = (raw_c / (1.0 + raw_c * 0.5)) * 1.15 + sparkle;
    }
    if (c == 0u) {
      refr_rgb.r = channel_val;
    } else if (c == 1u) {
      refr_rgb.g = channel_val;
    } else {
      refr_rgb.b = channel_val;
    }
  }

  // Beer-Lambert volumetric absorption: thick interior glows deep jewel tone, thin edges stay crystal clear
  let beer = exp(-absorb_tint * thickness * 0.011);
  let transmitted = (vec3f(0.03, 0.05, 0.11) + refr_rgb) * beer;

  // Reflections & dual artistic specular highlights
  let refl_dir = reflect(ray_dir, n_front);
  let refl_uv = clamp(world_to_uv(p_entry + refl_dir * 240.0), vec2f(0.002), vec2f(0.998));
  let raw_refl = textureSampleLevel(scene_tex, scene_sampler, refl_uv, mip_level * 0.6).rgb;
  let refl_col = raw_refl / (vec3f(1.0) + raw_refl * 0.55) * 0.95;

  let l1 = normalize(vec3f(0.52, 0.78, 0.42));
  let spec1 = pow(max(dot(n_front, normalize(l1 + view_dir)), 0.0), 96.0) * vec3f(1.15, 0.96, 0.85);
  let l2 = normalize(vec3f(-0.6, 0.35, -0.5));
  let spec2 = pow(max(dot(n_front, normalize(l2 + view_dir)), 0.0), 48.0) * vec3f(0.38, 0.85, 1.15) * 0.7;

  let rim_hue = fract(0.56 + (1.0 - ndotv) * 0.42 + id_info.r * 2.5 + t * 0.05);
  let rim = hsl_to_rgb(rim_hue, 0.9, 0.64) * pow(1.0 - ndotv, 2.6) * 1.15;

  let final_col = mix(transmitted, refl_col + vec3f(0.05, 0.08, 0.16), clamp(fresnel * 0.78, 0.0, 0.9))
    + rim + spec1 + spec2;

  return MeshRefractResult(true, final_col, thickness, id_info.r * 16.0);
}
