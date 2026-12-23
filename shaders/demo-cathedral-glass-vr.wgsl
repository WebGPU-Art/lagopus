// Demo: Gothic Stained-Glass Cathedral Light Nave (Original Architectural VR180)
// Category: ORIG-180 (Non-Shadertoy Original VR180 Spatial Art)
// Vaulted Gothic nave with luminous stained-glass rose arches, rainbow Tyndall light beams, and mirror floor.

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
  let x = (hash11(fi * 1.21) - 0.5) * 320.0;
  let y = (hash11(fi * 2.43) - 0.35) * 280.0;
  let z = 320.0 - hash11(fi * 3.89) * 1450.0;
  particles_out[idx] = Particle(
    vec4f(x, y, z, hash11(fi * 5.17)),
    vec4f(0.0, 4.0 + hash11(fi * 6.31) * 7.0, 28.0 + hash11(fi * 7.13) * 38.0, 0.85 + hash11(fi * 8.23) * 1.5)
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
  p.y += sin(frame.time * 0.7 + pt.pos.w * TAU) * pt.vel.y * dt;
  if (p.z > 420.0) {
    let fi = f32(idx) + fract(frame.time) * 31.0;
    p = vec3f(
      (hash11(fi * 1.47) - 0.5) * 320.0,
      (hash11(fi * 2.69) - 0.35) * 280.0,
      -1150.0 + hash11(fi * 4.11) * 220.0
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
  let px_size = clamp(pt.vel.w * 2.0 / max(proj.r + 1.2, 0.35), 1.0, 7.0);
  let ndc_off = vec2f(
    quad.x * px_size * 2.0 / max(frame.screen_wh.x, 1.0),
    quad.y * px_size * 2.0 / max(frame.screen_wh.y, 1.0)
  );
  out.position = vec4f(proj.ndc.xy + ndc_off, 0.0, 1.0);
  out.local_uv = quad;
  out.color = hsl_to_rgb(fract(pt.pos.w * 0.75 + 0.05), 0.75, 0.72);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.2) * 0.45;
  return vec4f(in.color * a, a);
}

// Gothic pointed arch distance in 2D
fn pointed_arch_2d(p: vec2f, half_w: f32, height: f32) -> f32 {
  let ax = abs(p.x);
  let y = p.y;
  let r = half_w * 1.45;
  let c = vec2f(-half_w * 0.45, height * 0.28);
  let d_arc = length(vec2f(ax, max(y, c.y)) - c) - r;
  let d_wall = ax - half_w;
  return select(d_wall, d_arc, y > c.y);
}

fn map_cathedral(p: vec3f) -> vec2f {
  // Polished marble floor at y = -1.65
  let floor_d = p.y + 1.65;

  // Repeating Gothic bay along Z (period 3.2)
  let bay_z = fract(p.z / 3.2 + 0.5) * 3.2 - 1.6;
  let ax = abs(p.x);

  // Outer nave walls & pointed vault ceiling
  let arch_shell = -pointed_arch_2d(vec2f(p.x, p.y + 0.15), 2.55, 3.4);

  // Clustered stone piers every 3.2 units
  let pier_xy = vec2f(ax - 2.25, bay_z);
  let pier_main = length(pier_xy) - 0.28;
  let pier_sub = length(vec2f(abs(pier_xy.x) - 0.18, abs(pier_xy.y) - 0.16)) - 0.11;
  let pier = min(pier_main, pier_sub);

  // Transverse pointed ceiling ribs
  let rib_dist = abs(pointed_arch_2d(vec2f(p.x, p.y + 0.15), 2.38, 3.22));
  let rib = max(rib_dist - 0.09, abs(bay_z) - 0.11);

  // Side stained-glass lancet window recesses
  let win_frame = max(abs(ax - 2.52) - 0.14, abs(bay_z) - 0.85);
  let win_arch = max(win_frame, -p.y - 0.55);

  let stone = min(min(arch_shell, pier), rib);
  let is_floor = select(0.0, 2.0, floor_d < stone);
  let is_glass = select(0.0, 1.0, (ax > 2.38) && (abs(bay_z) < 0.72) && (p.y > -0.45) && (p.y < 1.95));
  let mat = select(is_glass, 2.0, is_floor > 1.5);
  return vec2f(min(stone, floor_d), mat);
}

fn calc_normal(p: vec3f) -> vec3f {
  let e = vec2f(0.003, -0.003);
  return normalize(
    e.xyy * map_cathedral(p + e.xyy).x +
    e.yyx * map_cathedral(p + e.yyx).x +
    e.yxy * map_cathedral(p + e.yxy).x +
    e.xxx * map_cathedral(p + e.xxx).x
  );
}

fn stained_glass_color(p: vec3f, t: f32) -> vec3f {
  let bay_id = floor(p.z / 3.2 + 0.5);
  let bay_z = fract(p.z / 3.2 + 0.5) * 3.2 - 1.6;
  let ang = atan2(p.y - 0.75, bay_z);
  let rad = length(vec2f(bay_z, p.y - 0.75));
  let petal = sin(ang * 6.0 + bay_id * 1.1) * cos(rad * 7.5);
  let lead = smoothstep(0.06, 0.12, abs(petal));
  let hue = fract(bay_id * 0.19 + rad * 0.35 + sin(t * 0.15) * 0.08 + select(0.0, 0.5, p.x > 0.0));
  return hsl_to_rgb(hue, 0.92, 0.56) * lead * p_glass_glow();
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

  let fly_z = -t * 1.05;
  let ro = vec3f(sin(t * 0.18) * 0.22, -0.35 + sin(t * 0.24) * 0.08, fly_z)
    + (ray.origin - frame.camera_position) * 0.0045;
  let rd = ray.dir;

  var dist = 0.02;
  var hit = false;
  var mat = 0.0;
  var shafts = vec3f(0.0);
  var steps = 0;

  for (var i = 0; i < 92; i++) {
    steps = i;
    let p = ro + rd * dist;
    let res = map_cathedral(p);
    mat = res.y;

    // Volumetric stained-glass sunbeams slanting across the nave
    let bay_z = fract(p.z / 3.2 + 0.5) * 3.2 - 1.6;
    let slant = abs((p.x + p.y * 0.72) - 0.85);
    let beam = exp(-slant * 1.6) * exp(-abs(bay_z) * 1.8) * smoothstep(-1.6, 0.6, p.y);
    let bay_id = floor(p.z / 3.2 + 0.5);
    let bcol = hsl_to_rgb(fract(bay_id * 0.19 + 0.08), 0.88, 0.58);
    shafts += bcol * beam * 0.009 * p_sunbeams();

    if (res.x < 0.002) {
      hit = true;
      break;
    }
    if (dist > 34.0) { break; }
    dist += res.x * 0.85;
  }

  // Distant glowing stained-glass rose window at the nave vanishing point
  let rose_dir = normalize(vec3f(0.0, 0.12, -1.0));
  let rose_align = max(dot(rd, rose_dir), 0.0);
  let rose_ang = atan2(rd.y - 0.12, rd.x);
  let rose_petals = pow(0.5 + 0.5 * cos(rose_ang * 12.0 + t * 0.2), 2.0);
  let rose_glow = hsl_to_rgb(fract(rose_ang / TAU + t * 0.03), 0.85, 0.58)
    * pow(rose_align, 22.0) * (0.6 + 0.8 * rose_petals) * p_glass_glow();

  var col = vec3f(0.015, 0.018, 0.032) + shafts + rose_glow;
  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p);
    let ldir = normalize(vec3f(0.45, 0.82, 0.32));
    let diff = max(dot(n, ldir), 0.0);
    let spec = pow(max(dot(reflect(-ldir, n), -rd), 0.0), 32.0);
    let ao = exp(-f32(steps) * 0.022);

    let bay_id = floor(p.z / 3.2 + 0.5);
    let stain_tint = hsl_to_rgb(fract(bay_id * 0.19 + 0.08), 0.82, 0.55);

    var lit = vec3f(0.0);
    if (mat > 1.5) {
      // Reflective checkered marble nave floor catching stained-glass colors
      let tile = step(0.0, sin(p.x * 3.14159) * sin(p.z * 3.14159));
      let marble = mix(vec3f(0.10, 0.11, 0.15), vec3f(0.24, 0.25, 0.30), tile);
      let fres = pow(1.0 - max(dot(n, -rd), 0.0), 2.8);
      lit = marble * (0.3 + diff * 0.8) * ao + stain_tint * (0.28 + fres * 0.65) * p_glass_glow() * 0.65 + vec3f(1.0) * spec * 0.5;
    } else if (mat > 0.5) {
      lit = stained_glass_color(p, t) * 1.45;
    } else {
      let stone = vec3f(0.32, 0.30, 0.34);
      let warm_bounce = stain_tint * (0.22 + 0.35 * max(dot(n, vec3f(-sign(p.x), 0.2, 0.0)), 0.0));
      lit = (stone * (0.26 + diff * 0.95) + warm_bounce) * ao + vec3f(0.9, 0.85, 0.78) * spec * 0.35;
    }
    col = mix(vec3f(0.02, 0.024, 0.045) + rose_glow, lit, exp(-dist * 0.068)) + shafts * 0.85;
  }
  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
