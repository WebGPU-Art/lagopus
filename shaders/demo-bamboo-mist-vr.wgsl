// Demo: Sunlit Emerald Bamboo Forest & Morning Mist (Original Natural Atmospheric VR180)
// Category: ORIG-180 (Non-Shadertoy Original VR180 Spatial Art)
// Towering segmented jade bamboo grove with swaying stalks, golden morning sunbeams, and drifting pollen.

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
  let x = (hash11(fi * 1.19) - 0.5) * 380.0;
  let y = (hash11(fi * 2.49) - 0.45) * 280.0;
  let z = 320.0 - hash11(fi * 3.83) * 1450.0;
  particles_out[idx] = Particle(
    vec4f(x, y, z, hash11(fi * 5.23)),
    vec4f(0.0, 5.0 + hash11(fi * 6.37) * 8.0, 22.0 + hash11(fi * 7.19) * 34.0, 0.8 + hash11(fi * 8.11) * 1.45)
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
  p.x += sin(frame.time * 0.9 + pt.pos.w * TAU) * 12.0 * dt;
  p.y += cos(frame.time * 0.6 + pt.pos.w * TAU) * pt.vel.y * dt;
  if (p.z > 420.0) {
    let fi = f32(idx) + fract(frame.time) * 29.0;
    p = vec3f(
      (hash11(fi * 1.51) - 0.5) * 380.0,
      (hash11(fi * 2.71) - 0.45) * 280.0,
      -1150.0 + hash11(fi * 4.13) * 220.0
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
  let px_size = clamp(pt.vel.w * 2.1 / max(proj.r + 1.2, 0.35), 1.0, 7.2);
  let ndc_off = vec2f(
    quad.x * px_size * 2.0 / max(frame.screen_wh.x, 1.0),
    quad.y * px_size * 2.0 / max(frame.screen_wh.y, 1.0)
  );
  out.position = vec4f(proj.ndc.xy + ndc_off, 0.0, 1.0);
  out.local_uv = quad;
  out.color = mix(vec3f(0.95, 1.0, 0.62), vec3f(0.65, 1.0, 0.72), pt.pos.w);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.2) * 0.48;
  return vec4f(in.color * a, a);
}

fn trail_x(z: f32) -> f32 {
  return sin(z * 0.18) * 1.1;
}

fn map_bamboo(p_in: vec3f, t: f32) -> vec2f {
  // Mossy undulating forest floor
  let ground = p_in.y + 1.65 - 0.14 * sin(p_in.x * 0.7) * cos(p_in.z * 0.6);

  // Clear central forest footpath along trail_x(z)
  let dx_trail = abs(p_in.x - trail_x(p_in.z));
  let path_clear = 1.05 - dx_trail;

  // 2D staggered bamboo grove grid
  let cell_sz = 1.35 / max(p_density(), 0.5);
  let cell_id = floor(p_in.xz / cell_sz);
  let h1 = hash21(cell_id);
  let h2 = hash21(cell_id + vec2f(17.3, 41.7));
  let jitter = (vec2f(h1, h2) - 0.5) * cell_sz * 0.58;

  // Gentle breeze sway increasing with height
  let sway_x = sin(t * 0.85 + h1 * TAU + p_in.y * 0.18) * 0.09 * max(p_in.y + 1.6, 0.0) * p_breeze();
  let sway_z = cos(t * 0.72 + h2 * TAU + p_in.y * 0.15) * 0.06 * max(p_in.y + 1.6, 0.0) * p_breeze();

  let local_xz = fract(p_in.xz / cell_sz) * cell_sz - cell_sz * 0.5 - jitter - vec2f(sway_x, sway_z);
  let base_r = 0.075 + h1 * 0.065;
  // Bamboo node rings every 0.85 units vertically
  let node_ring = exp(-abs(fract(p_in.y * 1.15 + h2) - 0.5) * 32.0) * 0.018;
  let stalk = length(local_xz) - (base_r + node_ring);

  // Keep bamboo outside the central walking trail
  let grove = max(stalk, path_clear);

  let is_ground = select(0.0, 1.0, ground < grove);
  return vec2f(min(grove, ground), select(h1, -1.0, is_ground > 0.5));
}

fn calc_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.003, -0.003);
  return normalize(
    e.xyy * map_bamboo(p + e.xyy, t).x +
    e.yyx * map_bamboo(p + e.yyx, t).x +
    e.yxy * map_bamboo(p + e.yxy, t).x +
    e.xxx * map_bamboo(p + e.xxx, t).x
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
  let ro = vec3f(trail_x(fly_z), -0.15, fly_z) + (ray.origin - frame.camera_position) * 0.0045;
  let rd = ray.dir;

  let sun_dir = normalize(vec3f(0.38, 0.62, -0.68));
  var dist = 0.02;
  var hit = false;
  var id = 0.0;
  var mist_acc = vec3f(0.0);
  var steps = 0;

  for (var i = 0; i < 92; i++) {
    steps = i;
    let p = ro + rd * dist;
    let res = map_bamboo(p, t);
    id = res.y;

    // Slanted morning sunbeams slicing through the bamboo canopy
    let beam_wave = pow(0.5 + 0.5 * sin(p.x * 1.6 - p.y * 0.9 + p.z * 0.55), 4.0);
    mist_acc += vec3f(0.95, 0.94, 0.68) * beam_wave * exp(-dist * 0.09) * 0.009 * p_mist();

    if (res.x < 0.002) {
      hit = true;
      break;
    }
    if (dist > 32.0) { break; }
    dist += res.x * 0.78;
  }

  let sky_bg = mix(vec3f(0.09, 0.22, 0.18), vec3f(0.72, 0.86, 0.64), clamp(rd.y * 0.6 + 0.45, 0.0, 1.0));
  let sun_halo = vec3f(1.0, 0.94, 0.68) * pow(max(dot(rd, sun_dir), 0.0), 10.0) * 0.75 * p_mist();
  var col = sky_bg + sun_halo + mist_acc;

  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t);
    let diff = max(dot(n, sun_dir), 0.0);
    let sss = max(dot(-n, sun_dir), 0.0) * 0.42;
    let spec = pow(max(dot(reflect(-sun_dir, n), -rd), 0.0), 26.0);
    let ao = exp(-f32(steps) * 0.022);

    var lit = vec3f(0.0);
    if (id < -0.5) {
      // Mossy forest path
      let moss = mix(vec3f(0.08, 0.18, 0.10), vec3f(0.24, 0.36, 0.16), smoothstep(0.6, 1.6, abs(p.x - trail_x(p.z))));
      lit = moss * (0.28 + diff * 1.05) * ao;
    } else {
      // Segmented emerald-jade bamboo stalk
      let jade = mix(vec3f(0.14, 0.46, 0.22), vec3f(0.36, 0.68, 0.28), id);
      let ring = smoothstep(0.45, 0.5, abs(fract(p.y * 1.15 + id) - 0.5));
      let stalk_col = mix(jade, vec3f(0.76, 0.84, 0.52), ring * 0.45);
      lit = stalk_col * (0.25 + diff * 1.05 + sss * 0.8) * ao + vec3f(0.95, 1.0, 0.72) * spec * 0.45;
    }
    col = mix(sky_bg + sun_halo * 0.5, lit, exp(-dist * 0.072 * p_mist())) + mist_acc * 0.75;
  }
  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
