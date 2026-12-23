// Demo: Menger Sponge Infinite Cathedral Tunnel (Shadertoy Shane / IQ Inspired VR180)
// Category: ST-VR180 (Shadertoy VR180 Spatial Flythrough)
// Domain-repeated 4-octave Menger Sponge with sinusoidal flight corridor, warm amber/cyan shafts, and gilded edges.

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
  let a = hash11(fi * 1.31) * TAU;
  let r = 34.0 + hash11(fi * 2.77) * 150.0;
  let z = 320.0 - hash11(fi * 3.97) * 1450.0;
  particles_out[idx] = Particle(
    vec4f(r * cos(a), r * sin(a), z, hash11(fi * 5.03)),
    vec4f(0.0, 0.0, 44.0 + hash11(fi * 6.19) * 62.0, 0.9 + hash11(fi * 7.41) * 1.5)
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
    let fi = f32(idx) + fract(frame.time) * 23.0;
    let a = hash11(fi * 1.71) * TAU;
    let r = 34.0 + hash11(fi * 2.93) * 145.0;
    p = vec3f(r * cos(a), r * sin(a), -1100.0 + hash11(fi * 4.33) * 200.0);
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
  let px_size = clamp(pt.vel.w * 2.2 / max(proj.r + 1.2, 0.35), 1.1, 8.0);
  let ndc_off = vec2f(
    quad.x * px_size * 2.0 / max(frame.screen_wh.x, 1.0),
    quad.y * px_size * 2.0 / max(frame.screen_wh.y, 1.0)
  );
  out.position = vec4f(proj.ndc.xy + ndc_off, 0.0, 1.0);
  out.local_uv = quad;
  let c = mix(vec3f(1.0, 0.74, 0.34), vec3f(0.32, 0.88, 1.0), pt.pos.w);
  out.color = c * (0.45 + 0.55 * sin(frame.time * 1.6 + pt.pos.w * TAU) * 0.5 + 0.5);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.2) * 0.48;
  return vec4f(in.color * a, a);
}

fn tunnel_path(z: f32) -> vec2f {
  return vec2f(sin(z * 0.22) * 0.55, cos(z * 0.17) * 0.42);
}

fn map_menger(p_in: vec3f, t: f32) -> vec2f {
  let path = tunnel_path(p_in.z);
  var p = p_in;
  p.x -= path.x;
  p.y -= path.y;
  let tw = p_twist() * 0.14 * p.z + sin(t * 0.12) * 0.2;
  let rxy = rot2(p.xy, tw);
  p = vec3f(rxy.x, rxy.y, p.z);

  let tunnel_r = length(p.xy);
  let corridor = 0.56 * p_carve() - tunnel_r;

  // Domain repeat Menger Sponge lattice
  var q = fract(p * 0.25 + 0.5) * 4.0 - 2.0;
  var d = sd_box(q, vec3f(1.85));
  var s = 1.0;
  var trap = 1e6;
  for (var i = 0; i < 4; i++) {
    let a = fract(q * s * 0.25 + 0.5) * 2.0 - 1.0;
    s *= 3.0;
    let r = abs(1.0 - 3.0 * abs(a));
    let da = max(r.x, r.y);
    let db = max(r.y, r.z);
    let dc = max(r.z, r.x);
    let c = (min(da, min(db, dc)) - 1.0) / s;
    if (c > d) {
      d = c;
    }
    trap = min(trap, length(r.xy));
  }
  let final_d = max(d, corridor);
  return vec2f(final_d, trap);
}

fn calc_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.0025, -0.0025);
  return normalize(
    e.xyy * map_menger(p + e.xyy, t).x +
    e.yyx * map_menger(p + e.yyx, t).x +
    e.yxy * map_menger(p + e.yxy, t).x +
    e.xxx * map_menger(p + e.xxx, t).x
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

  let fly_z = -t * 1.15;
  let eye_path = tunnel_path(fly_z);
  let ro = vec3f(eye_path.x, eye_path.y, fly_z) + (ray.origin - frame.camera_position) * 0.0045;
  let rd = ray.dir;

  var dist = 0.02;
  var hit = false;
  var trap = 0.0;
  var glow_acc = vec3f(0.0);
  var steps = 0;

  for (var i = 0; i < 96; i++) {
    steps = i;
    let p = ro + rd * dist;
    let res = map_menger(p, t);
    let d = res.x;
    trap = res.y;
    let pulse = exp(-abs(d) * 14.0) * (0.012 + 0.014 * sin(p.z * 2.2 + t * 1.4));
    let shaft_col = mix(vec3f(1.0, 0.62, 0.22), vec3f(0.18, 0.82, 1.0), 0.5 + 0.5 * sin(p.z * 0.45));
    glow_acc += shaft_col * max(pulse, 0.0);
    if (d < 0.0018) {
      hit = true;
      break;
    }
    if (dist > 28.0) { break; }
    dist += d * 0.82;
  }

  var col = vec3f(0.012, 0.018, 0.032) + glow_acc * p_glow() * 0.9;
  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t);
    let light_pos = ro + vec3f(0.0, 0.25, -2.4);
    let ldir = normalize(light_pos - p);
    let diff = max(dot(n, ldir), 0.0);
    let spec = pow(max(dot(reflect(-ldir, n), -rd), 0.0), 28.0);
    let fres = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
    let ao = exp(-f32(steps) * 0.028);

    let base_a = vec3f(0.16, 0.20, 0.28);
    let base_b = vec3f(0.88, 0.64, 0.28);
    let base_c = vec3f(0.18, 0.72, 0.88);
    let albedo = mix(base_a, mix(base_b, base_c, smoothstep(0.2, 1.1, trap)), 0.62);
    let rim = mix(vec3f(0.25, 0.85, 1.0), vec3f(1.0, 0.68, 0.26), fract(trap * 1.3));
    let lit = albedo * (0.22 + diff * 1.15) * ao + rim * (spec * 0.85 + fres * 0.55) * ao;
    let fog = exp(-dist * 0.095);
    col = mix(vec3f(0.018, 0.028, 0.052), lit, fog) + glow_acc * p_glow() * 0.75;
  }
  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
