// Demo: Pseudo-Kleinian Schottky Marble Aqueduct (Shadertoy Knighty / Jos Leys Inspired VR180)
// Category: ST-VR180 (Shadertoy VR180 Spatial Flythrough)
// Classic Pseudo-Kleinian box-fold + sphere-inversion sculpted into gilded Romanesque marble archways.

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
  let a = hash11(fi * 1.17) * TAU;
  let r = 32.0 + hash11(fi * 2.53) * 140.0;
  let z = 300.0 - hash11(fi * 3.79) * 1350.0;
  particles_out[idx] = Particle(
    vec4f(r * cos(a), r * sin(a), z, hash11(fi * 5.41)),
    vec4f(0.0, 0.0, 38.0 + hash11(fi * 6.23) * 55.0, 0.85 + hash11(fi * 7.69) * 1.45)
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
    let fi = f32(idx) + fract(frame.time) * 19.0;
    let a = hash11(fi * 1.67) * TAU;
    let r = 32.0 + hash11(fi * 2.83) * 140.0;
    p = vec3f(r * cos(a), r * sin(a), -1050.0 + hash11(fi * 4.11) * 200.0);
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
  let px_size = clamp(pt.vel.w * 2.0 / max(proj.r + 1.2, 0.35), 1.0, 7.0);
  let ndc_off = vec2f(
    quad.x * px_size * 2.0 / max(frame.screen_wh.x, 1.0),
    quad.y * px_size * 2.0 / max(frame.screen_wh.y, 1.0)
  );
  out.position = vec4f(proj.ndc.xy + ndc_off, 0.0, 1.0);
  out.local_uv = quad;
  out.color = mix(vec3f(1.0, 0.84, 0.52), vec3f(0.95, 0.52, 0.36), pt.pos.w);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.5) * 0.45;
  return vec4f(in.color * a, a);
}

fn map_schottky(p_in: vec3f, t: f32) -> vec2f {
  var p = p_in;
  let sway = vec2f(sin(p.z * 0.20) * 0.35, cos(p.z * 0.16) * 0.25);
  p.x -= sway.x;
  p.y -= sway.y;
  let corridor = 0.52 - length(p.xy);

  let c_box = vec3f(0.92, 0.88 + 0.06 * sin(t * 0.25) * p_morph(), 0.94);
  let c_size = p_csize();
  var q = p;
  var k_acc = 1.0;
  var trap = 1e6;

  for (var i = 0; i < 8; i++) {
    q = 2.0 * clamp(q, -c_box, c_box) - q;
    let r2 = dot(q, q);
    let k = max(c_size / max(r2, 0.02), 1.0);
    q *= k;
    k_acc *= k;
    trap = min(trap, abs(q.y) + abs(q.x) * 0.5);
  }
  let rxy = length(q.xy);
  let de = max(rxy - 0.92, abs(rxy * q.z) / max(length(q), 0.001) - 0.12) / k_acc;
  return vec2f(max(de, corridor), trap);
}

fn calc_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.0022, -0.0022);
  return normalize(
    e.xyy * map_schottky(p + e.xyy, t).x +
    e.yyx * map_schottky(p + e.yyx, t).x +
    e.yxy * map_schottky(p + e.yxy, t).x +
    e.xxx * map_schottky(p + e.xxx, t).x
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

  let fly_z = -t * 0.95;
  let sway = vec2f(sin(fly_z * 0.20) * 0.35, cos(fly_z * 0.16) * 0.25);
  let ro = vec3f(sway.x, sway.y, fly_z) + (ray.origin - frame.camera_position) * 0.0042;
  let rd = ray.dir;

  var dist = 0.02;
  var hit = false;
  var trap = 0.0;
  var glow = vec3f(0.0);
  var steps = 0;

  for (var i = 0; i < 96; i++) {
    steps = i;
    let p = ro + rd * dist;
    let res = map_schottky(p, t);
    trap = res.y;
    let g = exp(-abs(res.x) * 18.0) * 0.013;
    glow += mix(vec3f(1.0, 0.72, 0.36), vec3f(0.32, 0.78, 0.92), clamp(trap * 0.8, 0.0, 1.0)) * g;
    if (res.x < 0.0018) {
      hit = true;
      break;
    }
    if (dist > 26.0) { break; }
    dist += res.x * 0.78;
  }

  var col = vec3f(0.024, 0.020, 0.018) + glow * p_glow();
  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t);
    let sun = normalize(vec3f(0.55, 0.78, 0.35));
    let torch = normalize(ro + vec3f(0.0, 0.15, -2.2) - p);
    let diff = max(dot(n, sun), 0.0) * 0.65 + max(dot(n, torch), 0.0) * 0.85;
    let spec = pow(max(dot(reflect(-torch, n), -rd), 0.0), 32.0);
    let fres = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
    let ao = exp(-f32(steps) * 0.025);

    let marble = vec3f(0.92, 0.87, 0.78);
    let bronze = vec3f(0.84, 0.56, 0.24);
    let slate = vec3f(0.22, 0.28, 0.36);
    let albedo = mix(slate, mix(marble, bronze, smoothstep(0.15, 0.85, trap)), 0.72);
    let lit = albedo * (0.24 + diff) * ao + vec3f(1.0, 0.86, 0.62) * (spec * 0.75 + fres * 0.45) * ao;
    col = mix(vec3f(0.036, 0.030, 0.026), lit, exp(-dist * 0.11)) + glow * p_glow() * 0.72;
  }
  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
