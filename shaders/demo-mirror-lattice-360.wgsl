// Demo: Omnidirectional Infinite Crystal Mirror Lattice 360 (Full 360° x 180° VR360 KIFS Showcase)
// Category: VR360-3D (Omnidirectional Crystal Lattice)
// Infinite 3D octahedral KIFS crystal-mirror architecture surrounding the viewer equally in all 6 directions (±X, ±Y, ±Z).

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
  let rel = vec3f(
    (hash11(fi * 1.13) - 0.5) * 760.0,
    (hash11(fi * 2.29) - 0.5) * 760.0,
    (hash11(fi * 3.47) - 0.5) * 760.0
  );
  particles_out[idx] = Particle(
    vec4f(viewer_eye_center() + rel, hash11(fi * 5.09)),
    vec4f(rel, 0.8 + hash11(fi * 6.43) * 1.5)
  );
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  var rel = pt.vel.xyz;
  let r_xz = rot2(rel.xz, dt * 0.08);
  rel = vec3f(r_xz.x, rel.y + sin(frame.time * 0.4 + pt.pos.w * TAU) * 12.0 * dt, r_xz.y);
  pt.pos = vec4f(viewer_eye_center() + rel, pt.pos.w);
  pt.vel = vec4f(rel, pt.vel.w);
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
  let sz = (0.0036 * pt.vel.w) / dist;
  out.position = vec4f(proj.ndc.xy + vec2f(c.x * sz * frame.viewport_ratio, c.y * sz), proj.ndc.z, 1.0);
  out.local_uv = c;
  out.color = mix(vec3f(1.0, 0.78, 0.34), vec3f(0.36, 0.86, 1.0), pt.pos.w) * 0.55;
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) { discard; }
  let g = exp(-d2 * 4.6);
  return vec4f(in.color * g, g * 0.42);
}

fn lattice_sdf(p_world: vec3f, eye: vec3f) -> vec2f {
  let t = frame.time * 0.18 * p_speed();
  let rel = p_world - eye;
  // Clear 135-unit spherical sanctuary around viewer so all 360° sightlines open smoothly
  let safe_bubble = 135.0 - length(rel);

  let cell = 240.0;
  var q = rel + vec3f(0.0, 0.0, -t * 95.0);
  q = q - cell * round(q / cell);
  var p = q / (cell * 0.5);

  let rot_a = 0.25 * sin(t * 0.65) * p_twist();
  var scale: f32 = 1.0;
  var trap: f32 = 1e5;
  for (var i = 0u; i < 6u; i++) {
    p = abs(p);
    if (p.x < p.y) { let s = p.x; p.x = p.y; p.y = s; }
    if (p.y < p.z) { let s = p.y; p.y = p.z; p.z = s; }
    if (p.x < p.y) { let s = p.x; p.x = p.y; p.y = s; }
    let r_xy = rot2(p.xy, rot_a);
    p.x = r_xy.x;
    p.y = r_xy.y;
    p = p * 1.92 - vec3f(0.92, 0.92, 0.42);
    scale *= 1.92;
    trap = min(trap, length(p.yz));
  }

  let strut = (min(length(p.xy), min(length(p.yz), length(p.xz))) - 0.14 * p_strut()) / scale;
  let d_world = max(strut * (cell * 0.5) * 0.85, safe_bubble);
  return vec2f(d_world, clamp(trap, 0.0, 1.5));
}

fn lattice_normal(p: vec3f, eye: vec3f) -> vec3f {
  let e = vec2f(0.9, -0.9);
  return normalize(
    e.xyy * lattice_sdf(p + e.xyy, eye).x +
    e.yyx * lattice_sdf(p + e.yyx, eye).x +
    e.yxy * lattice_sdf(p + e.yxy, eye).x +
    e.xxx * lattice_sdf(p + e.xxx, eye).x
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
  let fog_col = vec3f(0.012, 0.016, 0.034);

  var t: f32 = 18.0;
  var hit = false;
  var res = vec2f(999.0, 1.0);
  var glow: f32 = 0.0;

  for (var s = 0u; s < 92u; s++) {
    let p = ray.origin + ray.dir * t;
    res = lattice_sdf(p, eye);
    glow += exp(-abs(res.x) * 0.05) * 0.008;
    if (res.x < 0.65) {
      hit = true;
      break;
    }
    t += clamp(res.x * 0.80, 0.85, 42.0);
    if (t > 1250.0) { break; }
  }

  var col = fog_col + vec3f(0.32, 0.62, 0.96) * glow * 0.42;
  if (hit) {
    let p = ray.origin + ray.dir * t;
    let n = lattice_normal(p, eye);
    let v = -ray.dir;
    let l1 = normalize(vec3f(0.6, 0.8, 0.5));
    let l2 = normalize(vec3f(-0.7, -0.4, -0.5));
    let diff = 0.22 + 0.78 * max(dot(n, l1), 0.0) + 0.42 * max(dot(n, l2), 0.0);
    let cos_nv = max(dot(n, v), 0.0);
    let fres = fresnel_schlick(cos_nv, 0.18);
    let spec = pow(max(dot(n, normalize(l1 + v)), 0.0), 64.0);

    // Prismatic crystal-chrome + golden joints
    let phase = (1.2 + res.y * 1.4 + p_prism()) * (1.0 - 0.55 * cos_nv) * TAU;
    let irid = 0.52 + 0.48 * cos(phase + vec3f(0.0, 2.094, 4.188));
    let base = mix(vec3f(0.14, 0.18, 0.28), irid, 0.55);
    let joint = exp(-res.y * 5.0) * vec3f(1.0, 0.78, 0.36) * 0.85;

    let lit = base * diff + vec3f(1.0, 0.96, 0.90) * spec * 0.85 + irid * fres * 0.68 + joint;
    let fog = exp(-max(t - 220.0, 0.0) * 0.0018);
    col = mix(fog_col, lit, fog);
  }

  col += particles * 0.75;
  return vec4f(aces_tonemap(col), 1.0);
}
