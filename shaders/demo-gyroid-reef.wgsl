// Demo: Gyroid Organic Coral Reef Canyon (Shadertoy Shane / Kali Inspired VR180)
// Category: ST-VR180 (Shadertoy VR180 Spatial Flythrough)
// Dual-octave Gyroid minimal surface sculpted into a sunlit turquoise & coral underwater canyon.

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
  let a = hash11(fi * 1.23) * TAU;
  let r = 24.0 + hash11(fi * 2.57) * 150.0;
  let z = 300.0 - hash11(fi * 3.73) * 1350.0;
  particles_out[idx] = Particle(
    vec4f(r * cos(a), r * sin(a), z, hash11(fi * 5.21)),
    vec4f(0.0, 0.0, 32.0 + hash11(fi * 6.37) * 48.0, 0.9 + hash11(fi * 7.49) * 1.6)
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
  p.y += (6.0 + 5.0 * sin(frame.time * 0.8 + pt.pos.w * TAU)) * dt;
  if (p.z > 420.0 || p.y > 240.0) {
    let fi = f32(idx) + fract(frame.time) * 29.0;
    let a = hash11(fi * 1.73) * TAU;
    let r = 24.0 + hash11(fi * 2.87) * 145.0;
    p = vec3f(r * cos(a), -120.0 + hash11(fi * 3.51) * 240.0, -1050.0 + hash11(fi * 4.19) * 200.0);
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
  let px_size = clamp(pt.vel.w * 2.2 / max(proj.r + 1.2, 0.35), 1.1, 7.5);
  let ndc_off = vec2f(
    quad.x * px_size * 2.0 / max(frame.screen_wh.x, 1.0),
    quad.y * px_size * 2.0 / max(frame.screen_wh.y, 1.0)
  );
  out.position = vec4f(proj.ndc.xy + ndc_off, 0.0, 1.0);
  out.local_uv = quad;
  out.color = mix(vec3f(0.24, 0.96, 0.90), vec3f(1.0, 0.48, 0.56), pt.pos.w);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.2) * 0.48;
  return vec4f(in.color * a, a);
}

fn reef_path(z: f32) -> vec2f {
  return vec2f(sin(z * 0.25) * 0.72, cos(z * 0.19) * 0.46);
}

fn gyroid(p: vec3f) -> f32 {
  return dot(sin(p), cos(p.yzx));
}

fn map_reef(p_in: vec3f, t: f32) -> vec2f {
  let path = reef_path(p_in.z);
  let q = vec3f(p_in.x - path.x, p_in.y - path.y, p_in.z);
  let f = p_freq();
  let g1 = gyroid(p_in * 1.15 * f);
  let g2 = gyroid(p_in * 2.65 * f + vec3f(0.0, t * 0.18, 0.0)) * 0.32;
  let coral = (abs(g1 + g2) - 0.16) / (1.55 * f);
  let corridor = 0.72 - length(q.xy);
  return vec2f(max(coral, corridor), abs(g2));
}

fn calc_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.003, -0.003);
  return normalize(
    e.xyy * map_reef(p + e.xyy, t).x +
    e.yyx * map_reef(p + e.yyx, t).x +
    e.yxy * map_reef(p + e.yxy, t).x +
    e.xxx * map_reef(p + e.xxx, t).x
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

  let fly_z = -t * 1.0;
  let ep = reef_path(fly_z);
  let ro = vec3f(ep.x, ep.y, fly_z) + (ray.origin - frame.camera_position) * 0.0042;
  let rd = ray.dir;

  var dist = 0.02;
  var hit = false;
  var detail = 0.0;
  var glow = vec3f(0.0);
  var steps = 0;

  for (var i = 0; i < 92; i++) {
    steps = i;
    let p = ro + rd * dist;
    let res = map_reef(p, t);
    detail = res.y;
    let caustic = pow(0.5 + 0.5 * sin(p.x * 3.1 + p.z * 2.3 + t * 1.2) * cos(p.y * 2.7 - t * 0.9), 4.0);
    glow += vec3f(0.14, 0.76, 0.88) * caustic * exp(-dist * 0.14) * 0.012 * p_caustics();
    if (res.x < 0.002) {
      hit = true;
      break;
    }
    if (dist > 26.0) { break; }
    dist += res.x * 0.76;
  }

  let water_bg = mix(vec3f(0.012, 0.052, 0.088), vec3f(0.04, 0.24, 0.34), clamp(rd.y * 0.5 + 0.5, 0.0, 1.0));
  var col = water_bg + glow * p_glow();
  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t);
    let sun = normalize(vec3f(0.25, 0.92, 0.28));
    let diff = max(dot(n, sun), 0.0);
    let back_sss = max(dot(-n, sun), 0.0) * 0.45;
    let spec = pow(max(dot(reflect(-sun, n), -rd), 0.0), 28.0);
    let fres = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
    let ao = exp(-f32(steps) * 0.025);

    let caustic = pow(0.5 + 0.5 * sin(p.x * 4.5 + t * 1.4) * cos(p.z * 4.1 - t * 1.1), 3.0) * p_caustics();
    let teal = vec3f(0.10, 0.62, 0.68);
    let coral = vec3f(0.96, 0.42, 0.48);
    let pearl = vec3f(0.92, 0.88, 0.76);
    let albedo = mix(teal, mix(coral, pearl, smoothstep(0.1, 0.35, detail)), smoothstep(-0.2, 0.6, n.y));
    let lit = albedo * (0.24 + diff * 1.05 + back_sss) * ao
      + vec3f(0.32, 0.95, 1.0) * (caustic * 0.65 * max(n.y, 0.0) + fres * 0.42 + spec * 0.55);
    col = mix(water_bg, lit, exp(-dist * 0.115)) + glow * p_glow() * 0.75;
  }
  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
