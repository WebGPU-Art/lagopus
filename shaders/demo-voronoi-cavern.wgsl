// Demo: Voronoi Bioluminescent Crystal Cavern (Shadertoy Shane Biomine Inspired VR180)
// Category: ST-VR180 (Shadertoy VR180 Spatial Flythrough)
// Winding subterranean cavern sculpted by 3D cellular Voronoi ridges with glowing emerald & magma veins.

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
  let a = hash11(fi * 1.49) * TAU;
  let r = 24.0 + hash11(fi * 2.67) * 140.0;
  let z = 300.0 - hash11(fi * 3.83) * 1350.0;
  particles_out[idx] = Particle(
    vec4f(r * cos(a), r * sin(a), z, hash11(fi * 5.37)),
    vec4f(0.0, 0.0, 34.0 + hash11(fi * 6.71) * 52.0, 0.9 + hash11(fi * 7.53) * 1.5)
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
  p.y += sin(frame.time * 0.9 + pt.pos.w * TAU) * 8.0 * dt;
  if (p.z > 420.0) {
    let fi = f32(idx) + fract(frame.time) * 27.0;
    let a = hash11(fi * 1.61) * TAU;
    let r = 24.0 + hash11(fi * 2.79) * 140.0;
    p = vec3f(r * cos(a), r * sin(a), -1050.0 + hash11(fi * 4.29) * 200.0);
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
  let px_size = clamp(pt.vel.w * 2.1 / max(proj.r + 1.2, 0.35), 1.1, 7.5);
  let ndc_off = vec2f(
    quad.x * px_size * 2.0 / max(frame.screen_wh.x, 1.0),
    quad.y * px_size * 2.0 / max(frame.screen_wh.y, 1.0)
  );
  out.position = vec4f(proj.ndc.xy + ndc_off, 0.0, 1.0);
  out.local_uv = quad;
  out.color = mix(vec3f(0.18, 1.0, 0.68), vec3f(1.0, 0.56, 0.20), pt.pos.w);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.1) * 0.5;
  return vec4f(in.color * a, a);
}

fn cavern_path(z: f32) -> vec2f {
  return vec2f(sin(z * 0.28) * 0.85, cos(z * 0.21) * 0.52);
}

// Fast 3D cellular Voronoi-like crystal ridge function
fn voronoi3d(p: vec3f) -> vec2f {
  let n = floor(p);
  let f = fract(p);
  var f1 = 8.0;
  var f2 = 8.0;
  for (var k = -1; k <= 1; k++) {
    for (var j = -1; j <= 1; j++) {
      for (var i = -1; i <= 1; i++) {
        let g = vec3f(f32(i), f32(j), f32(k));
        let cell = n + g;
        let o = vec3f(
          fract(sin(dot(cell, vec3f(127.1, 311.7, 74.7))) * 43758.5453),
          fract(sin(dot(cell, vec3f(269.5, 183.3, 246.1))) * 43758.5453),
          fract(sin(dot(cell, vec3f(113.5, 271.9, 124.6))) * 43758.5453)
        );
        let r = g + o * 0.82 - f;
        let d = dot(r, r);
        if (d < f1) {
          f2 = f1;
          f1 = d;
        } else if (d < f2) {
          f2 = d;
        }
      }
    }
  }
  return vec2f(sqrt(f1), sqrt(f2) - sqrt(f1));
}

fn map_cavern(p_in: vec3f, t: f32) -> vec2f {
  let path = cavern_path(p_in.z);
  let q = vec3f(p_in.x - path.x, p_in.y - path.y, p_in.z);
  let freq = p_cell_freq();
  let v = voronoi3d(p_in * 0.65 * freq);
  let ridge = v.y;
  let disp = (0.55 - v.x) * 0.58 + smoothstep(0.0, 0.22, ridge) * 0.14;
  let tube = 1.48 * p_carve() - length(q.xy) - disp;
  return vec2f(tube, ridge);
}

fn calc_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.004, -0.004);
  return normalize(
    e.xyy * map_cavern(p + e.xyy, t).x +
    e.yyx * map_cavern(p + e.yyx, t).x +
    e.yxy * map_cavern(p + e.yxy, t).x +
    e.xxx * map_cavern(p + e.xxx, t).x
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

  let fly_z = -t * 1.05;
  let ep = cavern_path(fly_z);
  let ro = vec3f(ep.x, ep.y, fly_z) + (ray.origin - frame.camera_position) * 0.0042;
  let rd = ray.dir;

  var dist = 0.02;
  var hit = false;
  var ridge = 0.0;
  var glow = vec3f(0.0);
  var steps = 0;

  for (var i = 0; i < 84; i++) {
    steps = i;
    let p = ro + rd * dist;
    let res = map_cavern(p, t);
    ridge = res.y;
    let vein = exp(-ridge * 14.0) * exp(-abs(res.x) * 4.0) * 0.018;
    let vcol = mix(vec3f(0.12, 0.96, 0.68), vec3f(1.0, 0.46, 0.14), 0.5 + 0.5 * sin(p.z * 0.4 + t * 0.5));
    glow += vcol * vein;
    if (res.x < 0.0025) {
      hit = true;
      break;
    }
    if (dist > 24.0) { break; }
    dist += res.x * 0.72;
  }

  var col = vec3f(0.008, 0.018, 0.024) + glow * p_vein_glow();
  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t);
    let lpos = vec3f(cavern_path(p.z - 2.2), p.z - 2.2);
    let ldir = normalize(lpos - p);
    let diff = max(dot(n, ldir), 0.0);
    let spec = pow(max(dot(reflect(-ldir, n), -rd), 0.0), 40.0);
    let fres = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
    let ao = exp(-f32(steps) * 0.026);

    let basalt = vec3f(0.09, 0.14, 0.18);
    let crystal = vec3f(0.16, 0.58, 0.62);
    let vein_mask = exp(-ridge * 18.0);
    let vein_col = mix(vec3f(0.14, 1.0, 0.72), vec3f(1.0, 0.50, 0.16), 0.5 + 0.5 * sin(p.z * 0.4 + t * 0.5));
    let albedo = mix(basalt, crystal, smoothstep(0.08, 0.45, ridge));
    let lit = albedo * (0.22 + diff * 1.1) * ao + vein_col * vein_mask * 1.6 * p_vein_glow() + vec3f(0.65, 0.96, 0.92) * (spec * 0.8 + fres * 0.45);
    col = mix(vec3f(0.010, 0.024, 0.032), lit, exp(-dist * 0.11)) + glow * p_vein_glow() * 0.65;
  }
  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
