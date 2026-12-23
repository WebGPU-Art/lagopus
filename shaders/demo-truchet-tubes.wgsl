// Demo: 3D Truchet Woven Neon Pipe Matrix (Shadertoy Shane Inspired VR180)
// Category: ST-VR180 (Shadertoy VR180 Spatial Flythrough)
// Infinite 3D cubic lattice of randomly oriented orthogonal quarter-torus glass & neon pipes.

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
  let a = hash11(fi * 1.29) * TAU;
  let r = 28.0 + hash11(fi * 2.41) * 165.0;
  let z = 300.0 - hash11(fi * 3.67) * 1400.0;
  particles_out[idx] = Particle(
    vec4f(r * cos(a), r * sin(a), z, hash11(fi * 5.07)),
    vec4f(0.0, 0.0, 56.0 + hash11(fi * 6.53) * 72.0, 0.95 + hash11(fi * 7.21) * 1.55)
  );
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  var p = pt.pos.xyz;
  p.z += pt.vel.z * dt;
  if (p.z > 420.0) {
    let fi = f32(idx) + fract(frame.time) * 37.0;
    let a = hash11(fi * 1.59) * TAU;
    let r = 28.0 + hash11(fi * 2.97) * 165.0;
    p = vec3f(r * cos(a), r * sin(a), -1100.0 + hash11(fi * 4.43) * 200.0);
  }
  pt.pos = vec4f(p, pt.pos.w);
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
  let quad = quad_corner(vid);
  let px_size = clamp(pt.vel.w * 2.1 / max(proj.r + 1.2, 0.35), 1.1, 7.5);
  let ndc_off = vec2f(
    quad.x * px_size * 2.0 / max(frame.screen_wh.x, 1.0),
    quad.y * px_size * 2.0 / max(frame.screen_wh.y, 1.0)
  );
  out.position = vec4f(proj.ndc.xy + ndc_off, 0.0, 1.0);
  out.local_uv = quad;
  out.color = mix(vec3f(0.14, 0.92, 1.0), vec3f(1.0, 0.24, 0.72), pt.pos.w);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.0) * 0.52;
  return vec4f(in.color * a, a);
}

fn torus_arc(p: vec2f, z: f32, r_major: f32, r_minor: f32) -> f32 {
  let q = vec2f(length(p) - r_major, z);
  return length(q) - r_minor;
}

fn map_truchet(p_in: vec3f, t: f32) -> vec2f {
  var p = p_in;
  let sway = vec2f(sin(p.z * 0.18) * 0.55, cos(p.z * 0.15) * 0.45);
  p.x -= sway.x;
  p.y -= sway.y;
  let rxy = rot2(p.xy, p.z * 0.07 * p_twist());
  p = vec3f(rxy.x, rxy.y, p.z);
  let corridor = 0.78 - length(p.xy);

  let cell = floor(p);
  var q = fract(p) - 0.5;
  let h = hash31(cell);
  if (h > 0.5) { q.x = -q.x; }
  if (fract(h * 13.7) > 0.5) { q.y = -q.y; }
  if (fract(h * 29.3) > 0.5) { q.z = -q.z; }

  let r_min = 0.095 * p_tube_r();
  let d1 = torus_arc(q.xy - vec2f(0.5, 0.5), q.z, 0.5, r_min);
  let d2 = torus_arc(q.yz - vec2f(-0.5, 0.5), q.x, 0.5, r_min);
  let d3 = torus_arc(q.zx - vec2f(-0.5, -0.5), q.y, 0.5, r_min);
  let d_pipe = min(d1, min(d2, d3));

  // Add subtle glowing collar rings along pipe arcs
  let stripe = sin((atan2(q.y - 0.5, q.x - 0.5) + q.z * 4.0) * 8.0 + t * 2.5);
  return vec2f(max(d_pipe, corridor), 0.5 + 0.5 * stripe);
}

fn calc_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.0022, -0.0022);
  return normalize(
    e.xyy * map_truchet(p + e.xyy, t).x +
    e.yyx * map_truchet(p + e.yyx, t).x +
    e.yxy * map_truchet(p + e.yxy, t).x +
    e.xxx * map_truchet(p + e.xxx, t).x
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
  let particles = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;
  let t = frame.time * p_speed();

  let fly_z = -t * 1.35;
  let sway = vec2f(sin(fly_z * 0.18) * 0.55, cos(fly_z * 0.15) * 0.45);
  let ro = vec3f(sway.x, sway.y, fly_z) + (ray.origin - frame.camera_position) * 0.0045;
  let rd = ray.dir;

  var dist = 0.02;
  var hit = false;
  var stripe = 0.0;
  var glow = vec3f(0.0);
  var steps = 0;

  for (var i = 0; i < 96; i++) {
    steps = i;
    let p = ro + rd * dist;
    let res = map_truchet(p, t);
    stripe = res.y;
    let g = exp(-abs(res.x) * 20.0) * 0.016;
    let n_col = mix(vec3f(0.08, 0.88, 1.0), vec3f(1.0, 0.22, 0.68), smoothstep(0.35, 0.9, stripe));
    glow += n_col * g;
    if (res.x < 0.0016) {
      hit = true;
      break;
    }
    if (dist > 26.0) { break; }
    dist += res.x * 0.82;
  }

  var col = vec3f(0.010, 0.014, 0.026) + glow * p_neon();
  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t);
    let ldir = normalize(ro + vec3f(0.2, 0.3, -2.5) - p);
    let diff = max(dot(n, ldir), 0.0);
    let spec = pow(max(dot(reflect(-ldir, n), -rd), 0.0), 42.0);
    let fres = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
    let ao = exp(-f32(steps) * 0.024);

    let metal = vec3f(0.18, 0.22, 0.30);
    let neon = mix(vec3f(0.10, 0.92, 1.0), vec3f(1.0, 0.22, 0.72), smoothstep(0.45, 0.95, stripe));
    let band = smoothstep(0.76, 0.96, stripe);
    let lit = metal * (0.25 + diff * 1.1) * ao + neon * (band * 0.95 * p_neon() + fres * 0.55) + vec3f(0.95) * spec * 0.9;
    col = mix(vec3f(0.014, 0.018, 0.036), lit, exp(-dist * 0.11)) + glow * p_neon() * 0.65;
  }
  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
