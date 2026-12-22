// Demo: Exact 4D Hopf Fibration (S^3 -> S^2 Clifford Torus Interlocking Fiber Bundles)
// Category: TOPO (4D Topology)
// 1,024 interlocking circular fibers x 48 segments = 49,152 GPU-computed 4D-rotated ribbon nodes.

#import optics::frame
#import optics::params
#import optics::math
#import optics::sdf
#import optics::volume

const SEGMENTS: u32 = 48u;

struct Particle {
  pos: vec4f, // xyz: world pos, w: fiber torus layer [0, 1]
  vel: vec4f, // xyz: fiber tangent, w: fiber hue phase
};

@group(1) @binding(0) var<storage, read> particles_in: array<Particle>;
@group(1) @binding(1) var<storage, read_write> particles_out: array<Particle>;
@group(2) @binding(0) var scene_sampler: sampler;
@group(2) @binding(1) var scene_tex: texture_2d<f32>;

// Exact Hopf fiber point on S^3 for base point (eta, xi2) on S^2 and fiber angle xi1 in [0, 2*PI),
// followed by 4D isoclinic rotation and stereographic projection S^3 -> R^3!
fn hopf_point(eta: f32, xi2: f32, xi1: f32, rot4_a: f32, rot4_b: f32, scale: f32) -> vec3f {
  let c_eta = cos(eta);
  let s_eta = sin(eta);
  let a = xi1 + xi2;
  let b = xi1 - xi2;
  var q = vec4f(
    c_eta * cos(a),
    c_eta * sin(a),
    s_eta * cos(b),
    s_eta * sin(b)
  );

  // Smooth 4D double-plane rotation (XW and YZ planes)
  let xw = rot2(vec2f(q.x, q.w), rot4_a);
  q.x = xw.x;
  q.w = xw.y;
  let yz = rot2(vec2f(q.y, q.z), rot4_b);
  q.y = yz.x;
  q.z = yz.y;

  // Stereographic projection from pole w = 1 (clamped safely to avoid infinity)
  let denom = max(1.18 - q.w, 0.24);
  return (q.xyz / denom) * scale;
}

fn eval_hopf_node(idx: u32, count: u32, t: f32) -> Particle {
  let fid = idx / SEGMENTS;
  let seg = idx % SEGMENTS;
  let total_fibers = max(1u, count / SEGMENTS);

  // Organize fibers into 5 nested Clifford tori with distinct latitudes eta
  let num_tori = 5u;
  let torus_idx = fid % num_tori;
  let in_torus = fid / num_tori;
  let per_torus = max(1u, total_fibers / num_tori);

  let layer_u = (f32(torus_idx) + 0.5) / f32(num_tori);
  let eta = mix(0.24, 1.32, layer_u) * p_spread();
  let xi2 = (f32(in_torus) / f32(per_torus)) * TAU + f32(torus_idx) * 0.45;
  let xi1 = (f32(seg) / f32(SEGMENTS)) * TAU + t * 0.35;
  let xi1_next = xi1 + 0.04;

  let rot4_a = t * 0.28 * p_rot4d();
  let rot4_b = t * 0.19 * p_rot4d();
  let scale = 128.0;

  let p0 = hopf_point(eta, xi2, xi1, rot4_a, rot4_b, scale);
  let p1 = hopf_point(eta, xi2, xi1_next, rot4_a, rot4_b, scale);
  let tan_v = normalize(p1 - p0 + vec3f(0.0001));
  let hue_phase = fract(layer_u * 0.65 + (f32(in_torus) / f32(per_torus)) * 0.35);
  return Particle(vec4f(p0, layer_u), vec4f(tan_v, hue_phase));
}

@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  let count = arrayLength(&particles_out);
  if (idx >= count) { return; }
  particles_out[idx] = eval_hopf_node(idx, count, 0.0);
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  let count = arrayLength(&particles_in);
  if (idx >= count) { return; }
  particles_out[idx] = eval_hopf_node(idx, count, frame.time * p_speed());
}

struct ParticleVertOut {
  @builtin(position) position: vec4f,
  @location(0) local_x: f32,
  @location(1) color: vec3f,
};

@vertex
fn particle_vert(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> ParticleVertOut {
  var out: ParticleVertOut;
  let fid = iid / SEGMENTS;
  let seg = iid % SEGMENTS;
  let next_seg = (seg + 1u) % SEGMENTS;

  let j0 = particles_in[fid * SEGMENTS + seg];
  let j1 = particles_in[fid * SEGMENTS + next_seg];
  let p0 = j0.pos.xyz;
  let p1 = j1.pos.xyz;
  if (length(p1 - p0) > 140.0) {
    out.position = vec4f(2.0, 2.0, 2.0, 1.0);
    out.local_x = 0.0;
    out.color = vec3f(0.0);
    return out;
  }

  let eye_pos = frame.camera_position - frame.cone_back_scale * frame.look_distance * frame.forward;
  let side0 = normalize(cross(normalize(p0 - eye_pos), j0.vel.xyz) + frame.rightward * 0.001);
  let side1 = normalize(cross(normalize(p1 - eye_pos), j1.vel.xyz) + frame.rightward * 0.001);

  let corners = array<vec2f, 6>(
    vec2f(-1.0, 0.0), vec2f(1.0, 0.0), vec2f(-1.0, 1.0),
    vec2f(-1.0, 1.0), vec2f(1.0, 0.0), vec2f(1.0, 1.0)
  );
  let c = corners[vid % 6u];
  let w = 1.45 * p_fiber_width();
  let wp = select(p1, p0, c.y > 0.5) + select(side1, side0, c.y > 0.5) * (c.x * w);
  let proj = project_point(wp);
  if (!proj.visible) {
    out.position = vec4f(2.0, 2.0, 2.0, 1.0);
    out.local_x = 0.0;
    out.color = vec3f(0.0);
    return out;
  }

  out.position = vec4f(proj.ndc, 1.0);
  out.local_x = c.x;

  // Distinct harmonic color per Clifford torus (sapphire, ice-cyan, amethyst, warm gold, coral-rose)
  let layer = j0.pos.w;
  let hue = fract(0.55 + layer * 0.52 + p_color_shift());
  let depth_fade = clamp(exp(-length(wp - eye_pos) * 0.00055), 0.35, 1.0);
  out.color = hsl_to_rgb(hue, 0.82, 0.50) * (0.21 * depth_fade);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let ax = abs(in.local_x);
  if (ax > 1.0) { discard; }
  let core = pow(max(1.0 - ax * ax, 0.0), 1.35);
  return vec4f(in.color * (0.55 + 0.95 * core), core * 0.55);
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
  let up = clamp(ray.dir.y * 0.5 + 0.5, 0.0, 1.0);
  let bg = mix(vec3f(0.008, 0.012, 0.028), vec3f(0.022, 0.032, 0.068), up);
  let crisp = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;
  let halo = textureSampleLevel(scene_tex, scene_sampler, in.uv, 2.0).rgb;
  let col = bg + crisp * 0.92 + halo * 0.38;
  return vec4f(aces_tonemap(col), 1.0);
}
