// Demo: Dyson Sphere Geodesic Megastructure 360 (Full 360° x 180° VR360 Interior Showcase)
// Category: VR360-SF (Omnidirectional Sci-Fi Architecture)
// Viewer floats inside a colossal 360° Dyson megastructure: counter-rotating gilded orbital rings,
// spherical geodesic solar-lattice dome wrapping all 360°, polar energy spires, and swirling star-plasma.

#import optics::frame
#import optics::params
#import optics::math
#import optics::sdf
#import optics::volume

struct Particle {
  pos: vec4f,
  vel: vec4f,
};

@group(1) @binding(0) var<storage, read> particles_in: array<Particle>;
@group(1) @binding(1) var<storage, read_write> particles_out: array<Particle>;
@group(2) @binding(0) var scene_sampler: sampler;
@group(2) @binding(1) var scene_tex: texture_2d<f32>;

fn viewer_eye_center() -> vec3f {
  return frame.camera_position - frame.cone_back_scale * frame.look_distance * frame.forward;
}

@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_out)) { return; }
  let fi = f32(idx);
  let lon = hash11(fi * 1.19) * TAU;
  let lat = asin(clamp(hash11(fi * 2.47) * 2.0 - 1.0, -1.0, 1.0));
  let r = 180.0 + hash11(fi * 3.83) * 340.0;
  let rel = vec3f(r * cos(lat) * cos(lon), r * sin(lat), r * cos(lat) * sin(lon));
  let eye = viewer_eye_center();
  particles_out[idx] = Particle(
    vec4f(eye + rel, hash11(fi * 5.21)),
    vec4f(r, lon, lat, 0.8 + hash11(fi * 6.73) * 1.6)
  );
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  let r = pt.vel.x;
  let omega = (0.14 + 0.12 * pt.pos.w) * select(-1.0, 1.0, pt.pos.w > 0.5);
  let next_lon = pt.vel.y + omega * dt;
  let lat = pt.vel.z + sin(frame.time * 0.3 + pt.pos.w * TAU) * 0.04 * dt;
  let rel = vec3f(r * cos(lat) * cos(next_lon), r * sin(lat), r * cos(lat) * sin(next_lon));
  pt.pos = vec4f(viewer_eye_center() + rel, pt.pos.w);
  pt.vel = vec4f(r, next_lon, clamp(lat, -1.48, 1.48), pt.vel.w);
  particles_out[idx] = pt;
}

struct ParticleVertOut {
  @builtin(position) position: vec4f,
  @location(0) local_uv: vec2f,
  @location(1) color: vec3f,
};

@vertex
fn particle_vert(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> ParticleVertOut {
  var out: ParticleVertOut;
  let pt = particles_in[iid];
  let proj = project_point(pt.pos.xyz);
  if (!proj.visible) {
    out.position = vec4f(2.0, 2.0, 2.0, 1.0);
    out.local_uv = vec2f(0.0);
    out.color = vec3f(0.0);
    return out;
  }
  let corners = array<vec2f, 6>(
    vec2f(-1.0, -1.0), vec2f(1.0, -1.0), vec2f(-1.0, 1.0),
    vec2f(-1.0, 1.0), vec2f(1.0, -1.0), vec2f(1.0, 1.0)
  );
  let c = corners[vid % 6u];
  let dist = max(proj.r + frame.cone_back_scale, 0.35);
  let sz = (0.0038 * pt.vel.w) / dist;
  out.position = vec4f(proj.ndc.xy + vec2f(c.x * sz * frame.viewport_ratio, c.y * sz), proj.ndc.z, 1.0);
  out.local_uv = c;
  out.color = mix(vec3f(0.24, 0.86, 1.0), vec3f(1.0, 0.74, 0.28), pt.pos.w) * 0.58;
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) { discard; }
  let g = exp(-d2 * 4.5);
  return vec4f(in.color * g, g * 0.45);
}

struct DysonHit {
  dist: f32,
  mat_id: f32, // 0: outer dome, 1: golden ring, 2: energy conduit
  detail: f32,
};

fn sd_torus_local(p: vec3f, major_r: f32, minor_r: f32) -> f32 {
  let q = vec2f(length(p.xz) - major_r, p.y);
  return length(q) - minor_r;
}

fn dyson_sdf(p_world: vec3f, eye: vec3f) -> DysonHit {
  let q = p_world - eye;
  let t = frame.time * 0.24 * p_speed();
  let r = length(q);

  // 1) Outer 360° Geodesic Dyson Shell wrapping the entire sphere at radius ~560
  let shell_r = 560.0;
  let dome_shell = abs(r - shell_r) - 16.0;
  let dir = q / max(r, 1.0);
  let freq = 7.0 * p_lattice_density();
  let grid = abs(sin(dir.x * freq) * cos(dir.y * freq) + sin(dir.y * freq) * cos(dir.z * freq) + sin(dir.z * freq) * cos(dir.x * freq));
  let dome_cut = max(dome_shell, 0.34 - grid) * 0.75;

  // 2) Three interlocking counter-rotating golden orbital megastructure rings surrounding 360°
  var p1 = q;
  let r1_xz = rot2(p1.xz, t * 0.55);
  p1 = vec3f(r1_xz.x, p1.y, r1_xz.y);
  let r1_xy = rot2(p1.xy, 0.38);
  p1 = vec3f(r1_xy.x, r1_xy.y, p1.z);
  let ring1 = sd_torus_local(p1, 310.0, 11.0 * p_ring_scale());

  var p2 = q;
  let r2_yz = rot2(p2.yz, -t * 0.42);
  p2 = vec3f(p2.x, r2_yz.x, r2_yz.y);
  let r2_xy = rot2(p2.xy, 1.15);
  p2 = vec3f(r2_xy.x, r2_xy.y, p2.z);
  let ring2 = sd_torus_local(p2, 385.0, 12.5 * p_ring_scale());

  var p3 = q;
  let r3_xz = rot2(p3.xz, -t * 0.30);
  p3 = vec3f(r3_xz.x, p3.y, r3_xz.y);
  let r3_yz = rot2(p3.yz, -0.78);
  p3 = vec3f(p3.x, r3_yz.x, r3_yz.y);
  let ring3 = sd_torus_local(p3, 455.0, 14.0 * p_ring_scale());

  let rings_d = min(ring1, min(ring2, ring3));

  // 3) Zenith & Nadir polar energy spires (rewarding looking straight UP and DOWN in VR360!)
  let spire_r = max(length(q.xz) - (16.0 + max(abs(q.y) - 240.0, 0.0) * 0.06), 210.0 - abs(q.y));

  var best_d = dome_cut;
  var mat_id: f32 = 0.0;
  var detail = grid;
  if (rings_d < best_d) {
    best_d = rings_d;
    mat_id = 1.0;
    detail = 0.5 + 0.5 * sin(atan2(p1.z, p1.x) * 24.0 + t * 2.0);
  }
  if (spire_r < best_d) {
    best_d = spire_r;
    mat_id = 2.0;
    detail = 0.5 + 0.5 * sin(q.y * 0.06 - t * 3.0);
  }
  return DysonHit(best_d, mat_id, detail);
}

fn dyson_normal(p: vec3f, eye: vec3f) -> vec3f {
  let e = vec2f(1.2, -1.2);
  return normalize(
    e.xyy * dyson_sdf(p + e.xyy, eye).dist +
    e.yyx * dyson_sdf(p + e.yyx, eye).dist +
    e.yxy * dyson_sdf(p + e.yxy, eye).dist +
    e.xxx * dyson_sdf(p + e.xxx, eye).dist
  );
}

struct FullscreenOut {
  @builtin(position) position: vec4f,
  @location(0) ndc: vec2f,
  @location(1) uv: vec2f,
};

@vertex
fn optics_vert(@builtin(vertex_index) vid: u32) -> FullscreenOut {
  let p = array<vec2f, 3>(vec2f(-1.0, -1.0), vec2f(3.0, -1.0), vec2f(-1.0, 3.0))[vid];
  return FullscreenOut(vec4f(p, 0.0, 1.0), p, vec2f(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5));
}

@fragment
fn optics_frag(in: FullscreenOut) -> @location(0) vec4f {
  let ray = compute_camera_ray(in.ndc);
  let eye = viewer_eye_center();
  let particles = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;

  // Full 360° cosmic nebula backdrop visible through the Dyson geodesic windows
  let d = ray.dir;
  let neb = 0.5 + 0.5 * sin(d.x * 5.0 + d.z * 4.0) * cos(d.y * 6.0 - d.x * 3.0);
  let bg = vec3f(0.012, 0.018, 0.042)
         + vec3f(0.05, 0.14, 0.26) * neb * (1.0 - abs(d.y) * 0.5)
         + vec3f(0.12, 0.05, 0.14) * (1.0 - neb) * 0.45;

  var t: f32 = 24.0;
  var hit = false;
  var last = DysonHit(999.0, 0.0, 0.0);
  var glow: f32 = 0.0;

  for (var s = 0u; s < 88u; s++) {
    let p = ray.origin + ray.dir * t;
    last = dyson_sdf(p, eye);
    glow += exp(-abs(last.dist) * 0.055) * 0.008;
    if (last.dist < 0.85) {
      hit = true;
      break;
    }
    t += clamp(last.dist * 0.82, 1.0, 48.0);
    if (t > 920.0) { break; }
  }

  var col = bg + vec3f(0.18, 0.68, 1.0) * glow * 0.45 * p_glow();
  if (hit) {
    let p = ray.origin + ray.dir * t;
    let n = dyson_normal(p, eye);
    let v = -ray.dir;
    let l1 = normalize(vec3f(0.3, 0.85, 0.4));
    let l2 = normalize(vec3f(-0.5, -0.75, -0.4));
    let diff = 0.24 + 0.78 * max(dot(n, l1), 0.0) + 0.42 * max(dot(n, l2), 0.0);
    let spec = pow(max(dot(n, normalize(l1 + v)), 0.0), 56.0);
    let fres = fresnel_schlick(max(dot(n, v), 0.0), 0.14);

    var base = vec3f(0.14, 0.20, 0.30);
    var emissive = vec3f(0.0);
    if (last.mat_id < 0.5) {
      // Geodesic dome: dark cobalt-titanium + glowing cyan solar cells
      base = mix(vec3f(0.10, 0.14, 0.24), vec3f(0.24, 0.56, 0.78), last.detail);
      emissive = vec3f(0.18, 0.82, 1.0) * smoothstep(0.32, 0.48, last.detail) * (0.45 * p_glow());
    } else if (last.mat_id < 1.5) {
      // Orbital rings: brushed antique gold + bright energy seam
      base = vec3f(0.88, 0.66, 0.28);
      emissive = vec3f(1.0, 0.78, 0.34) * smoothstep(0.75, 1.0, last.detail) * (0.65 * p_glow());
    } else {
      // Polar energy conduits: radiant plasma-cyan pillars
      base = vec3f(0.24, 0.68, 0.92);
      emissive = vec3f(0.32, 0.94, 1.0) * (0.65 + 0.45 * last.detail) * p_glow();
    }

    let lit = base * diff + vec3f(1.0, 0.94, 0.82) * spec * 0.72 + vec3f(0.42, 0.82, 1.0) * fres * 0.45 + emissive;
    let fog = exp(-max(t - 260.0, 0.0) * 0.0014);
    col = mix(bg, lit, fog);
  }

  col += particles * 0.78;
  return vec4f(aces_tonemap(col), 1.0);
}
