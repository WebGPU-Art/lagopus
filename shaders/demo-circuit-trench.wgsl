// Demo: Cybernetic Fractal Circuit Trench (Shadertoy Kali "Fractal Land" / "The Drive" Inspired VR180)
// Category: ST-VR180 (Shadertoy VR180 Spatial Flythrough)
// Kali-folded 3D futuristic megacity trench with glowing cyan & amber circuit traces and data-stream particles.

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
  let a = hash11(fi * 1.33) * TAU;
  let r = 26.0 + hash11(fi * 2.47) * 165.0;
  let z = 300.0 - hash11(fi * 3.77) * 1500.0;
  particles_out[idx] = Particle(
    vec4f(r * cos(a), r * sin(a), z, hash11(fi * 5.17)),
    vec4f(0.0, 0.0, 78.0 + hash11(fi * 6.31) * 110.0, 0.9 + hash11(fi * 7.29) * 1.6)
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
    let fi = f32(idx) + fract(frame.time) * 43.0;
    let a = hash11(fi * 1.57) * TAU;
    let r = 26.0 + hash11(fi * 2.83) * 165.0;
    p = vec3f(r * cos(a), r * sin(a), -1200.0 + hash11(fi * 4.37) * 240.0);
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
  let px_size = clamp(pt.vel.w * 2.0 / max(proj.r + 1.2, 0.35), 1.0, 7.5);
  let ndc_off = vec2f(
    quad.x * px_size * 2.0 / max(frame.screen_wh.x, 1.0),
    quad.y * px_size * 2.0 / max(frame.screen_wh.y, 1.0)
  );
  out.position = vec4f(proj.ndc.xy + ndc_off, 0.0, 1.0);
  out.local_uv = quad;
  out.color = mix(vec3f(0.08, 0.94, 1.0), vec3f(1.0, 0.48, 0.12), pt.pos.w);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.0) * 0.54;
  return vec4f(in.color * a, a);
}

fn map_circuit(p_in: vec3f, t: f32) -> vec2f {
  var p = p_in;
  let sway = vec2f(sin(p.z * 0.16) * 0.45, cos(p.z * 0.13) * 0.28);
  p.x -= sway.x;
  p.y -= sway.y;
  let corridor = 0.68 - length(p.xy);

  // Periodic trench domain
  var q = vec3f(
    abs(fract(p.x * 0.25 + 0.5) * 4.0 - 2.0),
    abs(fract(p.y * 0.25 + 0.5) * 4.0 - 2.0),
    fract(p.z * 0.35 + 0.5) * 2.85 - 1.425
  );
  let fold_c = vec3f(0.86, 0.78, 0.92) * p_fold();
  var sc = 1.0;
  var trap = 1e6;

  for (var i = 0; i < 6; i++) {
    q = abs(q) - fold_c;
    let r2 = clamp(dot(q, q), 0.18, 1.0);
    let k = 1.35 / r2;
    q *= k;
    sc *= k;
    let r = rot2(q.xz, 0.32);
    q = vec3f(r.x, q.y, r.y);
    trap = min(trap, min(abs(q.x), abs(q.y)));
  }
  let box_d = sd_box(q, vec3f(0.65, 0.55, 0.72)) / sc;
  return vec2f(max(box_d, corridor), trap);
}

fn calc_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.0022, -0.0022);
  return normalize(
    e.xyy * map_circuit(p + e.xyy, t).x +
    e.yyx * map_circuit(p + e.yyx, t).x +
    e.yxy * map_circuit(p + e.yxy, t).x +
    e.xxx * map_circuit(p + e.xxx, t).x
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

  let fly_z = -t * 1.45;
  let sway = vec2f(sin(fly_z * 0.16) * 0.45, cos(fly_z * 0.13) * 0.28);
  let ro = vec3f(sway.x, sway.y, fly_z) + (ray.origin - frame.camera_position) * 0.0045;
  let rd = ray.dir;

  var dist = 0.02;
  var hit = false;
  var trap = 0.0;
  var glow = vec3f(0.0);
  var steps = 0;

  for (var i = 0; i < 92; i++) {
    steps = i;
    let p = ro + rd * dist;
    let res = map_circuit(p, t);
    trap = res.y;
    let trace_pulse = exp(-trap * 22.0) * exp(-abs(res.x) * 14.0) * 0.024;
    let tcol = mix(vec3f(0.06, 0.92, 1.0), vec3f(1.0, 0.44, 0.10), 0.5 + 0.5 * sin(p.z * 1.4 + t * 2.0));
    glow += tcol * trace_pulse;
    if (res.x < 0.0018) {
      hit = true;
      break;
    }
    if (dist > 28.0) { break; }
    dist += res.x * 0.78;
  }

  var col = vec3f(0.008, 0.012, 0.024) + glow * p_glow();
  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t);
    let ldir = normalize(ro + vec3f(0.0, 0.25, -2.8) - p);
    let diff = max(dot(n, ldir), 0.0);
    let spec = pow(max(dot(reflect(-ldir, n), -rd), 0.0), 40.0);
    let fres = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
    let ao = exp(-f32(steps) * 0.025);

    let hull = vec3f(0.08, 0.11, 0.16);
    let circuit_line = exp(-trap * 28.0) * p_trace();
    let trace_col = mix(vec3f(0.08, 0.94, 1.0), vec3f(1.0, 0.46, 0.12), 0.5 + 0.5 * sin(p.z * 1.4 + t * 2.0));
    let lit = hull * (0.25 + diff * 1.1) * ao
      + trace_col * (circuit_line * 1.8 * p_glow() + fres * 0.45)
      + vec3f(0.85, 0.95, 1.0) * spec * 0.75;
    col = mix(vec3f(0.010, 0.016, 0.032), lit, exp(-dist * 0.10)) + glow * p_glow() * 0.7;
  }
  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
