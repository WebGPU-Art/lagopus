// Demo 9: Colossal 3D Lorenz Strange Attractor — 100% Opaque, Smooth Constant-Length Curved Strips
// 16,384 smooth curved strips x 8 joints (7 seamless segments) = 131,072 GPU-evaluated nodes.
// Constant arc-length integration guarantees strips stay long & gracefully curved even at slow/zero speed;
// shared per-joint analytical tangents & uniform strip width eliminate triangular darts and angular kinks.

#import optics::frame
#import optics::params
#import optics::math
#import optics::sdf
#import optics::volume

const SEGMENTS: u32 = 8u;          // 8 joints = 7 seamlessly stitched curved segments per strip
const SEG_ARC_WORLD: f32 = 22.0;   // fixed 22 world-units per segment -> ~154-unit smooth curved strip!
const LORENZ_SCALE: f32 = 58.0;
const LORENZ_Z_OFFSET: f32 = 25.0;

struct Particle {
  pos: vec4f, // xyz: world joint pos, w: ribbon identity phase [0, 1)
  vel: vec4f, // xyz: unit world tangent at joint, w: uniform strip half-width
};

@group(1) @binding(0) var<storage, read> particles_in: array<Particle>;
@group(1) @binding(1) var<storage, read_write> particles_out: array<Particle>;
@group(2) @binding(0) var scene_sampler: sampler;
@group(2) @binding(1) var scene_tex: texture_2d<f32>;

fn lorenz_deriv(l: vec3f, sigma: f32, rho: f32, beta: f32) -> vec3f {
  return vec3f(
    sigma * (l.y - l.x),
    l.x * (rho - l.z) - l.y,
    l.x * l.y - beta * l.z
  );
}

fn lorenz_to_world(l: vec3f) -> vec3f {
  return vec3f(l.x, l.z - LORENZ_Z_OFFSET, l.y) * LORENZ_SCALE;
}

fn world_to_lorenz(w: vec3f) -> vec3f {
  let u = w / LORENZ_SCALE;
  return vec3f(u.x, u.z, u.y + LORENZ_Z_OFFSET);
}

fn lorenz_world_tangent(l: vec3f, sigma: f32, rho: f32, beta: f32) -> vec3f {
  let d = lorenz_deriv(l, sigma, rho, beta);
  let wv = vec3f(d.x, d.z, d.y);
  let len = length(wv);
  return select(vec3f(0.0, 1.0, 0.0), wv / len, len > 1e-5);
}

// Step backward along the exact Lorenz streamline by a FIXED world arc-length `arc_world` (RK2 midpoint),
// so every strip has a uniform, speed-independent, gracefully curved 7-segment body!
fn march_streamline_back(l_start: vec3f, steps: u32, arc_world: f32, sigma: f32, rho: f32, beta: f32) -> vec3f {
  var l = l_start;
  let ds_lorenz = arc_world / LORENZ_SCALE;
  for (var s = 0u; s < steps; s++) {
    let d1 = lorenz_deriv(l, sigma, rho, beta);
    let n1 = d1 / max(length(d1), 1e-4);
    let mid = l - n1 * (ds_lorenz * 0.5);
    let d2 = lorenz_deriv(mid, sigma, rho, beta);
    let n2 = d2 / max(length(d2), 1e-4);
    l -= n2 * ds_lorenz;
  }
  return l;
}

// Persistent per-strip jewel-tone color identity (restrained richness, zero white blowout):
// Each strip holds ONE solid color along its body while neighboring strips carry contrasting hues.
fn ribbon_signature_color(phase: f32) -> vec3f {
  let h0 = hash11(phase * 193.713 + 0.17);
  let h1 = hash11(phase * 419.231 + 1.31);
  let h2 = hash11(phase * 733.917 + 2.73);

  var hue: f32 = 0.56;
  if (h0 < 0.17) {
    hue = 0.54 + (h1 - 0.5) * 0.04; // vivid cerulean-cyan
  } else if (h0 < 0.34) {
    hue = 0.63 + (h1 - 0.5) * 0.04; // deep royal sapphire
  } else if (h0 < 0.50) {
    hue = 0.41 + (h1 - 0.5) * 0.04; // rich emerald-jade
  } else if (h0 < 0.67) {
    hue = 0.79 + (h1 - 0.5) * 0.05; // orchid-amethyst violet
  } else if (h0 < 0.84) {
    hue = 0.96 + (h1 - 0.5) * 0.04; // crimson-coral rose
  } else {
    hue = 0.10 + (h1 - 0.5) * 0.04; // burnished amber-gold
  }

  let sat = 0.86 + h2 * 0.12;
  let lit = 0.32 + h1 * 0.11;
  return hsl_to_rgb(fract(hue), sat, lit);
}

// ============================================================================
// STAGE 0: GPU Initialization — 16,384 Smooth Curved Strips on the Lorenz Manifold
// ============================================================================
@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  let count = arrayLength(&particles_out);
  if (idx >= count) {
    return;
  }
  let rid = idx / SEGMENTS;
  let seg = idx % SEGMENTS;
  let fr = f32(rid);
  let phase = fr / f32(max(1u, count / SEGMENTS));

  let sgn = select(1.0, -1.0, fract(fr * 0.5) < 0.25);
  var head_l = vec3f(
    sgn * (2.2 + hash11(fr * 0.713) * 18.0),
    sgn * (2.2 + hash11(fr * 1.437) * 18.0),
    8.0 + hash11(fr * 2.191) * 32.0
  );

  let sigma = 10.0;
  let rho = 28.0;
  let beta = 2.6667;
  let warm_dt = 0.007;
  let extra_steps = u32(hash11(fr * 3.71) * 220.0);
  for (var k = 0u; k < 120u + extra_steps; k++) {
    let k1 = lorenz_deriv(head_l, sigma, rho, beta);
    let k2 = lorenz_deriv(head_l + k1 * (warm_dt * 0.5), sigma, rho, beta);
    head_l += k2 * warm_dt;
  }

  // Place joint `seg` (0 = head, 7 = tail) at exact fixed arc-length steps along the smooth Lorenz curve
  let joint_l = march_streamline_back(head_l, seg, SEG_ARC_WORLD, sigma, rho, beta);
  let world_p = lorenz_to_world(joint_l);
  let world_tan = lorenz_world_tangent(joint_l, sigma, rho, beta);
  let h_w = hash11(fr * 4.13);
  let width = mix(2.4, 4.4, h_w);
  particles_out[idx] = Particle(vec4f(world_p, phase), vec4f(world_tan, width));
}

// ============================================================================
// STAGE 1: Slow RK2 Head Advection + Exact Constant-Arc-Length Curved Body Reconstruction
// ============================================================================
@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  let count = arrayLength(&particles_in);
  if (idx >= count) {
    return;
  }

  let rid = idx / SEGMENTS;
  let seg = idx % SEGMENTS;
  let head_in = particles_in[rid * SEGMENTS];
  let phase = head_in.pos.w;
  let width = head_in.vel.w;

  let sigma = p_sigma();
  let rho = p_rho();
  let beta = p_beta();
  let speed = p_speed();
  let dt = clamp(frame.dt, 0.001, 0.04) * speed;

  // Advance the strip head slowly along the true Lorenz ODE
  var head_l = world_to_lorenz(head_in.pos.xyz);
  let h = dt * 0.068;
  for (var sub = 0u; sub < 2u; sub++) {
    let k1 = lorenz_deriv(head_l, sigma, rho, beta);
    let k2 = lorenz_deriv(head_l + k1 * (h * 0.5), sigma, rho, beta);
    head_l += k2 * h;
  }

  if (length(head_l) > 120.0 || any(head_l != head_l)) {
    let fr = f32(rid);
    head_l = vec3f((hash11(fr * 1.3 + frame.time) - 0.5) * 20.0, (hash11(fr * 2.7) - 0.5) * 20.0, 25.0);
  }

  // Reconstruct joint `seg` at fixed arc-length behind `head_l` so strip length NEVER shrinks when slow!
  let joint_l = march_streamline_back(head_l, seg, SEG_ARC_WORLD, sigma, rho, beta);
  let next_p = lorenz_to_world(joint_l);
  let next_tan = lorenz_world_tangent(joint_l, sigma, rho, beta);
  particles_out[idx] = Particle(vec4f(next_p, phase), vec4f(next_tan, width));
}

// ============================================================================
// STAGE 3: 100% Opaque, Seamlessly Stitched, Uniform-Width Rounded Curved Strips
// ============================================================================
struct ParticleVertOut {
  @builtin(position) position: vec4f,
  @location(0) local_x: f32,
  @location(1) strip_u: f32,      // 0.0 at head tip -> 1.0 at tail tip across all 7 segments
  @location(2) color: vec3f,
  @location(3) half_aspect: f32,  // total strip length / full width (for exact circular pill end-caps)
};

@vertex
fn particle_vert(
  @builtin(vertex_index) vid: u32,
  @builtin(instance_index) iid: u32,
) -> ParticleVertOut {
  var out: ParticleVertOut;
  let seg = iid % SEGMENTS;
  if (seg == 0u) {
    out.position = vec4f(2.0, 2.0, 2.0, 1.0);
    out.local_x = 0.0;
    out.strip_u = 0.0;
    out.color = vec3f(0.0);
    out.half_aspect = 1.0;
    return out;
  }

  // Joint j0 is closer to head (seg - 1), joint j1 is closer to tail (seg)
  let j0 = particles_in[iid - 1u];
  let j1 = particles_in[iid];
  let p0 = j0.pos.xyz;
  let p1 = j1.pos.xyz;
  let seg_len = length(p0 - p1);
  let mid_p = (p0 + p1) * 0.5;
  let cam_dist = length(mid_p - frame.camera_position);

  // Clean near-lens cull (instead of alpha fade!) so every visible strip is 100% solid opaque
  if (seg_len < 0.05 || seg_len > 400.0 || cam_dist < 52.0) {
    out.position = vec4f(2.0, 2.0, 2.0, 1.0);
    out.local_x = 0.0;
    out.strip_u = 0.0;
    out.color = vec3f(0.0);
    out.half_aspect = 1.0;
    return out;
  }

  // Shared per-joint analytical tangent & width -> adjacent segments share BIT-IDENTICAL joint vertices!
  let w_base = j0.vel.w * p_ribbon_width();
  let view0 = normalize(p0 - frame.camera_position);
  let view1 = normalize(p1 - frame.camera_position);
  let side0 = normalize(cross(view0, j0.vel.xyz) + frame.rightward * 0.0005);
  let side1 = normalize(cross(view1, j1.vel.xyz) + frame.rightward * 0.0005);

  let corners = array<vec2f, 6>(
    vec2f(-1.0, 0.0), vec2f(1.0, 0.0), vec2f(-1.0, 1.0),
    vec2f(-1.0, 1.0), vec2f(1.0, 0.0), vec2f(1.0, 1.0)
  );
  let c = corners[vid % 6u]; // c.y == 1.0 -> j0 (head-ward joint), c.y == 0.0 -> j1 (tail-ward joint)
  let joint_p = select(p1, p0, c.y > 0.5);
  let joint_side = select(side1, side0, c.y > 0.5);
  let world_p = joint_p + joint_side * (c.x * w_base);

  let proj = project_point(world_p);
  if (!proj.visible) {
    out.position = vec4f(2.0, 2.0, 2.0, 1.0);
    out.local_x = 0.0;
    out.strip_u = 0.0;
    out.color = vec3f(0.0);
    out.half_aspect = 1.0;
    return out;
  }

  let num_segs = f32(SEGMENTS - 1u);
  let u0 = f32(seg - 1u) / num_segs;
  let u1 = f32(seg) / num_segs;

  out.position = vec4f(proj.ndc, 1.0);
  out.local_x = c.x;
  out.strip_u = mix(u1, u0, c.y);

  let base_col = ribbon_signature_color(j0.pos.w);
  // Subtle depth shading (darker in far distance, rich & readable up close, zero translucency!)
  let depth_shade = mix(0.24, 0.86, exp(-cam_dist * 0.00048));
  // Slight subtle gradient along the strip (brighter leading head -> slightly deeper tail)
  let along_shade = mix(1.06, 0.82, out.strip_u);
  out.color = base_col * depth_shade * along_shade;
  out.half_aspect = (num_segs * SEG_ARC_WORLD) / max(2.0 * w_base, 0.5);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let ax = abs(in.local_x);

  // Smooth semicircular pill end-caps at both ends of the uniform-width curved bar (never triangular!)
  let cap_u = 1.0 / max(in.half_aspect, 2.0);
  var edge_limit = 1.0;
  if (in.strip_u < cap_u) {
    let dy = (cap_u - in.strip_u) / cap_u;
    edge_limit = sqrt(max(0.0, 1.0 - dy * dy));
  } else if (in.strip_u > 1.0 - cap_u) {
    let dy = (in.strip_u - (1.0 - cap_u)) / cap_u;
    edge_limit = sqrt(max(0.0, 1.0 - dy * dy));
  }

  if (ax > edge_limit) {
    discard;
  }

  // Solid 100% opaque 3D rounded-bar shading (hue-preserving highlight + crisp dark rim for clear separation)
  let nx = ax / max(edge_limit, 0.001);
  let nz = sqrt(max(0.0, 1.0 - nx * nx));
  let shade = 0.44 + 0.56 * nz;
  let col = in.color * (shade + pow(nz, 5.0) * 0.14);
  return vec4f(col, 1.0);
}

// ============================================================================
// STAGE 4: 100% Opaque Direct Composite Over Deep Space Backdrop
// ============================================================================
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
  let bg = mix(vec3f(0.005, 0.007, 0.014), vec3f(0.010, 0.014, 0.026), up);

  let sample_rgba = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0);
  // 100% solid opaque foreground pixels vs clean cosmic background — zero semi-transparent ghosting!
  let scene_rgb = select(bg, sample_rgba.rgb, sample_rgba.a > 0.5);
  let tm = aces_tonemap(scene_rgb * 0.85);
  return vec4f(tm, 1.0);
}
