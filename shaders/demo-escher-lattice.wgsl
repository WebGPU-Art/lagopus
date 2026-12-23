// Demo: Escher Helical Viaduct & Mirror Arches (Shadertoy Knighty / Escher Inspired VR180)
// Category: ST-VR180 (Shadertoy VR180 Spatial Flythrough)
// Helical-twisted 3D infinite bridges, arches, colonnades, and warm lantern-lit mirror vaults.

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
  let a = hash11(fi * 1.41) * TAU;
  let r = 36.0 + hash11(fi * 2.63) * 155.0;
  let z = 300.0 - hash11(fi * 3.89) * 1400.0;
  particles_out[idx] = Particle(
    vec4f(r * cos(a), r * sin(a), z, hash11(fi * 5.27)),
    vec4f(0.0, 0.0, 40.0 + hash11(fi * 6.43) * 56.0, 0.85 + hash11(fi * 7.61) * 1.45)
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
    let a = hash11(fi * 1.69) * TAU;
    let r = 36.0 + hash11(fi * 2.81) * 155.0;
    p = vec3f(r * cos(a), r * sin(a), -1100.0 + hash11(fi * 4.27) * 200.0);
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
  let px_size = clamp(pt.vel.w * 2.0 / max(proj.r + 1.2, 0.35), 1.0, 7.2);
  let ndc_off = vec2f(
    quad.x * px_size * 2.0 / max(frame.screen_wh.x, 1.0),
    quad.y * px_size * 2.0 / max(frame.screen_wh.y, 1.0)
  );
  out.position = vec4f(proj.ndc.xy + ndc_off, 0.0, 1.0);
  out.local_uv = quad;
  out.color = mix(vec3f(1.0, 0.78, 0.42), vec3f(0.56, 0.72, 1.0), pt.pos.w);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.3) * 0.46;
  return vec4f(in.color * a, a);
}

fn map_escher(p_in: vec3f, t: f32) -> vec2f {
  var p = p_in;
  let tw = p.z * 0.11 * p_twist();
  let rxy = rot2(p.xy, tw);
  p = vec3f(rxy.x, rxy.y, p.z);
  let corridor = 0.78 - length(p.xy);

  // Repeat 3D architectural vault cell (period 3.0)
  let cell_p = fract(p / 3.0 + 0.5) * 3.0 - 1.5;
  let ap = abs(cell_p);

  // Orthogonal bridges & stepped viaduct beams
  let beam_x = sd_box(vec3f(cell_p.x, ap.y - 1.18, ap.z - 1.18), vec3f(1.6, 0.14, 0.18));
  let beam_y = sd_box(vec3f(ap.x - 1.18, cell_p.y, ap.z - 1.18), vec3f(0.14, 1.6, 0.18));
  let beam_z = sd_box(vec3f(ap.x - 1.18, ap.y - 1.18, cell_p.z), vec3f(0.18, 0.18, 1.6));

  // Carved Romanesque arches along the beams
  let arch_r = 0.58 * p_arch();
  let wall_x = max(sd_box(vec3f(ap.x - 1.24, cell_p.y, cell_p.z), vec3f(0.10, 1.5, 1.5)), arch_r - length(cell_p.yz));
  let wall_y = max(sd_box(vec3f(cell_p.x, ap.y - 1.24, cell_p.z), vec3f(1.5, 0.10, 1.5)), arch_r - length(cell_p.xz));

  // Hanging lantern nodes at bridge intersections
  let lantern = length(ap - vec3f(1.18, 1.18, 1.18)) - 0.24;

  let struct_d = min(min(beam_x, beam_y), min(beam_z, min(wall_x, wall_y)));
  let is_lantern = select(0.0, 1.0, lantern < struct_d);
  return vec2f(max(min(struct_d, lantern), corridor), is_lantern);
}

fn calc_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.0025, -0.0025);
  return normalize(
    e.xyy * map_escher(p + e.xyy, t).x +
    e.yyx * map_escher(p + e.yyx, t).x +
    e.yxy * map_escher(p + e.yxy, t).x +
    e.xxx * map_escher(p + e.xxx, t).x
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
  let ro = vec3f(0.0, 0.0, fly_z) + (ray.origin - frame.camera_position) * 0.0045;
  let rd = ray.dir;

  var dist = 0.02;
  var hit = false;
  var mat_id = 0.0;
  var glow = vec3f(0.0);
  var steps = 0;

  for (var i = 0; i < 96; i++) {
    steps = i;
    let p = ro + rd * dist;
    let res = map_escher(p, t);
    mat_id = res.y;
    if (res.y > 0.5) {
      glow += vec3f(1.0, 0.72, 0.30) * exp(-abs(res.x) * 9.0) * 0.032;
    } else {
      glow += vec3f(0.24, 0.42, 0.88) * exp(-abs(res.x) * 18.0) * 0.008;
    }
    if (res.x < 0.0018) {
      hit = true;
      break;
    }
    if (dist > 30.0) { break; }
    dist += res.x * 0.82;
  }

  var col = vec3f(0.014, 0.018, 0.036) + glow * p_glow();
  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t);
    let ldir = normalize(ro + vec3f(0.0, 0.3, -3.0) - p);
    let diff = max(dot(n, ldir), 0.0);
    let spec = pow(max(dot(reflect(-ldir, n), -rd), 0.0), 36.0);
    let fres = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
    let ao = exp(-f32(steps) * 0.024);

    let stone = mix(vec3f(0.22, 0.27, 0.38), vec3f(0.76, 0.80, 0.88), smoothstep(-0.3, 0.7, n.y));
    let lit = select(
      stone * (0.24 + diff * 1.05) * ao + vec3f(0.68, 0.80, 1.0) * (spec * 0.7 + fres * 0.5),
      vec3f(1.6, 1.15, 0.55) * p_glow(),
      mat_id > 0.5
    );
    col = mix(vec3f(0.018, 0.024, 0.048), lit, exp(-dist * 0.088)) + glow * p_glow() * 0.75;
  }
  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
