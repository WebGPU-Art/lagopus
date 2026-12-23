// Demo: Volumetric Cosmic Nebula Flight (Shadertoy Nimitz / Duke Inspired VR180)
// Category: ST-VR180 (Shadertoy VR180 Volumetric Spatial Flythrough)
// Multi-octave rotated 3D FBM cosmic nebula clouds, ionized filaments, and dense 3D parallax star clusters.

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
  let a = hash11(fi * 1.13) * TAU;
  let r = 20.0 + hash11(fi * 2.39) * 320.0;
  let z = 360.0 - hash11(fi * 3.71) * 1800.0;
  particles_out[idx] = Particle(
    vec4f(r * cos(a), r * sin(a), z, hash11(fi * 5.19)),
    vec4f(0.0, 0.0, 62.0 + hash11(fi * 6.59) * 95.0, 0.8 + hash11(fi * 7.31) * 1.9)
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
    let fi = f32(idx) + fract(frame.time) * 41.0;
    let a = hash11(fi * 1.53) * TAU;
    let r = 20.0 + hash11(fi * 2.77) * 320.0;
    p = vec3f(r * cos(a), r * sin(a), -1450.0 + hash11(fi * 4.07) * 260.0);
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
  let px_size = clamp(pt.vel.w * 2.3 / max(proj.r + 1.2, 0.35), 1.1, 8.5);
  let ndc_off = vec2f(
    quad.x * px_size * 2.0 / max(frame.screen_wh.x, 1.0),
    quad.y * px_size * 2.0 / max(frame.screen_wh.y, 1.0)
  );
  out.position = vec4f(proj.ndc.xy + ndc_off, 0.0, 1.0);
  out.local_uv = quad;
  let star_c = mix(vec3f(0.68, 0.86, 1.0), vec3f(1.0, 0.82, 0.56), pt.pos.w);
  out.color = star_c * (0.7 + 0.3 * sin(frame.time * 2.2 + pt.pos.w * TAU));
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let core = exp(-r2 * 8.0) * 0.85 + exp(-r2 * 2.5) * 0.28;
  return vec4f(in.color * core, core * 0.72);
}

fn tri3(p: vec3f) -> vec3f {
  return abs(fract(p) - 0.5);
}

// Fast Nimitz-style 3D trigonometric FBM for silky volumetric clouds
fn nebula_density(p_in: vec3f, t: f32) -> vec2f {
  var p = p_in;
  let sw = rot2(p.xy, p.z * 0.14 * p_swirl() + t * 0.06);
  p = vec3f(sw.x, sw.y, p.z);
  let hollow = smoothstep(0.45, 2.2, length(p.xy));

  var q = p * 0.42;
  var amp = 0.52;
  var acc = 0.0;
  var ridge = 0.0;
  for (var i = 0; i < 5; i++) {
    let n = dot(sin(q), cos(q.yzx));
    acc += (0.5 + 0.5 * n) * amp;
    ridge += (1.0 - abs(n)) * amp;
    let r1 = rot2(q.xy, 0.72);
    let r2 = rot2(vec2f(r1.y, q.z), 0.58);
    q = vec3f(r1.x, r2.x, r2.y) * 1.92 + vec3f(1.3, 0.9, 1.7);
    amp *= 0.52;
  }
  let dens = max(0.0, (acc - 0.46) * 2.15) * hollow * p_density();
  return vec2f(dens, ridge);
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

  let fly_z = -t * 1.45;
  let ro = vec3f(sin(t * 0.22) * 0.35, cos(t * 0.18) * 0.28, fly_z)
    + (ray.origin - frame.camera_position) * 0.005;
  let rd = ray.dir;

  // Volumetric raymarch through nebula clouds
  var trans = 1.0;
  var col = vec3f(0.006, 0.008, 0.018);
  var dist = 0.65;
  let step_len = 0.28;

  for (var i = 0; i < 56; i++) {
    if (trans < 0.04) { break; }
    let p = ro + rd * dist;
    let d_res = nebula_density(p, t);
    let d = d_res.x;
    let ridge = d_res.y;
    if (d > 0.002) {
      let c_teal = vec3f(0.12, 0.78, 0.96);
      let c_violet = vec3f(0.72, 0.24, 0.95);
      let c_gold = vec3f(1.0, 0.68, 0.28);
      let phase = 0.5 + 0.5 * sin(p.z * 0.25 + ridge * 2.4);
      let neb_col = mix(mix(c_violet, c_teal, phase), c_gold, smoothstep(0.62, 1.05, ridge));
      let scatter = d * step_len * 0.72;
      col += trans * neb_col * scatter * (1.2 + 0.9 * p_glow());
      trans *= exp(-scatter * 0.85);
    }
    dist += step_len * (1.0 + dist * 0.035);
  }

  // Subtle distant galactic core glow ahead
  let core_align = pow(max(dot(rd, normalize(vec3f(0.06, 0.04, -1.0))), 0.0), 12.0);
  col += vec3f(0.95, 0.78, 0.55) * core_align * trans * 0.55 * p_glow();
  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
