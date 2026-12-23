// Demo: Celestial Brass Orrery & Kinetic Armillary Sphere (Original Horological Sculpture VR180)
// Category: ORIG-180 (Non-Shadertoy Original VR180 Spatial Art)
// Colossal nested Renaissance brass armillary rings, engraved arcs, and luminous crystal planets orbiting in 3D.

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
  let a = hash11(fi * 1.27) * TAU;
  let r = 80.0 + hash11(fi * 2.63) * 320.0;
  let y = (hash11(fi * 3.79) - 0.5) * 280.0;
  particles_out[idx] = Particle(
    vec4f(r * cos(a), y, -220.0 + r * sin(a), hash11(fi * 5.31)),
    vec4f(r, a, y, 0.8 + hash11(fi * 6.83) * 1.6)
  );
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  let r = pt.vel.x;
  let next_a = pt.vel.y + (0.18 + 0.14 * pt.pos.w) * dt;
  let y = pt.vel.z + sin(frame.time * 0.4 + pt.pos.w * TAU) * 8.0 * dt;
  pt.pos = vec4f(r * cos(next_a), y, -220.0 + r * sin(next_a), pt.pos.w);
  pt.vel = vec4f(r, next_a, pt.vel.z, pt.vel.w);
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
  let px_size = clamp(pt.vel.w * 2.1 / max(proj.r + 1.2, 0.35), 1.0, 7.5);
  let ndc_off = vec2f(
    quad.x * px_size * 2.0 / max(frame.screen_wh.x, 1.0),
    quad.y * px_size * 2.0 / max(frame.screen_wh.y, 1.0)
  );
  out.position = vec4f(proj.ndc.xy + ndc_off, 0.0, 1.0);
  out.local_uv = quad;
  out.color = mix(vec3f(1.0, 0.84, 0.44), vec3f(0.45, 0.82, 1.0), pt.pos.w);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.5) * 0.55;
  return vec4f(in.color * a, a);
}

fn flat_ring(p: vec3f, r_maj: f32, half_w: f32, half_t: f32) -> f32 {
  let radial = abs(length(p.xz) - r_maj) - half_t;
  let vert = abs(p.y) - half_w;
  return max(radial, vert);
}

fn map_orrery(p_in: vec3f, t: f32) -> vec2f {
  // Center the colossal armillary sphere slightly ahead of the VR180 viewer
  let p = p_in - vec3f(0.0, 0.0, -4.6);
  let sc = p_ring_scale();

  // Radiant golden solar core
  let sun_d = length(p) - 0.58 * sc;

  // 4 nested counter-rotating Renaissance brass armillary rings
  var q1 = p;
  let r1a = rot2(q1.xy, t * 0.28);
  q1 = vec3f(r1a.x, r1a.y, q1.z);
  let ring1 = flat_ring(q1, 1.55 * sc, 0.09, 0.045);

  var q2 = p;
  let r2a = rot2(q2.yz, -t * 0.22 + 0.65);
  q2 = vec3f(q2.x, r2a.x, r2a.y);
  let r2b = rot2(q2.xz, t * 0.15);
  q2 = vec3f(r2b.x, q2.y, r2b.y);
  let ring2 = flat_ring(q2, 2.35 * sc, 0.11, 0.05);

  var q3 = p;
  let r3a = rot2(q3.xy, -t * 0.16 - 0.8);
  q3 = vec3f(r3a.x, r3a.y, q3.z);
  let r3b = rot2(q3.yz, t * 0.12);
  q3 = vec3f(q3.x, r3b.x, r3b.y);
  let ring3 = flat_ring(q3, 3.25 * sc, 0.13, 0.055);

  var q4 = p;
  let r4a = rot2(q4.xz, t * 0.09);
  q4 = vec3f(r4a.x, q4.y, r4a.y);
  let ring4 = flat_ring(q4, 4.15 * sc, 0.15, 0.06);

  // Orbiting crystal planets mounted on the rings
  let pl1 = length(q1 - vec3f(1.55 * sc * cos(t * 0.7), 0.0, 1.55 * sc * sin(t * 0.7))) - 0.22 * sc;
  let pl2 = length(q2 - vec3f(2.35 * sc * cos(-t * 0.5 + 1.2), 0.0, 2.35 * sc * sin(-t * 0.5 + 1.2))) - 0.28 * sc;
  let pl3 = length(q3 - vec3f(3.25 * sc * cos(t * 0.35 + 2.4), 0.0, 3.25 * sc * sin(t * 0.35 + 2.4))) - 0.34 * sc;

  let brass = min(min(ring1, ring2), min(ring3, ring4));
  let planets = min(pl1, min(pl2, pl3));

  var d = brass;
  var mat = 1.0; // engraved brass
  if (planets < d) { d = planets; mat = 2.0; } // sapphire/opal crystal planet
  if (sun_d < d) { d = sun_d; mat = 3.0; } // solar core
  return vec2f(d, mat);
}

fn calc_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.0025, -0.0025);
  return normalize(
    e.xyy * map_orrery(p + e.xyy, t).x +
    e.yyx * map_orrery(p + e.yyx, t).x +
    e.yxy * map_orrery(p + e.yxy, t).x +
    e.xxx * map_orrery(p + e.xxx, t).x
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

  let ro = vec3f(sin(t * 0.22) * 0.55, cos(t * 0.17) * 0.35, 0.0)
    + (ray.origin - frame.camera_position) * 0.0045;
  let rd = ray.dir;

  var dist = 0.02;
  var hit = false;
  var mat = 0.0;
  var glow = vec3f(0.0);
  var steps = 0;

  for (var i = 0; i < 96; i++) {
    steps = i;
    let p = ro + rd * dist;
    let res = map_orrery(p, t);
    mat = res.y;
    if (res.y > 2.5) {
      glow += vec3f(1.0, 0.72, 0.28) * exp(-abs(res.x) * 3.5) * 0.028 * p_glow();
    } else if (res.y > 1.5) {
      glow += vec3f(0.28, 0.78, 1.0) * exp(-abs(res.x) * 8.0) * 0.016 * p_glow();
    }
    if (res.x < 0.0018) {
      hit = true;
      break;
    }
    if (dist > 28.0) { break; }
    dist += res.x * 0.85;
  }

  // Deep royal-indigo observatory vault background
  let bg = mix(vec3f(0.008, 0.014, 0.036), vec3f(0.022, 0.038, 0.088), clamp(rd.y * 0.5 + 0.5, 0.0, 1.0));
  var col = bg + glow;

  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t);
    let sun_pos = vec3f(0.0, 0.0, -4.6);
    let ldir = normalize(sun_pos - p);
    let diff = max(dot(n, ldir), 0.0);
    let spec = pow(max(dot(reflect(-ldir, n), -rd), 0.0), 48.0);
    let fres = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
    let ao = exp(-f32(steps) * 0.018);

    var lit = vec3f(0.0);
    if (mat > 2.5) {
      // Radiant golden sun core
      let flare = 0.85 + 0.25 * sin(p.x * 8.0 + t * 2.0) * cos(p.y * 8.0 - t * 1.7);
      lit = vec3f(1.8, 1.25, 0.45) * flare * p_glow();
    } else if (mat > 1.5) {
      // Iridescent crystal planet
      let orb_c = mix(vec3f(0.16, 0.62, 0.96), vec3f(0.88, 0.46, 0.96), fres);
      lit = orb_c * (0.35 + diff * 1.1) + vec3f(0.95, 0.98, 1.0) * (spec * 1.1 + fres * 0.7);
    } else {
      // Engraved Renaissance brass with subtle degree tick marks
      let tick = smoothstep(0.65, 0.95, abs(sin(atan2(p.z + 4.6, p.x) * 36.0)));
      let brass_col = mix(vec3f(0.78, 0.58, 0.24), vec3f(0.96, 0.82, 0.48), tick * 0.5);
      lit = brass_col * (0.28 + diff * 1.15) * ao + vec3f(1.0, 0.92, 0.68) * (spec * 0.95 + fres * 0.45);
    }
    col = mix(bg, lit, exp(-dist * 0.045)) + glow * 0.75;
  }
  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
