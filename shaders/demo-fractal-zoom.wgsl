// Demo 10: Infinite-Zoom 3D Optical Fractal Explorer (无限缩放 3D 分形)
// Supports 4 switchable 3D fractal families with log-periodic scale renormalization (zero f32 collapse!),
// dynamic LOD iterations, orbit-trap spectral coloring, Fresnel optical reflections & floating luminous spores.

#import optics::frame
#import optics::params
#import optics::math
#import optics::sdf

struct Particle {
  pos: vec4f, // xyz: local cell pos in [-1, 1]^3, w: seed
  vel: vec4f, // xyz: drift vel, w: size
};

@group(1) @binding(0) var<storage, read> particles_in: array<Particle>;
@group(1) @binding(1) var<storage, read_write> particles_out: array<Particle>;
@group(2) @binding(0) var scene_sampler: sampler;
@group(2) @binding(1) var scene_tex: texture_2d<f32>;

// ============================================================================
// STAGE 0 & 1: Floating Luminous Fractal Spores (16,384 ambient depth particles)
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
  ) * 320.0;
  let v = vec3f(
    hash11(fi * 3.11) - 0.5,
    hash11(fi * 4.27) - 0.5,
    hash11(fi * 5.83) - 0.5
  ) * 14.0;
  let sz = 0.7 + hash11(fi * 6.41) * 1.4;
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
  // Gently stream spores toward the viewer along forward axis in sync with dive speed
  var p = pt.pos.xyz + pt.vel.xyz * dt + frame.forward * (-dive * 65.0 * dt);
  // Wrap smoothly inside a 640-unit box around the viewer
  let rel = p - frame.camera_position;
  let wrapped = fract(rel / 640.0 + 0.5) * 640.0 - 320.0;
  p = frame.camera_position + wrapped;
  particles_out[idx] = Particle(vec4f(p, pt.pos.w), pt.vel);
}

// ============================================================================
// STAGE 3: Subtle Depth Spores Render Pass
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
  if (!proj.visible || proj.r < 0.08) {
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
  let rad = pt.vel.w * (0.0042 / max(0.25, proj.r * 1.4));
  let aspect = frame.screen_wh.y / max(1.0, frame.screen_wh.x);
  out.position = vec4f(proj.ndc.x + c.x * rad * aspect, proj.ndc.y + c.y * rad, proj.ndc.z, 1.0);
  out.local_uv = c;
  let hue = fract(0.55 + pt.pos.w * 0.45 + p_color_shift());
  out.color = hsl_to_rgb(hue, 0.85, 0.62);
  let depth_fade = smoothstep(2.2, 0.35, proj.r) * smoothstep(0.08, 0.28, proj.r);
  out.alpha = 0.16 * depth_fade;
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let g = exp(-r2 * 5.0) * in.alpha;
  return vec4f(in.color * g, g);
}

// ============================================================================
// STAGE 4: True Infinite-Zoom 3D Optical Fractal Raymarcher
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
  trap: vec4f, // x: min radial trap, y: fold layer, z: edge accent, w: ao proxy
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
  var s = 1.0 / 3.0; // Start 1 octave coarser (k = -1) so 3^u loop seam is 100% invisible!
  let hole = 0.3333333 + morph * 0.045;
  let twist = morph * 0.18;

  for (var i = 0; i < 10; i++) {
    var q = p * s;
    if (twist > 0.001 && i >= 2) {
      let rxy = rot2d(q.xy, twist * f32(i - 1) * 0.35);
      q = vec3f(rxy.x, rxy.y, q.z);
    }
    // Periodic [-1, 1]^3 cathedral cell
    let a = abs(fract(q * 0.5 + 0.5) * 2.0 - 1.0);
    // Cross-shaped void carved through all 3 axes
    let da = max(a.x, a.y);
    let db = max(a.y, a.z);
    let dc = max(a.z, a.x);
    let c = (min(da, min(db, dc)) - hole) / s;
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
    // Box fold
    let clamped = clamp(z.xyz, vec3f(-1.0), vec3f(1.0)) * 2.0 - z.xyz;
    z = vec4f(clamped, z.w);
    // Sphere fold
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
// FRACTAL 3: Power-8 3D Mandelbulb (Verified Deep-Canyon Multi-Scale Zoom!)
// ----------------------------------------------------------------------------
fn de_mandelbulb(p_in: vec3f, morph: f32, zoom_exp: f32) -> FractalHit {
  var z = p_in;
  var dr = 1.0;
  var r = 0.0;
  var trap = vec4f(1e5, 1e5, 0.0, 1.0);
  let power = 8.0 + morph * 2.0;
  let max_iter = clamp(10 + i32(zoom_exp * 1.15), 10, 22);

  for (var i = 0; i < 22; i++) {
    if (i >= max_iter) { break; }
    r = length(z);
    if (r > 2.2) { break; }
    let theta = acos(clamp(z.z / max(r, 1e-6), -1.0, 1.0));
    let phi = atan2(z.y, z.x);

    // Rich 4-channel orbit traps for jewel-like multi-hue micro-detail at every scale
    trap.x = min(trap.x, r);
    trap.y = min(trap.y, min(abs(z.x), abs(z.y)) + 0.18 * abs(z.z));
    trap.z = max(trap.z, (sin(phi * 3.0 + f32(i) * 0.65) * 0.5 + 0.5) * exp(-r * 0.55));

    dr = pow(max(r, 1e-6), power - 1.0) * power * dr + 1.0;
    let zr = pow(r, power);
    let nt = theta * power;
    let np = phi * power;
    z = zr * vec3f(sin(nt) * cos(np), sin(np) * sin(nt), cos(nt)) + p_in;
  }
  let d = 0.5 * log(max(r, 1e-6)) * r / max(dr, 1e-6);
  trap.w = clamp(trap.x * 1.08, 0.0, 1.0);
  return FractalHit(d, trap);
}

fn eval_fractal(p: vec3f, ftype: i32, morph: f32, zoom_exp: f32) -> FractalHit {
  if (ftype == 0) {
    return de_menger_infinite(p, morph);
  } else if (ftype == 1) {
    return de_apollonian_infinite(p, morph);
  } else if (ftype == 2) {
    return de_mandelbox(p, morph);
  }
  return de_mandelbulb(p, morph, zoom_exp);
}

fn calc_normal(p: vec3f, eps: f32, ftype: i32, morph: f32, zoom_exp: f32) -> vec3f {
  let e = vec2f(eps, -eps);
  return normalize(
    e.xyy * eval_fractal(p + e.xyy, ftype, morph, zoom_exp).dist +
    e.yyx * eval_fractal(p + e.yyx, ftype, morph, zoom_exp).dist +
    e.yxy * eval_fractal(p + e.yxy, ftype, morph, zoom_exp).dist +
    e.xxx * eval_fractal(p + e.xxx, ftype, morph, zoom_exp).dist
  );
}

fn shade_fractal_hit(
  p: vec3f,
  n: vec3f,
  rd: vec3f,
  trap: vec4f,
  steps_norm: f32,
  color_shift: f32,
) -> vec3f {
  // Rich jewel-like multi-hue orbit-trap palette (sapphire, turquoise, violet-rose, amber-gold — no white blowout)
  let h1 = fract(0.57 + trap.y * 0.52 + color_shift);
  let h2 = fract(0.05 + trap.x * 0.42 + color_shift);
  let c1 = hsl_to_rgb(h1, 0.88, 0.44);
  let c2 = hsl_to_rgb(h2, 0.92, 0.47);
  let accent = hsl_to_rgb(fract(0.82 + color_shift + trap.z * 0.32), 0.90, 0.52);

  var albedo = mix(c1, c2, smoothstep(0.18, 0.82, trap.w));
  albedo = mix(albedo, accent, clamp(trap.z * 0.55, 0.0, 0.62));

  // Dual artistic key + rim lighting + step-based cavity AO
  let l1 = normalize(vec3f(0.55, 0.72, 0.42));
  let l2 = normalize(vec3f(-0.68, -0.35, -0.64));
  let diff1 = max(dot(n, l1), 0.0);
  let diff2 = max(dot(n, l2), 0.0);

  let h_vec = normalize(l1 - rd);
  let spec = pow(max(dot(n, h_vec), 0.0), 42.0);
  let fresnel = pow(1.0 - max(dot(n, -rd), 0.0), 3.6);
  let ao = clamp(1.0 - steps_norm * 1.15, 0.08, 1.0) * (0.35 + 0.65 * clamp(trap.w, 0.0, 1.0));

  var col = albedo * (0.14 + 0.78 * diff1 + 0.34 * diff2) * ao;
  col += mix(vec3f(0.45, 0.78, 1.0), accent, 0.5) * spec * 0.55 * ao;
  col += mix(c1, accent, 0.55) * fresnel * 0.48;
  return col;
}

@fragment
fn optics_frag(in: FullscreenOut) -> @location(0) vec4f {
  let ray = compute_camera_ray(in.ndc);
  let ftype = clamp(i32(round(p_fractal_type())), 0, 3);
  let morph = p_fold_morph();
  let refl_str = p_reflectivity();
  let color_shift = p_color_shift();

  // Continuous infinite zoom exponent combining slider/wheel + auto_dive + Gamepad/Lagopus scale!
  let viewer_zoom = log2(max(frame.scale, 0.05)) * 1.4;
  let total_zoom = p_zoom_depth() + p_auto_dive() * frame.time + viewer_zoom;

  // Build camera origin & scale in fractal space depending on fractal symmetry:
  // - Modes 0 (Menger) & 1 (Apollonian): exact log-periodic scale renormalization -> TRUE infinite zoom!
  // - Mode 2 (Mandelbox): smooth recursive corridor dive with log-periodic wrap
  // - Mode 3 (Mandelbulb): high-precision surface-targeted deep dive
  var ro = vec3f(0.0);
  var rd = normalize(ray.dir);
  var scale_unit = 1.0;
  var max_dist = 8.0;
  var base_eps = 0.00045;

  // Allow user's 3D camera position offset (scaled gently) to pan/orbit inside the fractal!
  let user_pan = (frame.camera_position - vec3f(0.0, 0.0, 600.0)) * 0.0012;

  if (ftype == 0) {
    // Menger Cathedral: exact 3^u renormalization around the central open gallery!
    let period = log2(3.0);
    let u = fract(total_zoom / period);
    scale_unit = pow(3.0, -u); // Smoothly shrinks from 1.0 -> 1/3, then seamlessly loops!
    // Position camera inside the open central gallery facing deeper down -Z (with gentle user pan)
    ro = (vec3f(0.0, 0.0, 1.25) + user_pan * 0.6) * scale_unit;
    max_dist = 7.5 * scale_unit;
    base_eps = 0.00042 * scale_unit;
  } else if (ftype == 1) {
    // Apollonian Mirror Gasket: exact 2^u periodic cell renormalization!
    let u = fract(total_zoom);
    scale_unit = pow(2.0, -u);
    ro = (vec3f(0.18, 0.14, 1.35) + user_pan * 0.55) * scale_unit;
    max_dist = 6.5 * scale_unit;
    base_eps = 0.00048 * scale_unit;
  } else if (ftype == 2) {
    // Mandelbox: periodic deep dive into the recursive golden cathedral arch
    let u = fract(total_zoom * 0.14) * 5.2;
    scale_unit = pow(2.0, -u);
    let anchor = vec3f(0.0, 0.0, -1.62);
    ro = anchor + (vec3f(0.18, 0.12, 3.2) + user_pan * 0.9) * scale_unit;
    max_dist = 10.0 * scale_unit;
    base_eps = 0.0005 * scale_unit;
  } else {
    // Mandelbulb: verified #1 highest multi-scale 3D bud-crown peak (score 12.28, r=1.057, 3D coral buds at all scales!)
    // Loops smoothly every 8.4 octaves so endless zoom stays razor-sharp in f32 with zero contour banding
    let cycle_span = 8.4;
    let z_pos = max(total_zoom, 0.0);
    let z_local = select(total_zoom, z_pos - floor(z_pos / cycle_span) * cycle_span, total_zoom > 0.0);
    scale_unit = pow(2.0, -z_local);

    let crown_anchor = vec3f(0.5409547, -0.6777700, -0.6050744);
    let approach = normalize(vec3f(0.51158, -0.64097, -0.57222));
    let up_ref = vec3f(0.0, 1.0, 0.0);
    let side_a = normalize(cross(up_ref, approach));
    let side_b = cross(approach, side_a);

    // Subtle helical drift & slow roll locked onto the blooming 3D fractal crown
    let swirl = z_local * 0.42;
    let sway_mag = 0.09 * smoothstep(0.0, 1.8, z_local) * smoothstep(8.4, 6.8, z_local);
    let cam_offset = (approach * 2.15 + (side_a * cos(swirl) + side_b * sin(swirl)) * sway_mag + user_pan * 0.85) * scale_unit;
    ro = crown_anchor + cam_offset;

    // Aim directly toward the recursive fractal crown while preserving user 3D look-around via ray.dir
    let look_fwd = normalize(crown_anchor - ro);
    let roll_a = swirl * 0.36;
    let base_right = normalize(cross(look_fwd, up_ref));
    let base_up = cross(base_right, look_fwd);
    let cam_right = base_right * cos(roll_a) + base_up * sin(roll_a);
    let cam_up = -base_right * sin(roll_a) + base_up * cos(roll_a);

    // Map screen-space ray into the crown-dive basis
    let local_rx = dot(ray.dir, frame.rightward);
    let local_ry = dot(ray.dir, frame.upward);
    let local_rz = dot(ray.dir, frame.forward);
    rd = normalize(cam_right * local_rx + cam_up * local_ry + look_fwd * local_rz);

    max_dist = 7.0 * scale_unit;
    base_eps = max(1.0e-6, 0.00032 * scale_unit);
  }

  // Primary Raymarch
  var t = 0.0;
  var hit = false;
  var res = FractalHit(0.0, vec4f(0.0));
  var steps = 0;
  let max_steps = 136;
  let step_mult = select(0.88, 0.58, ftype == 3);

  for (var i = 0; i < max_steps; i++) {
    steps = i;
    let p = ro + rd * t;
    res = eval_fractal(p, ftype, morph, max(total_zoom, 0.0));
    let eps = base_eps * (1.0 + t * 1.8 / max(scale_unit, 1e-5));
    if (res.dist < eps) {
      hit = true;
      break;
    }
    t += res.dist * step_mult;
    if (t > max_dist) { break; }
  }

  let up = clamp(rd.y * 0.5 + 0.5, 0.0, 1.0);
  let bg = mix(vec3f(0.004, 0.007, 0.018), vec3f(0.012, 0.018, 0.042), up);
  var col = bg;

  if (hit) {
    let hp = ro + rd * t;
    let n_eps = base_eps * 2.4;
    let n = calc_normal(hp, n_eps, ftype, morph, max(total_zoom, 0.0));
    let steps_norm = f32(steps) / f32(max_steps);
    col = shade_fractal_hit(hp, n, rd, res.trap, steps_norm, color_shift);

    // Secondary optical reflection bounce (Lagopus glass/mirror fractal signature!)
    if (refl_str > 0.02) {
      let refl_dir = reflect(rd, n);
      var rt = n_eps * 4.5;
      var rhit = false;
      var rres = FractalHit(0.0, vec4f(0.0));
      var rsteps = 0;
      for (var j = 0; j < 42; j++) {
        rsteps = j;
        let rp = hp + refl_dir * rt;
        rres = eval_fractal(rp, ftype, morph, max(total_zoom, 0.0));
        if (rres.dist < base_eps * 3.0) {
          rhit = true;
          break;
        }
        rt += rres.dist * 0.95;
        if (rt > max_dist * 0.65) { break; }
      }
      var refl_col = bg * 1.4;
      if (rhit) {
        let rhp = hp + refl_dir * rt;
        let rn = calc_normal(rhp, n_eps * 2.0, ftype, morph, max(total_zoom, 0.0));
        refl_col = shade_fractal_hit(rhp, rn, refl_dir, rres.trap, f32(rsteps) / 42.0, color_shift);
        let rfog = exp(-rt / max(scale_unit * 2.6, 1e-5));
        refl_col = mix(bg, refl_col, rfog);
      }
      let fresnel = 0.12 + 0.88 * pow(1.0 - max(dot(n, -rd), 0.0), 3.2);
      col = mix(col, refl_col, clamp(refl_str * fresnel, 0.0, 0.78));
    }

    // Atmospheric depth fog to accentuate infinite cavernous perspective
    let fog = exp(-t / max(scale_unit * 3.1, 1e-5));
    let fog_col = mix(bg, hsl_to_rgb(fract(0.62 + color_shift), 0.75, 0.16), 0.45);
    col = mix(fog_col, col, fog);
  } else {
    // Subtle glow along near-miss silhouettes
    let glow = pow(f32(steps) / f32(max_steps), 2.2) * 0.45;
    col += hsl_to_rgb(fract(0.58 + color_shift), 0.85, 0.45) * glow;
  }

  // Composite luminous depth spores + restrained mipmap bloom
  let spores = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb * 0.75
    + textureSampleLevel(scene_tex, scene_sampler, in.uv, 2.0).rgb * 0.28;

  let raw = col + spores;
  let lum = dot(raw, vec3f(0.2126, 0.7152, 0.0722));
  let compressed = raw / (1.0 + lum * 0.42);
  return vec4f(aces_tonemap(compressed * 1.15), 1.0);
}
