// Demo 9: 3D Lorenz Strange Attractor Ribbons + Volumetric Core Glow (洛伦兹吸引子)
// 2,048 continuous 3D ribbons x 24 segments = 49,152 GPU-simulated Lorenz ODE nodes (RK2 midpoint)
// Designed for multi-angle 3D spline camera fly-through & WebCodecs 60fps offline synthesis!

#import optics::frame
#import optics::params
#import optics::math
#import optics::sdf
#import optics::volume

const SEGMENTS: u32 = 24u;
const LORENZ_SCALE: f32 = 6.8;
const LORENZ_Z_OFFSET: f32 = 25.0;

struct Particle {
  pos: vec4f, // xyz: world pos, w: ribbon phase
  vel: vec4f, // xyz: velocity, w: ribbon width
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
  // Orient the twin butterfly wings upright in XY with depth in Z
  return vec3f(l.x, l.z - LORENZ_Z_OFFSET, l.y) * LORENZ_SCALE;
}

fn world_to_lorenz(w: vec3f) -> vec3f {
  let u = w / LORENZ_SCALE;
  return vec3f(u.x, u.z, u.y + LORENZ_Z_OFFSET);
}

// ============================================================================
// STAGE 0: GPU Initialization — Pre-integrate onto the Lorenz Attractor Manifold!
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

  // Seed near both wings and warm-up integrate 140 steps so every ribbon starts right on the attractor!
  let sgn = select(1.0, -1.0, fract(fr * 0.5) < 0.25);
  var l = vec3f(
    sgn * (4.0 + hash11(fr * 0.713) * 14.0),
    sgn * (4.0 + hash11(fr * 1.437) * 14.0),
    12.0 + hash11(fr * 2.191) * 26.0
  );

  let sigma = 10.0;
  let rho = 28.0;
  let beta = 2.6667;
  let warm_dt = 0.007;
  let extra_steps = u32(hash11(fr * 3.71) * 120.0);
  for (var k = 0u; k < 100u + extra_steps; k++) {
    let k1 = lorenz_deriv(l, sigma, rho, beta);
    let k2 = lorenz_deriv(l + k1 * (warm_dt * 0.5), sigma, rho, beta);
    l += k2 * warm_dt;
  }

  // Offset head vs tail segments slightly backwards along the trajectory
  let seg_steps = SEGMENTS - 1u - seg;
  let seg_dt = 0.0045;
  for (var s = 0u; s < seg_steps; s++) {
    let k1 = lorenz_deriv(l, sigma, rho, beta);
    let k2 = lorenz_deriv(l + k1 * (seg_dt * 0.5), sigma, rho, beta);
    l += k2 * seg_dt;
  }

  let world_p = lorenz_to_world(l);
  let d = lorenz_deriv(l, sigma, rho, beta);
  let world_v = vec3f(d.x, d.z, d.y) * LORENZ_SCALE;
  let width = 1.35 + hash11(fr * 4.13) * 1.45;
  particles_out[idx] = Particle(vec4f(world_p, phase), vec4f(world_v, width));
}

// ============================================================================
// STAGE 1: Compute RK2 Lorenz Integration + 3D Ribbon History Propagation
// ============================================================================
@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  let count = arrayLength(&particles_in);
  if (idx >= count) {
    return;
  }

  let seg = idx % SEGMENTS;
  let pt = particles_in[idx];
  let phase = pt.pos.w;
  let width = pt.vel.w;

  let speed = p_speed();
  let dt = clamp(frame.dt, 0.001, 0.033) * speed;

  if (seg == 0u) {
    let sigma = p_sigma();
    let rho = p_rho();
    let beta = p_beta();
    var l = world_to_lorenz(pt.pos.xyz);

    // 2 substeps of RK2 midpoint integration for crisp Lorenz stability
    let h = dt * 0.36;
    for (var sub = 0u; sub < 2u; sub++) {
      let k1 = lorenz_deriv(l, sigma, rho, beta);
      let k2 = lorenz_deriv(l + k1 * (h * 0.5), sigma, rho, beta);
      l += k2 * h;
    }

    // Safety guard if user pushes extreme slider values
    if (length(l) > 120.0 || any(l != l)) {
      let fr = f32(idx / SEGMENTS);
      l = vec3f((hash11(fr * 1.3 + frame.time) - 0.5) * 20.0, (hash11(fr * 2.7) - 0.5) * 20.0, 25.0);
    }

    let next_p = lorenz_to_world(l);
    let d = lorenz_deriv(l, sigma, rho, beta);
    let next_v = vec3f(d.x, d.z, d.y) * LORENZ_SCALE;
    particles_out[idx] = Particle(vec4f(next_p, phase), vec4f(next_v, width));
  } else {
    let prev = particles_in[idx - 1u];
    let follow = clamp(dt * 34.0, 0.30, 0.94);
    let next_pos = mix(pt.pos.xyz, prev.pos.xyz, follow);
    let seg_vel = (prev.pos.xyz - pt.pos.xyz) / max(dt, 0.004);
    particles_out[idx] = Particle(vec4f(next_pos, phase), vec4f(seg_vel, width));
  }
}

// ============================================================================
// STAGE 3: Continuous 3D Luminous Lorenz Ribbon Quads
// ============================================================================
struct ParticleVertOut {
  @builtin(position) position: vec4f,
  @location(0) local_uv: vec2f,
  @location(1) color: vec3f,
  @location(2) alpha: f32,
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
    out.local_uv = vec2f(0.0);
    out.color = vec3f(0.0);
    out.alpha = 0.0;
    return out;
  }

  let p0 = particles_in[iid - 1u].pos.xyz;
  let pt = particles_in[iid];
  let p1 = pt.pos.xyz;
  let seg_vec = p0 - p1;
  let seg_len = length(seg_vec);
  if (seg_len < 0.01 || seg_len > 120.0) {
    out.position = vec4f(2.0, 2.0, 2.0, 1.0);
    out.local_uv = vec2f(0.0);
    out.color = vec3f(0.0);
    out.alpha = 0.0;
    return out;
  }

  let t_head = 1.0 - f32(seg) / f32(SEGMENTS);
  let w = pt.vel.w * p_ribbon_width() * (0.22 + 0.95 * t_head);
  let dir = seg_vec / seg_len;
  let side = normalize(cross(frame.forward, dir) + frame.rightward * 0.001);

  let corners = array<vec2f, 6>(
    vec2f(-1.0, 0.0), vec2f(1.0, 0.0), vec2f(-1.0, 1.0),
    vec2f(-1.0, 1.0), vec2f(1.0, 0.0), vec2f(1.0, 1.0)
  );
  let c = corners[vid % 6u];
  let world_p = mix(p1, p0, c.y) + side * (c.x * w);

  let proj = project_point(world_p);
  if (!proj.visible) {
    out.position = vec4f(2.0, 2.0, 2.0, 1.0);
    out.local_uv = vec2f(0.0);
    out.color = vec3f(0.0);
    out.alpha = 0.0;
    return out;
  }

  out.position = vec4f(proj.ndc, 1.0);
  out.local_uv = vec2f(c.x, c.y);

  // Dual-wing color harmony: left wing sapphire/cyan, right wing amber/rose, hot velocity core!
  let wing = clamp(p0.x * 0.006, -1.0, 1.0) * 0.5 + 0.5;
  let spd = clamp(length(pt.vel.xyz) * 0.0018, 0.0, 1.0);
  let col_left = hsl_to_rgb(fract(0.54 + 0.10 * t_head), 0.92, 0.58);
  let col_right = hsl_to_rgb(fract(0.05 + 0.10 * t_head + 0.06 * sin(pt.pos.w * TAU)), 0.94, 0.60);
  var base_col = mix(col_left, col_right, smoothstep(0.15, 0.85, wing));
  base_col = mix(base_col, vec3f(1.0, 0.96, 0.88), pow(spd, 2.2) * 0.55);

  out.color = base_col * mix(0.42, 1.38, pow(t_head, 1.8));
  out.alpha = (0.06 + 0.30 * pow(t_head, 1.4));
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let core = exp(-in.local_uv.x * in.local_uv.x * 5.2);
  let a = core * in.alpha;
  return vec4f(in.color * a, a);
}

// ============================================================================
// STAGE 4: Atmospheric Volumetric Lorenz Aura + Mipmap Bloom Composite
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
  let bg = mix(vec3f(0.006, 0.009, 0.022), vec3f(0.016, 0.022, 0.048), up);

  // Sharp 3D ribbons + soft multi-level HDR mipmap bloom
  let sharp = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;
  let bloom = textureSampleLevel(scene_tex, scene_sampler, in.uv, 1.8).rgb * 0.55
    + textureSampleLevel(scene_tex, scene_sampler, in.uv, 3.0).rgb * 0.42;

  // Volumetric aura from 64^3 3D Radiance Volume (gives luminous depth as camera flies through the wings!)
  let vol_aura = march_radiance_volume(ray.origin + ray.dir * max(ray.eye_offset * 0.4, 40.0), ray.dir, 520.0) * 0.45;

  let combined = (sharp + bloom + vol_aura) / (vec3f(1.0) + (sharp + bloom) * 0.44);
  let col = aces_tonemap(bg + combined);
  return vec4f(col, 1.0);
}
