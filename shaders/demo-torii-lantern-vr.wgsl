// Demo: Thousand Vermilion Torii Gates & Floating Lanterns (Original Japanese Architectural VR180)
// Category: ORIG-180 (Non-Shadertoy Original VR180 Spatial Art)
// Winding vermilion Torii gate colonnade over a calm dark mirror-pool with glowing lanterns and fireflies.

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
  let x = (hash11(fi * 1.33) - 0.5) * 340.0;
  let y = (hash11(fi * 2.57) - 0.35) * 240.0;
  let z = 320.0 - hash11(fi * 3.91) * 1450.0;
  particles_out[idx] = Particle(
    vec4f(x, y, z, hash11(fi * 5.29)),
    vec4f(0.0, 6.0 + hash11(fi * 6.41) * 9.0, 26.0 + hash11(fi * 7.23) * 42.0, 0.9 + hash11(fi * 8.17) * 1.7)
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
  p.x += sin(frame.time * 1.1 + pt.pos.w * TAU) * 10.0 * dt;
  p.y += cos(frame.time * 0.8 + pt.pos.w * TAU) * pt.vel.y * dt;
  if (p.z > 420.0) {
    let fi = f32(idx) + fract(frame.time) * 37.0;
    p = vec3f(
      (hash11(fi * 1.61) - 0.5) * 340.0,
      (hash11(fi * 2.83) - 0.35) * 240.0,
      -1150.0 + hash11(fi * 4.19) * 220.0
    );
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
  let px_size = clamp(pt.vel.w * 2.2 / max(proj.r + 1.2, 0.35), 1.1, 7.8);
  let ndc_off = vec2f(
    quad.x * px_size * 2.0 / max(frame.screen_wh.x, 1.0),
    quad.y * px_size * 2.0 / max(frame.screen_wh.y, 1.0)
  );
  out.position = vec4f(proj.ndc.xy + ndc_off, 0.0, 1.0);
  out.local_uv = quad;
  let blink = 0.55 + 0.45 * sin(frame.time * 3.0 + pt.pos.w * TAU);
  out.color = mix(vec3f(1.0, 0.78, 0.32), vec3f(1.0, 0.56, 0.68), pt.pos.w) * blink;
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.0) * 0.54;
  return vec4f(in.color * a, a);
}

fn torii_path(z: f32) -> f32 {
  return sin(z * 0.16) * 1.15 * p_curve();
}

fn map_torii(p_in: vec3f, t: f32) -> vec2f {
  // Mirror-calm water pool at y = -1.45
  let water = p_in.y + 1.45;
  // Stepping-stone walkway down the center
  let cx = p_in.x - torii_path(p_in.z);
  let walk = sd_box(vec3f(cx, p_in.y + 1.42, fract(p_in.z * 0.75 + 0.5) * 1.33 - 0.66), vec3f(0.82, 0.06, 0.54));

  // Repeating Torii gates every 2.0 units
  let period = 2.0;
  let gz = fract(p_in.z / period + 0.5) * period - period * 0.5;
  let gate_id = floor(p_in.z / period + 0.5);
  let ax = abs(cx);

  // Two tall cylindrical vermilion pillars (Hashira)
  let pillar = max(length(vec2f(ax - 1.32, gz)) - 0.15, abs(p_in.y - 0.25) - 1.75);
  // Dark stone base pedestals (Kamebara)
  let base = max(length(vec2f(ax - 1.32, gz)) - 0.20, abs(p_in.y + 1.28) - 0.24);
  // Lower tie beam (Nuki)
  let nuki = sd_box(vec3f(cx, p_in.y - 1.38, gz), vec3f(1.68, 0.10, 0.09));
  // Curved upper lintel (Kasagi) with graceful upturned ends
  let upturn = pow(clamp(ax / 1.95, 0.0, 1.0), 2.5) * 0.22;
  let kasagi = sd_box(vec3f(cx, p_in.y - 1.92 - upturn, gz), vec3f(1.98, 0.12, 0.14));
  // Center plaque (Gakuzuka)
  let plaque = sd_box(vec3f(cx, p_in.y - 1.65, gz), vec3f(0.16, 0.22, 0.08));

  // Hanging warm paper lanterns swaying gently on both sides
  let sway = sin(t * 1.2 + gate_id * 1.7) * 0.06;
  let lantern_p = vec3f(ax - 1.02 - sway, p_in.y - 0.85, gz);
  let lantern = length(lantern_p * vec3f(1.15, 0.78, 1.15)) - 0.19;

  // Floating water lanterns on the outer mirror pool
  let pool_z = fract(p_in.z / 3.4 + 0.5) * 3.4 - 1.7;
  let float_lan = sd_box(vec3f(ax - 2.35, p_in.y + 1.26, pool_z), vec3f(0.16, 0.18, 0.16)) - 0.02;

  let red_wood = min(min(pillar, nuki), kasagi);
  let dark_stone = min(min(base, plaque), walk);
  let glow_lan = min(lantern, float_lan);

  var d = water;
  var mat = 3.0; // water
  if (red_wood < d) { d = red_wood; mat = 1.0; } // vermilion lacquer
  if (dark_stone < d) { d = dark_stone; mat = 2.0; } // dark basalt
  if (glow_lan < d) { d = glow_lan; mat = 4.0; } // warm lantern
  return vec2f(d, mat);
}

fn calc_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.003, -0.003);
  return normalize(
    e.xyy * map_torii(p + e.xyy, t).x +
    e.yyx * map_torii(p + e.yyx, t).x +
    e.yxy * map_torii(p + e.yxy, t).x +
    e.xxx * map_torii(p + e.xxx, t).x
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

  let fly_z = -t * 1.25;
  let ro = vec3f(torii_path(fly_z), -0.22, fly_z) + (ray.origin - frame.camera_position) * 0.0045;
  let rd = ray.dir;

  var dist = 0.02;
  var hit = false;
  var mat = 0.0;
  var halo = vec3f(0.0);
  var steps = 0;

  for (var i = 0; i < 96; i++) {
    steps = i;
    let p = ro + rd * dist;
    let res = map_torii(p, t);
    mat = res.y;
    if (res.y > 3.5) {
      halo += vec3f(1.0, 0.58, 0.18) * exp(-abs(res.x) * 8.0) * 0.028 * p_lantern();
    }
    if (res.x < 0.002) {
      hit = true;
      break;
    }
    if (dist > 34.0) { break; }
    dist += res.x * 0.84;
  }

  let night_sky = mix(vec3f(0.022, 0.020, 0.048), vec3f(0.07, 0.04, 0.10), clamp(rd.y * 0.6 + 0.4, 0.0, 1.0));
  var col = night_sky + halo;
  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t);
    let lpos = vec3f(torii_path(p.z - 1.5), 0.75, p.z - 1.5);
    let ldir = normalize(lpos - p);
    let diff = max(dot(n, ldir), 0.0);
    let spec = pow(max(dot(reflect(-ldir, n), -rd), 0.0), 36.0);
    let fres = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
    let ao = exp(-f32(steps) * 0.020);

    var lit = vec3f(0.0);
    if (mat > 3.5) {
      // Glowing warm paper lantern with bamboo ribs
      let rib = 0.78 + 0.22 * cos(p.y * 42.0);
      lit = vec3f(1.65, 0.96, 0.36) * rib * p_lantern();
    } else if (mat > 2.5) {
      // Mirror-calm pool reflecting warm lanterns & vermilion gates
      let ripple = sin(p.x * 8.0 + t * 1.4) * cos(p.z * 6.0 - t * 1.1) * 0.04;
      let refl_glow = mix(vec3f(0.85, 0.18, 0.08), vec3f(1.0, 0.68, 0.24), clamp(fres + ripple, 0.0, 1.0));
      lit = vec3f(0.02, 0.03, 0.06) + refl_glow * (0.28 + fres * 0.75) * p_lantern() * 0.75 + vec3f(1.0, 0.8, 0.5) * spec * 0.6;
    } else if (mat > 1.5) {
      lit = vec3f(0.11, 0.12, 0.15) * (0.25 + diff * 0.95) * ao + vec3f(1.0, 0.7, 0.4) * spec * 0.35;
    } else {
      // Rich vermilion-red Torii lacquer
      let lacquer = vec3f(0.88, 0.16, 0.09);
      lit = lacquer * (0.28 + diff * 1.15) * ao + vec3f(1.0, 0.74, 0.44) * (spec * 0.75 + fres * 0.35);
    }
    col = mix(night_sky, lit, exp(-dist * 0.065)) + halo * 0.85;
  }
  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
