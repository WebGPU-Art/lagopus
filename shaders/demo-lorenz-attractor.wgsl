// Demo 9: 3D Lorenz Strange Attractor Ribbons + Volumetric Core Glow (洛伦兹吸引子)
// 2,048 continuous 3D ribbons x 24 segments = 49,152 GPU-simulated Lorenz ODE nodes (RK2 midpoint)
// Tuned for 4K UHD (3840x2160) fine chromatic filament detail, deep rich palette, and slow contemplative motion!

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

  // Seed near both wings and warm-up integrate so every ribbon starts right on the manifold
  let sgn = select(1.0, -1.0, fract(fr * 0.5) < 0.25);
  var l = vec3f(
    sgn * (3.5 + hash11(fr * 0.713) * 15.0),
    sgn * (3.5 + hash11(fr * 1.437) * 15.0),
    10.0 + hash11(fr * 2.191) * 28.0
  );

  let sigma = 10.0;
  let rho = 28.0;
  let beta = 2.6667;
  let warm_dt = 0.007;
  let extra_steps = u32(hash11(fr * 3.71) * 140.0);
  for (var k = 0u; k < 110u + extra_steps; k++) {
    let k1 = lorenz_deriv(l, sigma, rho, beta);
    let k2 = lorenz_deriv(l + k1 * (warm_dt * 0.5), sigma, rho, beta);
    l += k2 * warm_dt;
  }

  // Offset head vs tail segments smoothly along the orbital flow
  let seg_steps = SEGMENTS - 1u - seg;
  let seg_dt = 0.0042;
  for (var s = 0u; s < seg_steps; s++) {
    let k1 = lorenz_deriv(l, sigma, rho, beta);
    let k2 = lorenz_deriv(l + k1 * (seg_dt * 0.5), sigma, rho, beta);
    l += k2 * seg_dt;
  }

  let world_p = lorenz_to_world(l);
  let d = lorenz_deriv(l, sigma, rho, beta);
  let world_v = vec3f(d.x, d.z, d.y) * LORENZ_SCALE;
  // Fine crisp strands for 4K resolution detail
  let width = 0.58 + hash11(fr * 4.13) * 0.78;
  particles_out[idx] = Particle(vec4f(world_p, phase), vec4f(world_v, width));
}

// ============================================================================
// STAGE 1: Slow Contemplative RK2 Lorenz Integration + Silky Ribbon Propagation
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
  let dt = clamp(frame.dt, 0.001, 0.04) * speed;

  if (seg == 0u) {
    let sigma = p_sigma();
    let rho = p_rho();
    let beta = p_beta();
    var l = world_to_lorenz(pt.pos.xyz);

    // Gentle, unhurried RK2 midpoint integration so viewers can trace every chaotic orbit
    let h = dt * 0.135;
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
    let follow = clamp(dt * 15.0, 0.10, 0.68);
    let next_pos = mix(pt.pos.xyz, prev.pos.xyz, follow);
    let seg_vel = (prev.pos.xyz - pt.pos.xyz) / max(dt, 0.004);
    particles_out[idx] = Particle(vec4f(next_pos, phase), vec4f(seg_vel, width));
  }
}

// ============================================================================
// STAGE 3: Fine 4K Chromatic 3D Lorenz Ribbon Filaments (Rich Multi-Hue Detail)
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
  let w = pt.vel.w * p_ribbon_width() * (0.28 + 0.85 * t_head);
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

  // Rich multi-hue manifold coloring:
  // - Left wing: deep cobalt -> electric turquoise -> emerald-jade
  // - Right wing: crimson-coral -> burnished amber -> saffron gold
  // - Saddle bridge (near x=0): luminous amethyst/magenta
  // - Per-ribbon phase & vertical altitude create distinct chromatic layering in 4K!
  let lx = clamp(p0.x / 135.0, -1.0, 1.0);
  let ly = clamp(p0.y / 140.0, -1.0, 1.0) * 0.5 + 0.5;
  let spd = clamp(length(pt.vel.xyz) * 0.0022, 0.0, 1.0);
  let phase_var = sin(pt.pos.w * TAU * 3.0) * 0.055;

  let hue_left = fract(0.62 - 0.14 * ly + 0.05 * t_head + phase_var);      // indigo -> cyan -> emerald
  let hue_right = fract(0.96 + 0.14 * ly + 0.04 * spd + phase_var);        // rose-crimson -> amber -> gold
  let hue_saddle = fract(0.79 + 0.08 * sin(pt.pos.w * TAU + ly * 3.0));    // violet -> magenta

  let col_left = hsl_to_rgb(hue_left, 0.94, 0.44 + 0.12 * t_head);
  let col_right = hsl_to_rgb(hue_right, 0.95, 0.45 + 0.12 * t_head);
  let col_saddle = hsl_to_rgb(hue_saddle, 0.92, 0.48 + 0.10 * t_head);

  let wing_t = smoothstep(-0.42, 0.42, lx);
  var base_col = mix(col_left, col_right, wing_t);
  let saddle_w = exp(-lx * lx * 9.5) * 0.68;
  base_col = mix(base_col, col_saddle, saddle_w);

  // Controlled additive energy so overlapping 2,048 filaments reveal deep color layers instead of white blowout
  out.color = base_col * mix(0.26, 0.84, pow(t_head, 1.5)) * (0.85 + 0.35 * spd);
  out.alpha = (0.014 + 0.056 * pow(t_head, 1.45));
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  // Crisp, fine core profile for 4K filament readability
  let core = exp(-in.local_uv.x * in.local_uv.x * 7.8);
  let a = core * in.alpha;
  return vec4f(in.color * a, a);
}

// ============================================================================
// STAGE 4: Luminance-Preserving Chromatic Tone Mapping + Subtle Volumetric Aura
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
  let bg = mix(vec3f(0.004, 0.006, 0.015), vec3f(0.010, 0.014, 0.030), up);

  // Crisp 4K filaments + restrained mipmap glow so fine strands never wash out
  let sharp = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;
  let bloom = textureSampleLevel(scene_tex, scene_sampler, in.uv, 1.8).rgb * 0.22
    + textureSampleLevel(scene_tex, scene_sampler, in.uv, 3.0).rgb * 0.14;

  // Subtle volumetric aura from 64^3 3D Radiance Volume
  let vol_aura = march_radiance_volume(ray.origin + ray.dir * max(ray.eye_offset * 0.4, 40.0), ray.dir, 520.0) * 0.14;

  let raw = sharp * 0.90 + bloom + vol_aura;
  // Luminance-preserving soft knee: compresses dense overlapping regions without desaturating hues to white!
  let lum = dot(raw, vec3f(0.2126, 0.7152, 0.0722));
  let compressed = raw / (1.0 + lum * 0.78);
  let c_lum = dot(compressed, vec3f(0.2126, 0.7152, 0.0722));
  let vivid = max(vec3f(0.0), mix(vec3f(c_lum), compressed, 1.24));

  let base_tm = aces_tonemap(bg + vivid * 1.08);
  // Preserve incandescent ribbon core energy (> 1.0 HDR) for Stage 5B game-engine bloom halo!
  let hdr_core = max(raw - vec3f(1.15), vec3f(0.0)) * 0.42;
  return vec4f(base_tm + hdr_core, 1.0);
}
