// Demo: Bioluminescent Deep-Sea Jellyfish Bloom (Original Marine Biophysics VR180)
// Category: ORIG-180 (Non-Shadertoy Original VR180 Spatial Art)
// Serene pelagic midnight-blue ocean filled with pulsating translucent jellyfish, trailing tentacles, and marine snow.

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
  let a = hash11(fi * 1.37) * TAU;
  let r = 30.0 + hash11(fi * 2.51) * 280.0;
  let z = 320.0 - hash11(fi * 3.87) * 1500.0;
  particles_out[idx] = Particle(
    vec4f(r * cos(a), r * sin(a), z, hash11(fi * 5.27)),
    vec4f(0.0, 5.0 + hash11(fi * 6.43) * 8.0, 24.0 + hash11(fi * 7.31) * 34.0, 0.8 + hash11(fi * 8.09) * 1.5)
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
  p.y += pt.vel.y * dt;
  if (p.z > 420.0 || p.y > 280.0) {
    let fi = f32(idx) + fract(frame.time) * 31.0;
    let a = hash11(fi * 1.63) * TAU;
    let r = 30.0 + hash11(fi * 2.89) * 260.0;
    p = vec3f(r * cos(a), -220.0 + hash11(fi * 3.47) * 240.0, -1150.0 + hash11(fi * 4.21) * 240.0);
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
  out.color = mix(vec3f(0.28, 0.88, 1.0), vec3f(0.95, 0.42, 0.88), pt.pos.w);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.3) * 0.48;
  return vec4f(in.color * a, a);
}

// Single pulsating bioluminescent jellyfish SDF (dome bell + scalloped rim + trailing tentacles)
fn sd_jellyfish(p_in: vec3f, t: f32, phase: f32) -> vec2f {
  let pulse = sin(t * 2.1 * p_pulse() + phase);
  let p = vec3f(p_in.x, p_in.y - pulse * 0.14, p_in.z);

  // Translucent pulsating dome bell
  let bell_r = 0.62 + 0.08 * pulse;
  let sq = vec3f(p.x / (1.0 + 0.14 * pulse), p.y * 1.18, p.z / (1.0 + 0.14 * pulse));
  let outer_bell = length(sq) - bell_r;
  let inner_bell = length(sq - vec3f(0.0, -0.10, 0.0)) - (bell_r * 0.84);
  let scallop = 0.03 * sin(atan2(p.z, p.x) * 10.0);
  let bell = max(max(outer_bell, -inner_bell), -(p.y + 0.08 + scallop));

  // Trailing undulating radial tentacles below bell
  let ang = atan2(p.z, p.x);
  let sector = fract(ang / (TAU / 8.0) + 0.5) * (TAU / 8.0) - (TAU / 16.0);
  let r_xz = length(p.xz);
  let wave = sin(p.y * 4.2 + t * 2.4 + phase) * 0.12 * clamp(-p.y, 0.0, 1.8);
  let tent_p = vec2f(r_xz - (0.30 + wave), sector * max(r_xz, 0.15));
  let tent_d = max(length(tent_p) - 0.024, max(p.y + 0.02, -p.y - 1.75));

  let is_tent = select(0.0, 1.0, tent_d < bell);
  return vec2f(min(bell, tent_d), is_tent);
}

fn map_bloom(p_in: vec3f, t: f32) -> vec3f {
  // 3D infinite staggered pelagic jellyfish bloom (period 4.2)
  let period = 4.2;
  let cell = floor(p_in / period + 0.5);
  let h1 = hash31(cell);
  let h2 = hash31(cell + vec3f(11.3, 27.1, 7.9));
  let h3 = hash31(cell + vec3f(31.7, 5.3, 19.4));

  // Keep immediate central flight axis clear of collision
  let jitter = (vec3f(h1, h2, h3) - 0.5) * 1.65;
  var q = fract(p_in / period + 0.5) * period - period * 0.5 - jitter;
  q.y -= fract(t * 0.12 + h1) * 0.0; // steady buoyant drift
  let res = sd_jellyfish(q, t, h1 * TAU);
  let corridor = 0.95 - length(p_in.xy);
  return vec3f(max(res.x, corridor), res.y, h2);
}

fn calc_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.003, -0.003);
  return normalize(
    e.xyy * map_bloom(p + e.xyy, t).x +
    e.yyx * map_bloom(p + e.yyx, t).x +
    e.yxy * map_bloom(p + e.yxy, t).x +
    e.xxx * map_bloom(p + e.xxx, t).x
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

  let fly_z = -t * 0.85;
  let ro = vec3f(sin(t * 0.16) * 0.3, cos(t * 0.13) * 0.25, fly_z)
    + (ray.origin - frame.camera_position) * 0.0045;
  let rd = ray.dir;

  var dist = 0.04;
  var hit = false;
  var is_tent = 0.0;
  var hue_id = 0.0;
  var bio_glow = vec3f(0.0);

  for (var i = 0; i < 88; i++) {
    let p = ro + rd * dist;
    let res = map_bloom(p, t);
    is_tent = res.y;
    hue_id = res.z;
    let jcol = mix(vec3f(0.14, 0.86, 1.0), vec3f(1.0, 0.30, 0.78), hue_id);
    bio_glow += jcol * exp(-abs(res.x) * 9.0) * 0.018 * p_biolum();
    if (res.x < 0.0025) {
      hit = true;
      break;
    }
    if (dist > 28.0) { break; }
    dist += res.x * 0.78;
  }

  let deep_ocean = mix(vec3f(0.006, 0.016, 0.042), vec3f(0.018, 0.068, 0.125), clamp(rd.y * 0.55 + 0.45, 0.0, 1.0));
  var col = deep_ocean + bio_glow;

  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t);
    let fres = pow(1.0 - max(dot(n, -rd), 0.0), 2.2);
    let jcol = mix(vec3f(0.16, 0.90, 1.0), vec3f(1.0, 0.34, 0.80), hue_id);
    let core_c = mix(vec3f(0.95, 0.65, 1.0), vec3f(0.35, 1.0, 0.88), hue_id);
    let lit = select(
      (jcol * (0.35 + fres * 1.45) + core_c * (1.0 - fres) * 0.45) * p_biolum(),
      jcol * (0.75 + 0.55 * fres) * p_biolum(),
      is_tent > 0.5
    );
    col = mix(deep_ocean, lit, exp(-dist * 0.078)) + bio_glow * 0.85;
  }
  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
