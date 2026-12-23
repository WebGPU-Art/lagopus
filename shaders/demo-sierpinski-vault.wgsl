// Demo: Sierpinski Octahedral Crystal Vault (Shadertoy Knighty KIFS Inspired VR180)
// Category: ST-VR180 (Shadertoy VR180 Spatial Flythrough)
// Octahedral/tetrahedral Kaleidoscopic IFS folded into an endless crystalline sapphire & ivory nave.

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
  let a = hash11(fi * 1.43) * TAU;
  let r = 30.0 + hash11(fi * 2.59) * 155.0;
  let z = 300.0 - hash11(fi * 3.87) * 1400.0;
  particles_out[idx] = Particle(
    vec4f(r * cos(a), r * sin(a), z, hash11(fi * 5.29)),
    vec4f(0.0, 0.0, 42.0 + hash11(fi * 6.47) * 58.0, 0.9 + hash11(fi * 7.13) * 1.5)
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
  let sw = rot2(p.xy, -dt * 0.1);
  p = vec3f(sw.x, sw.y, p.z);
  if (p.z > 420.0) {
    let fi = f32(idx) + fract(frame.time) * 31.0;
    let a = hash11(fi * 1.79) * TAU;
    let r = 30.0 + hash11(fi * 2.81) * 150.0;
    p = vec3f(r * cos(a), r * sin(a), -1100.0 + hash11(fi * 4.21) * 200.0);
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
  out.color = mix(vec3f(0.42, 0.78, 1.0), vec3f(0.88, 0.56, 1.0), pt.pos.w);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.4) * 0.46;
  return vec4f(in.color * a, a);
}

fn map_sierpinski(p_in: vec3f, t: f32) -> vec2f {
  var p = p_in;
  let sway = vec2f(sin(p.z * 0.24) * 0.42, cos(p.z * 0.19) * 0.34);
  p.x -= sway.x;
  p.y -= sway.y;
  let corridor = 0.62 - length(p.xy);

  // Repeat along Z and XY to form infinite nave
  var q = vec3f(
    fract(p.x * 0.25 + 0.5) * 4.0 - 2.0,
    fract(p.y * 0.25 + 0.5) * 4.0 - 2.0,
    fract(p.z * 0.25 + 0.5) * 4.0 - 2.0
  );
  let scale = p_scale();
  let ang = p_fold_angle() + sin(t * 0.16) * 0.12;
  let offset = vec3f(1.15, 0.92, 1.08);
  var dr = 1.0;
  var trap = 1e6;

  for (var i = 0; i < 9; i++) {
    q = abs(q);
    if (q.x - q.y < 0.0) { q = q.yxz; }
    if (q.x - q.z < 0.0) { q = q.zyx; }
    if (q.y - q.z < 0.0) { q = q.xzy; }
    let r1 = rot2(q.xy, ang);
    q = vec3f(r1.x, r1.y, q.z);
    let r2 = rot2(q.yz, ang * 0.6);
    q = vec3f(q.x, r2.x, r2.y);
    q = q * scale - offset * (scale - 1.0);
    dr *= scale;
    trap = min(trap, dot(q, q));
  }
  let oct = (abs(q.x) + abs(q.y) + abs(q.z) - 0.85) * 0.57735 / dr;
  return vec2f(max(oct, corridor), sqrt(trap));
}

fn calc_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.0022, -0.0022);
  return normalize(
    e.xyy * map_sierpinski(p + e.xyy, t).x +
    e.yyx * map_sierpinski(p + e.yyx, t).x +
    e.yxy * map_sierpinski(p + e.yxy, t).x +
    e.xxx * map_sierpinski(p + e.xxx, t).x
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

  let fly_z = -t * 1.08;
  let sway = vec2f(sin(fly_z * 0.24) * 0.42, cos(fly_z * 0.19) * 0.34);
  let ro = vec3f(sway.x, sway.y, fly_z) + (ray.origin - frame.camera_position) * 0.0045;
  let rd = ray.dir;

  var dist = 0.02;
  var hit = false;
  var trap = 0.0;
  var glow = vec3f(0.0);
  var steps = 0;

  for (var i = 0; i < 96; i++) {
    steps = i;
    let p = ro + rd * dist;
    let res = map_sierpinski(p, t);
    trap = res.y;
    let g = exp(-abs(res.x) * 16.0) * 0.015;
    glow += mix(vec3f(0.24, 0.58, 1.0), vec3f(0.86, 0.44, 1.0), clamp(trap * 0.6, 0.0, 1.0)) * g;
    if (res.x < 0.0018) {
      hit = true;
      break;
    }
    if (dist > 26.0) { break; }
    dist += res.x * 0.80;
  }

  var col = vec3f(0.014, 0.016, 0.036) + glow * p_glow();
  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t);
    let l1 = normalize(vec3f(0.4, 0.8, 0.5));
    let l2 = normalize(ro + vec3f(0.0, 0.2, -2.5) - p);
    let diff = max(dot(n, l1), 0.0) * 0.65 + max(dot(n, l2), 0.0) * 0.85;
    let spec = pow(max(dot(reflect(-l2, n), -rd), 0.0), 36.0);
    let fres = pow(1.0 - max(dot(n, -rd), 0.0), 3.2);
    let ao = exp(-f32(steps) * 0.026);

    let ivory = vec3f(0.88, 0.91, 0.98);
    let sapphire = vec3f(0.18, 0.42, 0.92);
    let orchid = vec3f(0.76, 0.34, 0.94);
    let albedo = mix(sapphire, mix(ivory, orchid, smoothstep(0.3, 1.2, trap)), 0.62);
    let lit = albedo * (0.24 + diff) * ao + vec3f(0.72, 0.86, 1.0) * (spec * 0.9 + fres * 0.6) * ao;
    col = mix(vec3f(0.02, 0.024, 0.056), lit, exp(-dist * 0.1)) + glow * p_glow() * 0.85;
  }
  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
