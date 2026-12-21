// Demo 9: Colossal 3D Lorenz Strange Attractor — 4x MSAA Razor-Crisp 24-Joint Strips with Spatial & Per-Strip Chiaroscuro
// 12,288 ultra-smooth curved strips x 24 joints (23 fine 6.0-unit segments) = 294,912 GPU-evaluated nodes.
// Fine 6.0-unit arc steps + 4x MSAA eliminate all polygonal kinks and pixel aliasing;
// OKLCH color calibration + wide per-strip random lightness + 3D spatial light/shadow pockets create rich tonal hierarchy.

#import optics::frame
#import optics::params
#import optics::math
#import optics::sdf
#import optics::volume

const SEGMENTS: u32 = 24u;        // 24 joints = 23 ultra-fine sub-segments per strip (silky curves even in tight inner rings!)
const SEG_ARC_WORLD: f32 = 6.0;   // fine 6.0-unit chord (~138-unit total strip length, zero polygonal kinks)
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

// Perceptually calibrated OKLCH -> sRGB conversion:
// Hue-unbiased perceptual lightness `L` so intentional random dark/mid/bright tiers work cleanly across all hues.
fn oklch_to_srgb(L: f32, C: f32, h_deg: f32) -> vec3f {
  let h = h_deg * (PI / 180.0);
  let a = C * cos(h);
  let b = C * sin(h);

  let l_ = L + 0.3963377774 * a + 0.2158037573 * b;
  let m_ = L - 0.1055613458 * a - 0.0638541728 * b;
  let s_ = L - 0.0894841775 * a - 1.2914855480 * b;

  let l = l_ * l_ * l_;
  let m = m_ * m_ * m_;
  let s = s_ * s_ * s_;

  let lin = vec3f(
     4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
  );
  let target_y = pow(clamp(L, 0.04, 0.92), 2.35) * 0.95;
  let raw_pos = max(lin, vec3f(0.0));
  let curr_y = max(dot(raw_pos, vec3f(0.2126, 0.7152, 0.0722)), 0.005);
  var scaled = raw_pos * (target_y / curr_y);
  let peak = max(scaled.r, max(scaled.g, scaled.b));
  if (peak > 1.0) {
    scaled /= peak;
  }
  return pow(clamp(scaled, vec3f(0.0), vec3f(1.0)), vec3f(1.0 / 2.2));
}

// Per-strip OKLCH color with curated Cobalt / Glacier-Cyan / Indigo + Champagne-Gold / Copper-Rose harmony:
// Cohesive cool analogous core (~78%) + refined warm metallic accents (~22%) with wide per-strip & spatial chiaroscuro.
fn ribbon_oklch_color(phase: f32, spatial_scale: f32, depth_scale: f32, along_scale: f32) -> vec3f {
  let h0 = hash11(phase * 193.713 + 0.17);
  let h1 = hash11(phase * 419.231 + 1.31);
  let h_tier = hash11(phase * 857.391 + 3.19);
  let h_jit = hash11(phase * 1291.73 + 5.41);

  var hue_deg: f32 = 248.0;
  var base_chroma: f32 = 0.128;
  if (h0 < 0.28) {
    hue_deg = 248.0 + (h1 - 0.5) * 18.0; // deep sapphire-cobalt blue
    base_chroma = 0.135;
  } else if (h0 < 0.56) {
    hue_deg = 212.0 + (h1 - 0.5) * 20.0; // glacier cyan-cerulean
    base_chroma = 0.122;
  } else if (h0 < 0.78) {
    hue_deg = 274.0 + (h1 - 0.5) * 18.0; // twilight indigo-periwinkle
    base_chroma = 0.120;
  } else if (h0 < 0.92) {
    hue_deg = 66.0 + (h1 - 0.5) * 16.0;  // warm champagne-amber gold accent
    base_chroma = 0.118;
  } else {
    hue_deg = 32.0 + (h1 - 0.5) * 16.0;  // soft warm copper-rose accent
    base_chroma = 0.126;
  }

  // Wide, non-clustered per-strip lightness spread so dark and bright strands strongly differentiate
  var base_L: f32 = 0.58;
  if (h_tier < 0.32) {
    base_L = 0.28 + h_jit * 0.16; // deep shadowed threads (0.28 .. 0.44)
  } else if (h_tier < 0.72) {
    base_L = 0.50 + h_jit * 0.20; // rich mid-tone threads (0.50 .. 0.70)
  } else {
    base_L = 0.76 + h_jit * 0.14; // luminous bright hero accent threads (0.76 .. 0.90)
  }

  let final_L = clamp(base_L * spatial_scale * depth_scale * along_scale * p_brightness(), 0.18, 0.91);
  // Keep chroma proportional in dark shadows & gently tapered near high L to stay refined and in-gamut
  let gamut_env = clamp(min(final_L / 0.50, (1.04 - final_L) / 0.34), 0.28, 1.08);
  return oklch_to_srgb(final_L, base_chroma * gamut_env, hue_deg);
}

// ============================================================================
// STAGE 0: GPU Initialization — 16,384 Finely Subdivided 16-Joint Curved Strips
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

  let joint_l = march_streamline_back(head_l, seg, SEG_ARC_WORLD, sigma, rho, beta);
  let world_p = lorenz_to_world(joint_l);
  let world_tan = lorenz_world_tangent(joint_l, sigma, rho, beta);
  // Clear, well-proportioned strip widths so 4x-MSAA ribbons read with crisp color body and clean separation
  let h_w = hash11(fr * 4.13);
  let width = mix(1.90, 3.45, h_w * h_w);
  particles_out[idx] = Particle(vec4f(world_p, phase), vec4f(world_tan, width));
}

// ============================================================================
// STAGE 1: Slow RK2 Head Advection + 15-Segment Constant-Arc-Length Curve Reconstruction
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

  let joint_l = march_streamline_back(head_l, seg, SEG_ARC_WORLD, sigma, rho, beta);
  let next_p = lorenz_to_world(joint_l);
  let next_tan = lorenz_world_tangent(joint_l, sigma, rho, beta);
  particles_out[idx] = Particle(vec4f(next_p, phase), vec4f(next_tan, width));
}

// ============================================================================
// STAGE 3: Razor-Crisp 15-Segment Curved Strips with Chiaroscuro Lightness Depth
// ============================================================================
struct ParticleVertOut {
  @builtin(position) position: vec4f,
  @location(0) local_x: f32,
  @location(1) strip_u: f32,
  @location(2) color: vec3f,
  @location(3) half_aspect: f32,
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

  let j0 = particles_in[iid - 1u];
  let j1 = particles_in[iid];
  let p0 = j0.pos.xyz;
  let p1 = j1.pos.xyz;
  let seg_len = length(p0 - p1);
  let mid_p = (p0 + p1) * 0.5;
  // True perspective eye origin is behind frame.camera_position by cone_back_scale * look_distance!
  // Measuring distance from eye_pos (instead of frame.camera_position) eliminates the mid-viewport disappearing ring.
  let eye_pos = frame.camera_position - frame.cone_back_scale * frame.look_distance * frame.forward;
  let eye_dist = length(mid_p - eye_pos);

  let proj0 = project_point(p0);
  let proj1 = project_point(p1);
  if (seg_len < 0.02 || seg_len > 220.0 || eye_dist < 28.0 || !proj0.visible || !proj1.visible) {
    out.position = vec4f(2.0, 2.0, 2.0, 1.0);
    out.local_x = 0.0;
    out.strip_u = 0.0;
    out.color = vec3f(0.0);
    out.half_aspect = 1.0;
    return out;
  }

  // Smoothly cap near-eye strip width so close strands remain graceful and never bloat into giant slabs
  let max_near_w = max(eye_dist * 0.011, 0.45);
  let w_base = min(j0.vel.w * p_ribbon_width(), max_near_w);
  let view0 = normalize(p0 - eye_pos);
  let view1 = normalize(p1 - eye_pos);
  let side0 = normalize(cross(view0, j0.vel.xyz) + frame.rightward * 0.0005);
  let side1 = normalize(cross(view1, j1.vel.xyz) + frame.rightward * 0.0005);

  let corners = array<vec2f, 6>(
    vec2f(-1.0, 0.0), vec2f(1.0, 0.0), vec2f(-1.0, 1.0),
    vec2f(-1.0, 1.0), vec2f(1.0, 0.0), vec2f(1.0, 1.0)
  );
  let c = corners[vid % 6u];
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

  // 3D spatial light/dark pocket modulation so regions across the attractor wings naturally vary between bright arcs and shadowy folds
  let sp = joint_p * 0.0024;
  let wave1 = sin(sp.x * 1.7 + sp.y * 1.3 - sp.z * 1.1);
  let wave2 = cos(sp.z * 2.3 - sp.x * 1.5 + sp.y * 1.9);
  let wave3 = sin((sp.x + sp.z) * 3.1 + sp.y * 2.4);
  let pocket = clamp(0.5 + 0.25 * wave1 + 0.19 * wave2 + 0.12 * wave3, 0.0, 1.0);
  let spatial_scale = mix(0.64, 1.22, smoothstep(0.10, 0.90, pocket));

  // Spatial depth cue measured from true eye_pos (near strips brighter, distant background layers softly deeper)
  let depth_scale = mix(0.64, 1.06, exp(-eye_dist * 0.00038));
  let along_scale = mix(1.06, 0.84, out.strip_u);
  out.color = ribbon_oklch_color(j0.pos.w, spatial_scale, depth_scale, along_scale);
  out.half_aspect = (num_segs * SEG_ARC_WORLD) / max(2.0 * w_base, 0.5);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let ax = abs(in.local_x);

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

  // Clean luminous silk cross-section: gentle 3D cylindrical modeling with NO dark/black edge border
  let nx = ax / max(edge_limit, 0.001);
  let nz = sqrt(max(0.0, 1.0 - nx * nx));
  let shade = mix(0.86, 1.08, nz);
  return vec4f(in.color * shade, 1.0);
}

// ============================================================================
// STAGE 4: Pixel-Exact Texel Load Composite (Zero Bilinear Resampling Softness!)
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
  let bg = mix(vec3f(0.008, 0.010, 0.018), vec3f(0.014, 0.018, 0.030), up);

  // Exact integer pixel fetch + premultiplied 4x-MSAA coverage blend over background (razor-sharp anti-aliased edges!)
  let dims = vec2i(textureDimensions(scene_tex, 0));
  let px = clamp(vec2i(in.position.xy), vec2i(0), max(dims - vec2i(1), vec2i(0)));
  let sample_rgba = textureLoad(scene_tex, px, 0);
  let cov = clamp(sample_rgba.a, 0.0, 1.0);
  let scene_rgb = bg * (1.0 - cov) + sample_rgba.rgb;
  return vec4f(scene_rgb, 1.0);
}
