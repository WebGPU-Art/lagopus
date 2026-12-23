// Demo: 3D Hyperbolic Poincare Ball Honeycomb (H^3 Non-Euclidean Mirror Tessellation)
// Category: NON-EUC (Hyperbolic Geometry)
// Coxeter-Mobius hyperbolic inversions inside the unit Poincare ball with golden-sapphire cathedral ribs.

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

@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_out)) { return; }
  let fi = f32(idx);
  let th = hash11(fi * 1.29) * TAU;
  let ph = acos(clamp(hash11(fi * 2.47) * 2.0 - 1.0, -1.0, 1.0));
  let r = 225.0 + hash11(fi * 3.81) * 95.0;
  let p = vec3f(r * sin(ph) * cos(th), r * cos(ph), r * sin(ph) * sin(th));
  particles_out[idx] = Particle(vec4f(p, hash11(fi * 5.23)), vec4f(0.0, 0.0, 0.0, 1.0 + hash11(fi * 6.73) * 1.6));
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  var p = pt.pos.xyz;
  let r_xz = rot2(p.xz, dt * 0.14);
  let r_xy = rot2(vec2f(r_xz.x, p.y), dt * 0.06);
  pt.pos = vec4f(r_xy.x, r_xy.y, r_xz.y, pt.pos.w);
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
  let dist = max(proj.r + frame.cone_back_scale, 0.25);
  let sz = (0.0034 * pt.vel.w) / dist;
  out.position = vec4f(proj.ndc.xy + vec2f(c.x * sz * frame.viewport_ratio, c.y * sz), proj.ndc.z, 1.0);
  out.local_uv = c;
  out.color = mix(vec3f(0.98, 0.78, 0.34), vec3f(0.38, 0.72, 1.0), pt.pos.w) * 0.48;
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) { discard; }
  let g = exp(-d2 * 4.8);
  return vec4f(in.color * g, g * 0.42);
}

struct HypHit {
  dist: f32,
  folds: f32,
  cell_d: f32,
};

// 3D Hyperbolic Honeycomb inside the Poincare Ball (|q| < 1):
// Alternating octahedral Euclidean mirror folds + orthogonal hyperbolic sphere inversions!
fn hyperbolic_de(p_world: vec3f) -> HypHit {
  let ball_r = 205.0;
  let t = frame.time * 0.20 * p_speed();
  var q = p_world / ball_r;

  let r0 = rot2(q.xz, t * 0.42);
  q = vec3f(r0.x, q.y, r0.y);
  let r1 = rot2(q.yz, t * 0.26);
  q = vec3f(q.x, r1.x, r1.y);

  let r_ball = length(q);
  // Keep geometry cleanly bounded inside the Poincare boundary sphere
  let bound = r_ball - 0.96;
  if (bound > 0.28) {
    return HypHit(bound * ball_r, 0.0, 1.0);
  }

  // Hyperbolic sphere mirror center & radius orthogonal to the unit Poincare sphere (|c|^2 - R^2 = 1)
  let c_dist = p_curvature();
  let inv_c = normalize(vec3f(1.0, 1.0, 1.0)) * c_dist;
  let inv_r2 = max(c_dist * c_dist - 1.0, 0.12);

  var p = q;
  var scale: f32 = 1.0;
  var folds: f32 = 0.0;

  for (var i = 0u; i < 12u; i++) {
    // Octahedral symmetry folds
    p = abs(p);
    if (p.x < p.y) { let tmp = p.x; p.x = p.y; p.y = tmp; }
    if (p.y < p.z) { let tmp = p.y; p.y = p.z; p.z = tmp; }
    if (p.x < p.y) { let tmp = p.x; p.x = p.y; p.y = tmp; }

    // Hyperbolic inversion across the orthogonal mirror sphere
    let d_c = p - inv_c;
    let d2 = dot(d_c, d_c);
    if (d2 < inv_r2) {
      let k = inv_r2 / max(d2, 1e-4);
      p = inv_c + d_c * k;
      scale *= k;
      folds += 1.0;
    }
  }

  // Hyperbolic wireframe ribs + vertex jewels inside the fundamental domain
  let rib_thick = 0.036 * p_rib_width();
  let d_rib1 = length(p.yz) - rib_thick;
  let d_rib2 = length(vec2f(p.x - p.y, p.z)) * 0.7071 - rib_thick * 0.92;
  let d_node = length(p - vec3f(0.32, 0.32, 0.0)) - rib_thick * 1.95;
  let d_cell = min(min(d_rib1, d_rib2), d_node);

  let de = max(bound, (d_cell / max(scale, 1.0)) * 0.78);
  return HypHit(de * ball_r, folds / 12.0, clamp(d_node, 0.0, 1.0));
}

fn hyperbolic_normal(p: vec3f) -> vec3f {
  let e = vec2f(0.55, -0.55);
  return normalize(
    e.xyy * hyperbolic_de(p + e.xyy).dist +
    e.yyx * hyperbolic_de(p + e.yyx).dist +
    e.yxy * hyperbolic_de(p + e.yxy).dist +
    e.xxx * hyperbolic_de(p + e.xxx).dist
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
  let up = clamp(ray.dir.y * 0.5 + 0.5, 0.0, 1.0);
  let bg = mix(vec3f(0.010, 0.016, 0.036), vec3f(0.032, 0.048, 0.095), up);
  let particles = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;

  // Subtle translucent Poincare boundary sphere rim glow
  let b_t = max(dot(-ray.origin, ray.dir), 0.0);
  let b_closest = length(ray.origin + ray.dir * b_t);
  let boundary_rim = exp(-abs(b_closest - 205.0) * 0.14) * vec3f(0.32, 0.68, 1.0) * 0.35;

  var t: f32 = 30.0;
  var hit = false;
  var last = HypHit(999.0, 0.0, 1.0);
  var glow: f32 = 0.0;

  for (var s = 0u; s < 96u; s++) {
    let p = ray.origin + ray.dir * t;
    last = hyperbolic_de(p);
    glow += exp(-abs(last.dist) * 0.09) * 0.010;
    if (last.dist < 0.38) {
      hit = true;
      break;
    }
    t += clamp(last.dist * 0.80, 0.45, 36.0);
    if (t > 1650.0) { break; }
  }

  var col = bg + boundary_rim + vec3f(0.28, 0.56, 0.92) * glow * 0.42;
  if (hit) {
    let p = ray.origin + ray.dir * t;
    let n = hyperbolic_normal(p);
    let v = -ray.dir;
    let l1 = normalize(vec3f(0.62, 0.76, 0.48));
    let l2 = normalize(vec3f(-0.70, -0.35, 0.62));

    let diff1 = max(dot(n, l1), 0.0);
    let diff2 = max(dot(n, l2), 0.0);
    let spec = pow(max(dot(n, normalize(l1 + v)), 0.0), 64.0);
    let fres = fresnel_schlick(max(dot(n, v), 0.0), 0.16);

    let ao = clamp(
      0.34 + 0.36 * (hyperbolic_de(p + n * 4.0).dist / 4.0)
           + 0.30 * (hyperbolic_de(p + n * 11.0).dist / 11.0),
      0.16, 1.0
    );

    // Royal gilded brass -> celestial sapphire -> ice-white as hyperbolic fold depth increases!
    let gold = vec3f(0.95, 0.72, 0.28);
    let sapphire = vec3f(0.18, 0.46, 0.88);
    let ice = vec3f(0.76, 0.92, 1.0);
    let depth_t = clamp(last.folds * 1.45, 0.0, 1.0);
    let base = mix(mix(gold, sapphire, smoothstep(0.05, 0.55, depth_t)), ice, smoothstep(0.55, 1.0, depth_t));

    let lit = base * (0.22 + 0.85 * diff1 + 0.34 * diff2) * ao
            + vec3f(1.0, 0.94, 0.80) * spec * 0.85
            + mix(gold, ice, depth_t) * fres * 0.70;
    let fog = exp(-max(t - 420.0, 0.0) * 0.00085);
    col = mix(bg, lit, fog) + boundary_rim * 0.5;
  }

  col += particles * 0.72;
  return vec4f(aces_tonemap(col), 1.0);
}
