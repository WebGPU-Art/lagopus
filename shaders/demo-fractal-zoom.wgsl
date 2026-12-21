// Demo 10: Infinite-Zoom 3D Optical Fractal Explorer (无限缩放 3D 分形)
// High-clarity sculptural raymarching: sub-pixel cone-tracing epsilon, scale-invariant 3D mean curvature relief,
// true 4-tap geometric AO, 10-step soft key shadows, and camera-relative 3-point studio lighting!

#import optics::frame
#import optics::params
#import optics::math
#import optics::sdf

struct Particle {
  pos: vec4f, // xyz: local cell pos, w: seed
  vel: vec4f, // xyz: drift vel, w: size
};

@group(1) @binding(0) var<storage, read> particles_in: array<Particle>;
@group(1) @binding(1) var<storage, read_write> particles_out: array<Particle>;
@group(2) @binding(0) var scene_sampler: sampler;
@group(2) @binding(1) var scene_tex: texture_2d<f32>;

// ============================================================================
// STAGE 0 & 1: Distant Cosmic Star Spores (strictly masked to empty space!)
// ============================================================================
@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  let count = arrayLength(&particles_out);
  if (idx >= count) { return; }
  let fi = f32(idx);
  let p = vec3f(
    hash11(fi * 0.713) * 2.0 - 1.0,
    hash11(fi * 1.437) * 2.0 - 1.0,
    hash11(fi * 2.191) * 2.0 - 1.0
  ) * 360.0;
  let v = vec3f(
    hash11(fi * 3.11) - 0.5,
    hash11(fi * 4.27) - 0.5,
    hash11(fi * 5.83) - 0.5
  ) * 10.0;
  let sz = 0.55 + hash11(fi * 6.41) * 0.95;
  particles_out[idx] = Particle(vec4f(p, hash11(fi * 7.19)), vec4f(v, sz));
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  let count = arrayLength(&particles_in);
  if (idx >= count) { return; }
  let pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04);
  let dive = p_auto_dive();
  var p = pt.pos.xyz + pt.vel.xyz * dt + frame.forward * (-dive * 48.0 * dt);
  let rel = p - frame.camera_position;
  let wrapped = fract(rel / 720.0 + 0.5) * 720.0 - 360.0;
  p = frame.camera_position + wrapped;
  particles_out[idx] = Particle(vec4f(p, pt.pos.w), pt.vel);
}

// ============================================================================
// STAGE 3: Distant Cosmic Stars Pass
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
  let pt = particles_in[iid];
  let proj = project_point(pt.pos.xyz);
  if (!proj.visible || proj.r < 0.14) {
    out.position = vec4f(2.0, 2.0, 2.0, 1.0);
    out.local_uv = vec2f(0.0);
    out.color = vec3f(0.0);
    out.alpha = 0.0;
    return out;
  }
  let corners = array<vec2f, 6>(
    vec2f(-1.0, -1.0), vec2f(1.0, -1.0), vec2f(-1.0, 1.0),
    vec2f(-1.0, 1.0), vec2f(1.0, -1.0), vec2f(1.0, 1.0)
  );
  let c = corners[vid % 6u];
  let rad = pt.vel.w * (0.0026 / max(0.3, proj.r * 1.5));
  let aspect = frame.screen_wh.y / max(1.0, frame.screen_wh.x);
  out.position = vec4f(proj.ndc.x + c.x * rad * aspect, proj.ndc.y + c.y * rad, proj.ndc.z, 1.0);
  out.local_uv = c;
  let hue = fract(0.56 + pt.pos.w * 0.38 + p_color_shift());
  out.color = hsl_to_rgb(hue, 0.72, 0.72);
  let depth_fade = smoothstep(2.4, 0.45, proj.r) * smoothstep(0.14, 0.38, proj.r);
  out.alpha = 0.14 * depth_fade;
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let g = exp(-r2 * 6.5) * in.alpha;
  return vec4f(in.color * g, g);
}

// ============================================================================
// STAGE 4: High-Clarity Infinite-Zoom 3D Sculptural Fractal Raymarcher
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

struct FractalHit {
  dist: f32,
  trap: vec4f, // x: radial min, y: plane/axis vein trap, z: angular/fold harmonic, w: escape depth
};

fn rot2d(p: vec2f, a: f32) -> vec2f {
  let c = cos(a);
  let s = sin(a);
  return vec2f(c * p.x - s * p.y, s * p.x + c * p.y);
}

// ----------------------------------------------------------------------------
// FRACTAL 0: Menger Crystal Cathedral (Exact 3^n Log-Periodic Infinite Zoom!)
// ----------------------------------------------------------------------------
fn de_menger_infinite(p_in: vec3f, morph: f32) -> FractalHit {
  var p = p_in;
  var d = -1e5;
  var trap = vec4f(1e5, 0.0, 0.0, 1.0);
  var s = 1.0 / 3.0;
  let hole = 0.3333333 + morph * 0.045;
  let twist = morph * 0.18;

  for (var i = 0; i < 10; i++) {
    var q = p * s;
    if (twist > 0.001 && i >= 2) {
      let rxy = rot2d(q.xy, twist * f32(i - 1) * 0.35);
      q = vec3f(rxy.x, rxy.y, q.z);
    }
    let a = abs(fract(q * 0.5 + 0.5) * 2.0 - 1.0);
    let da = max(a.x, a.y);
    let db = max(a.y, a.z);
    let dc = max(a.z, a.x);
    // Positive inside carved cross corridors (free space), negative inside solid Menger bars!
    let c = (hole - min(da, min(db, dc))) / s;
    if (c > d) {
      d = c;
      trap.y = f32(i) / 9.0;
    }
    trap.x = min(trap.x, length(a - vec3f(0.5)));
    trap.z = max(trap.z, abs(da - db));
    trap.w = min(trap.w, min(a.x, min(a.y, a.z)) * 2.2);
    s *= 3.0;
  }
  return FractalHit(d, trap);
}

// ----------------------------------------------------------------------------
// FRACTAL 1: Apollonian Mirror Gasket (Exact 2^n Infinite 3D Sphere Inversion!)
// ----------------------------------------------------------------------------
fn de_apollonian_infinite(p_in: vec3f, morph: f32) -> FractalHit {
  var p = p_in;
  var scale = 1.0;
  var trap = vec4f(1e5, 0.0, 0.0, 1.0);
  let k_base = 1.18 + morph * 0.24;

  for (var i = 0; i < 11; i++) {
    p = -1.0 + 2.0 * fract(0.5 * p + 0.5);
    let r2 = dot(p, p);
    trap.x = min(trap.x, r2);
    trap.y = trap.y + exp(-r2 * 1.8) * 0.18;
    trap.z = max(trap.z, abs(p.x * p.y));
    let k = k_base / max(r2, 0.12);
    p *= k;
    scale *= k;
  }
  let d = (0.24 * abs(p.y) + 0.08 * (length(p) - 0.65)) / scale;
  trap.w = clamp(trap.x * 1.35, 0.0, 1.0);
  return FractalHit(d, trap);
}

// ----------------------------------------------------------------------------
// FRACTAL 2: Mandelbox Recursive Cathedral (BoxFold + SphereFold)
// ----------------------------------------------------------------------------
fn de_mandelbox(p_in: vec3f, morph: f32) -> FractalHit {
  let scale = -2.12 - morph * 0.28;
  let min_r2 = 0.22;
  let fixed_r2 = 1.0;
  var z = vec4f(p_in, 1.0);
  let c = vec4f(p_in, 1.0);
  var trap = vec4f(1e5, 0.0, 0.0, 1.0);

  for (var i = 0; i < 14; i++) {
    let clamped = clamp(z.xyz, vec3f(-1.0), vec3f(1.0)) * 2.0 - z.xyz;
    z = vec4f(clamped, z.w);
    let r2 = dot(z.xyz, z.xyz);
    trap.x = min(trap.x, r2);
    trap.y = trap.y + select(0.0, 0.11, r2 < fixed_r2);
    trap.z = max(trap.z, abs(z.x - z.y) * 0.15);
    if (r2 < min_r2) {
      z *= (fixed_r2 / min_r2);
    } else if (r2 < fixed_r2) {
      z *= (fixed_r2 / r2);
    }
    z = z * scale + c;
    if (dot(z.xyz, z.xyz) > 256.0) { break; }
  }
  let d = (length(z.xyz) - 1.5) / abs(z.w);
  trap.w = clamp(sqrt(trap.x) * 0.85, 0.0, 1.0);
  return FractalHit(d, trap);
}

// ----------------------------------------------------------------------------
// FRACTAL 3: Power-8 3D Mandelbulb (Constant-Iteration Pop-Free 4K60 Sculptural Bulb!)
// ----------------------------------------------------------------------------
const BULB_FIXED_ITERS: i32 = 19;

fn de_mandelbulb(p_in: vec3f, morph: f32) -> FractalHit {
  var z = p_in;
  var dr = 1.0;
  var r = 0.0;
  var trap = vec4f(1e5, 1e5, 0.0, 0.0);
  let power = 8.0 + morph * 2.0;
  var iter_used = 0.0;

  // Constant iteration budget eliminates discrete geometry/normal/color pops during continuous zoom!
  for (var i = 0; i < BULB_FIXED_ITERS; i++) {
    r = length(z);
    if (r > 2.4) { break; }
    iter_used = f32(i + 1);
    let theta = acos(clamp(z.z / max(r, 1e-6), -1.0, 1.0));
    let phi = atan2(z.y, z.x);

    trap.x = min(trap.x, r);
    trap.y = min(trap.y, min(abs(z.x), min(abs(z.y), abs(z.z))) * 1.8);
    trap.z = trap.z + (sin(phi * 2.0 + theta * 2.0) * 0.5 + 0.5) * exp(-f32(i) * 0.32) * 0.34;

    dr = pow(max(r, 1e-6), power - 1.0) * power * dr + 1.0;
    let zr = pow(r, power);
    let nt = theta * power;
    let np = phi * power;
    z = zr * vec3f(sin(nt) * cos(np), sin(np) * sin(nt), cos(nt)) + p_in;
  }
  let d = 0.5 * log(max(r, 1e-6)) * r / max(dr, 1e-6);
  let smooth_it = (iter_used - log2(max(log(max(r, 1.0001)), 1e-4)) / log2(power)) / f32(BULB_FIXED_ITERS);
  trap.w = clamp(smooth_it, 0.0, 1.0);
  return FractalHit(d, trap);
}

fn eval_fractal(p: vec3f, ftype: i32, morph: f32, _zoom_exp: f32) -> FractalHit {
  if (ftype == 0) {
    return de_menger_infinite(p, morph);
  } else if (ftype == 1) {
    return de_apollonian_infinite(p, morph);
  } else if (ftype == 2) {
    return de_mandelbox(p, morph);
  }
  return de_mandelbulb(p, morph);
}

struct NormalCurv {
  n: vec3f,
  curv: f32, // Scale-invariant 3D mean curvature: >0 convex ridge/tip, <0 concave crease
};

fn calc_normal_and_curv(p: vec3f, eps: f32, ftype: i32, morph: f32, zoom_exp: f32) -> NormalCurv {
  let e = vec2f(eps, -eps);
  let d1 = eval_fractal(p + e.xyy, ftype, morph, zoom_exp).dist;
  let d2 = eval_fractal(p + e.yyx, ftype, morph, zoom_exp).dist;
  let d3 = eval_fractal(p + e.yxy, ftype, morph, zoom_exp).dist;
  let d4 = eval_fractal(p + e.xxx, ftype, morph, zoom_exp).dist;
  let d0 = eval_fractal(p, ftype, morph, zoom_exp).dist;
  let n = normalize(e.xyy * d1 + e.yyx * d2 + e.yxy * d3 + e.xxx * d4);
  let curv = clamp(((d1 + d2 + d3 + d4) - 4.0 * d0) / max(eps * 2.0, 1e-7), -1.0, 1.0);
  return NormalCurv(n, curv);
}

// True scale-invariant 4-tap geometric Ambient Occlusion (keeps protruding buds bright & crisp!)
fn calc_ao(p: vec3f, n: vec3f, local_scale: f32, ftype: i32, morph: f32, zoom_exp: f32) -> f32 {
  var occ = 0.0;
  var weight = 1.0;
  for (var i = 1; i <= 4; i++) {
    let h = local_scale * (0.008 * f32(i * i));
    let d = eval_fractal(p + n * h, ftype, morph, zoom_exp).dist;
    occ += clamp((h - d) / max(h, 1e-7), 0.0, 1.0) * weight;
    weight *= 0.60;
  }
  return clamp(1.0 - occ * 0.44, 0.14, 1.0);
}

// Fast 8-step soft directional shadow for sculptural depth separation
fn calc_soft_shadow(ro: vec3f, rd: vec3f, min_t: f32, max_t: f32, ftype: i32, morph: f32, zoom_exp: f32) -> f32 {
  var sh = 1.0;
  var t = min_t;
  for (var i = 0; i < 8; i++) {
    let h = eval_fractal(ro + rd * t, ftype, morph, zoom_exp).dist;
    if (h < min_t * 0.12) { return 0.22; }
    sh = min(sh, 8.0 * h / max(t, 1e-7));
    t += clamp(h, min_t * 0.5, max_t * 0.25);
    if (t > max_t) { break; }
  }
  return clamp(sh, 0.22, 1.0);
}

fn shade_sculptural_fractal(
  n: vec3f,
  curv: f32,
  rd: vec3f,
  cam_right: vec3f,
  cam_up: vec3f,
  trap: vec4f,
  ao: f32,
  shadow: f32,
  color_shift: f32,
) -> vec3f {
  // High-contrast 4-tier mineral/porcelain/jade/gold material palette (strong luminance + hue separation!)
  let deep_groove = hsl_to_rgb(fract(0.64 + color_shift), 0.78, 0.19);                         // Deep lapis indigo
  let mid_jade = hsl_to_rgb(fract(0.50 + trap.y * 0.22 + color_shift), 0.74, 0.46);            // Crisp celadon-turquoise
  let warm_coral = hsl_to_rgb(fract(0.05 + trap.z * 0.10 + color_shift), 0.84, 0.55);          // Terracotta amber-coral
  let ridge_ivory = hsl_to_rgb(fract(0.11 + color_shift * 0.5), 0.62, 0.84);                   // Warm porcelain champagne-gold

  var albedo = mix(deep_groove, mid_jade, smoothstep(0.04, 0.46, trap.y + trap.x * 0.35));
  albedo = mix(albedo, warm_coral, smoothstep(0.28, 0.76, trap.w + trap.z * 0.25) * 0.75);
  // Darken concave creases and brighten convex filigree ridges/tips for razor-sharp 3D relief!
  let crease_darken = smoothstep(0.0, -0.55, curv);
  let ridge_bright = smoothstep(0.04, 0.68, curv);
  albedo = mix(albedo, deep_groove * 0.65, crease_darken * 0.52);
  albedo = mix(albedo, ridge_ivory, ridge_bright * 0.72);

  // Camera-relative 3-point studio lighting rig (always rakes across visible detail at 45-55 deg!)
  let l_key = normalize(-rd * 0.46 + cam_right * 0.68 + cam_up * 0.57);
  let l_fill = normalize(-rd * 0.40 - cam_right * 0.74 - cam_up * 0.38);
  let l_rim = normalize(rd * 0.32 - cam_right * 0.24 + cam_up * 0.91);

  let ndotl_key = max(dot(n, l_key), 0.0);
  let ndotl_fill = max(dot(n, l_fill), 0.0);
  let ndotl_rim = max(dot(n, l_rim), 0.0);

  // Translucent subsurface scatter on thin convex coral petals
  let sss = pow(clamp(dot(rd, l_key) * 0.5 + 0.5, 0.0, 1.0), 2.0) * (0.25 + 0.75 * ridge_bright) * ao;

  // Crisp dual-lobe specular (broad satin sheen + sharp porcelain micro-glint)
  let h_key = normalize(l_key - rd);
  let spec_broad = pow(max(dot(n, h_key), 0.0), 18.0) * 0.28;
  let spec_sharp = pow(max(dot(n, h_key), 0.0), 72.0) * 0.65;
  let fresnel = pow(1.0 - max(dot(n, -rd), 0.0), 3.4);

  let key_col = vec3f(1.04, 0.96, 0.86);
  let fill_col = vec3f(0.42, 0.70, 1.00);
  let rim_col = vec3f(0.95, 0.78, 0.58);

  var col = albedo * (
    vec3f(0.15, 0.17, 0.22) * ao +
    key_col * (ndotl_key * shadow * 1.18) +
    fill_col * (ndotl_fill * ao * 0.44) +
    rim_col * (ndotl_rim * ao * 0.32)
  );
  col += warm_coral * (sss * 0.26);
  col += key_col * ((spec_broad + spec_sharp) * shadow * (0.45 + 0.55 * ao));
  col += mix(fill_col, ridge_ivory, 0.6) * (fresnel * ao * 0.34);
  // True HDR specular glint headroom (> 1.0) so game-engine bloom ignites strictly on razor-sharp bright tips!
  let glint = pow(max(dot(n, h_key), 0.0), 110.0) * shadow * (0.35 + 0.65 * ridge_bright);
  col += vec3f(1.35, 1.18, 0.92) * (glint * 2.4);
  return col;
}

@fragment
fn optics_frag(in: FullscreenOut) -> @location(0) vec4f {
  let ray = compute_camera_ray(in.ndc);
  let ftype = clamp(i32(round(p_fractal_type())), 0, 3);
  let morph = p_fold_morph();
  let refl_str = p_reflectivity();
  let color_shift = p_color_shift();

  let viewer_zoom = log2(max(frame.scale, 0.05)) * 1.4;
  let total_zoom = p_zoom_depth() + p_auto_dive() * frame.time + viewer_zoom;

  var ro = vec3f(0.0);
  var rd = normalize(ray.dir);
  var cam_right = frame.rightward;
  var cam_up = frame.upward;
  var scale_unit = 1.0;
  var max_dist = 8.0;
  var base_eps = 0.00035;

  let user_pan = (frame.camera_position - vec3f(0.0, 0.0, 600.0)) * 0.0012;

  if (ftype == 0) {
    let period = log2(3.0);
    let u = fract(total_zoom / period);
    scale_unit = pow(3.0, -u);
    ro = (vec3f(0.0, 0.0, 1.25) + user_pan * 0.6) * scale_unit;
    max_dist = 7.5 * scale_unit;
    base_eps = 0.00032 * scale_unit;
  } else if (ftype == 1) {
    let u = fract(total_zoom);
    scale_unit = pow(2.0, -u);
    ro = (vec3f(0.18, 0.14, 1.35) + user_pan * 0.55) * scale_unit;
    max_dist = 6.5 * scale_unit;
    base_eps = 0.00036 * scale_unit;
  } else if (ftype == 2) {
    let u = fract(total_zoom * 0.14) * 5.2;
    scale_unit = pow(2.0, -u);
    let anchor = vec3f(0.0, 0.0, -1.62);
    ro = anchor + (vec3f(0.18, 0.12, 3.2) + user_pan * 0.9) * scale_unit;
    max_dist = 10.0 * scale_unit;
    base_eps = 0.00038 * scale_unit;
  } else {
    // Mandelbulb: verified #1 multi-scale 3D bud-crown peak (score 12.28, r=1.057)
    let cycle_span = 8.4;
    let z_pos = max(total_zoom, 0.0);
    let z_local = select(total_zoom, z_pos - floor(z_pos / cycle_span) * cycle_span, total_zoom > 0.0);
    scale_unit = pow(2.0, -z_local);

    let crown_anchor = vec3f(0.5409547, -0.6777700, -0.6050744);
    let approach = normalize(vec3f(0.51158, -0.64097, -0.57222));
    let up_ref = vec3f(0.0, 1.0, 0.0);
    let side_a = normalize(cross(up_ref, approach));
    let side_b = cross(approach, side_a);

    let swirl = z_local * 0.40;
    let sway_mag = 0.085 * smoothstep(0.0, 1.8, z_local) * smoothstep(8.4, 6.8, z_local);
    let cam_offset = (approach * 2.12 + (side_a * cos(swirl) + side_b * sin(swirl)) * sway_mag + user_pan * 0.85) * scale_unit;
    ro = crown_anchor + cam_offset;

    let look_fwd = normalize(crown_anchor - ro);
    let roll_a = swirl * 0.34;
    let base_right = normalize(cross(look_fwd, up_ref));
    let base_up = cross(base_right, look_fwd);
    cam_right = base_right * cos(roll_a) + base_up * sin(roll_a);
    cam_up = -base_right * sin(roll_a) + base_up * cos(roll_a);

    let local_rx = dot(ray.dir, frame.rightward);
    let local_ry = dot(ray.dir, frame.upward);
    let local_rz = dot(ray.dir, frame.forward);
    rd = normalize(cam_right * local_rx + cam_up * local_ry + look_fwd * local_rz);

    max_dist = 7.0 * scale_unit;
    base_eps = max(6.0e-7, 0.00022 * scale_unit);
  }

  // Sub-pixel 4K Cone-Tracing Raymarch (tuned for smooth 60fps pacing)
  let pixel_rad = 1.0 / max(frame.screen_wh.y, 800.0);
  var t = 0.0;
  var hit = false;
  var res = FractalHit(0.0, vec4f(0.0));
  var steps = 0;
  let max_steps = 148;
  let step_mult = select(0.86, 0.64, ftype == 3);
  let z_eval = max(total_zoom, 0.0);

  for (var i = 0; i < max_steps; i++) {
    steps = i;
    let p = ro + rd * t;
    res = eval_fractal(p, ftype, morph, z_eval);
    let eps = max(5.0e-7, max(base_eps * 0.4, t * pixel_rad * 0.50));
    if (res.dist < eps) {
      // Refine hit surface position for staircase-free normals
      t = max(0.0, t + res.dist - eps * 0.35);
      hit = true;
      break;
    }
    t += res.dist * step_mult;
    if (t > max_dist) { break; }
  }

  let up = clamp(dot(rd, cam_up) * 0.5 + 0.5, 0.0, 1.0);
  let bg = mix(vec3f(0.005, 0.008, 0.020), vec3f(0.014, 0.024, 0.052), up);
  var col = bg;

  if (hit) {
    let hp = ro + rd * t;
    let n_eps = max(6.0e-7, max(base_eps * 0.55, t * pixel_rad * 0.62));
    let nc = calc_normal_and_curv(hp, n_eps, ftype, morph, z_eval);
    let local_scale = max(t * 0.38, scale_unit * 0.25);
    let ao = calc_ao(hp, nc.n, local_scale, ftype, morph, z_eval);

    let l_key = normalize(-rd * 0.46 + cam_right * 0.68 + cam_up * 0.57);
    var shadow = 1.0;
    if (dot(nc.n, l_key) > 0.02) {
      shadow = calc_soft_shadow(hp + nc.n * (n_eps * 2.5), l_key, n_eps * 3.0, local_scale * 0.65, ftype, morph, z_eval);
    }

    col = shade_sculptural_fractal(nc.n, nc.curv, rd, cam_right, cam_up, res.trap, ao, shadow, color_shift);

    // Glossy optical clearcoat reflection (preserves crisp underlying curvature relief!)
    if (refl_str > 0.02) {
      let refl_dir = reflect(rd, nc.n);
      var rt = n_eps * 4.0;
      var rhit = false;
      var rres = FractalHit(0.0, vec4f(0.0));
      for (var j = 0; j < 26; j++) {
        let rp = hp + refl_dir * rt;
        rres = eval_fractal(rp, ftype, morph, z_eval);
        if (rres.dist < n_eps * 1.8) {
          rhit = true;
          break;
        }
        rt += rres.dist * 0.92;
        if (rt > local_scale * 1.8) { break; }
      }
      var refl_col = mix(vec3f(0.08, 0.16, 0.32), vec3f(0.45, 0.68, 0.95), clamp(dot(refl_dir, cam_up) * 0.5 + 0.5, 0.0, 1.0));
      if (rhit) {
        let rhp = hp + refl_dir * rt;
        let rnc = calc_normal_and_curv(rhp, n_eps * 1.8, ftype, morph, z_eval);
        refl_col = shade_sculptural_fractal(rnc.n, rnc.curv, refl_dir, cam_right, cam_up, rres.trap, 0.85, 0.9, color_shift);
      }
      let fresnel = 0.06 + 0.94 * pow(1.0 - max(dot(nc.n, -rd), 0.0), 3.6);
      // Clearcoat specular blend capped so diffuse & curvature micro-detail always remain razor-sharp!
      col = mix(col, col * 0.45 + refl_col * 0.85, clamp(refl_str * fresnel * ao, 0.0, 0.42));
    }

    // Distance haze ONLY behind the focal subject plane (zero fog washout on foreground & focal buds!)
    let dist_past_focus = max(0.0, t - scale_unit * 2.15);
    let fog = exp(-dist_past_focus / max(scale_unit * 3.4, 1e-5));
    let fog_col = mix(bg, vec3f(0.04, 0.08, 0.18), 0.5);
    col = mix(fog_col, col, fog);
  } else {
    // Crisp cosmic background: subtle silhouette rim + background stars (zero dust clutter on the fractal itself!)
    let rim_glow = pow(f32(steps) / f32(max_steps), 2.8) * 0.42;
    let stars = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb * 0.85
      + textureSampleLevel(scene_tex, scene_sampler, in.uv, 1.5).rgb * 0.25;
    col += hsl_to_rgb(fract(0.56 + color_shift), 0.78, 0.52) * rim_glow + stars;
  }

  // Preserve > 1.0 HDR specular/emissive hotspots for Stage 5B game-engine bloom pyramid!
  let base_tm = aces_tonemap(col * 1.16);
  let hdr_excess = max(col - vec3f(1.35), vec3f(0.0)) * 0.65;
  return vec4f(base_tm + hdr_excess, 1.0);
}
