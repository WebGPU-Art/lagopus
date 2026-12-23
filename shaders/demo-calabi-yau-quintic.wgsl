// Demo: 6D Quintic Calabi-Yau Manifold Projection (String Theory Complex Geometry)
// Category: HIGHDIM (6D Complex Manifold -> 3D SU(3) Unitary Projection)
// Visualizes a 3D cross-section of the 6D Fermat Quintic Calabi-Yau manifold (z1^n + z2^n + z3^n = 1 in C^3 = R^6)
// continuously rotated in 6D complex unitary space SU(3), with holomorphic coordinate veins and Kähler flow particles.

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
  let u = hash11(fi * 1.31) * TAU;
  let v = acos(clamp(hash11(fi * 2.57) * 2.0 - 1.0, -1.0, 1.0));
  let r = 85.0 + hash11(fi * 3.79) * 220.0;
  let p = vec3f(r * sin(v) * cos(u), r * cos(v), r * sin(v) * sin(u));
  particles_out[idx] = Particle(
    vec4f(p, hash11(fi * 5.13)),
    vec4f(u, v, r, 0.85 + hash11(fi * 6.71) * 1.5)
  );
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  let t = frame.time * 0.25 * p_speed();
  var p = pt.pos.xyz;
  // Holomorphic Kähler swirl around the 6D manifold lobes
  let sw = swirl_field(p * 1.15, t) * 42.0;
  let tang = normalize(cross(vec3f(0.25, 1.0, 0.15), p + vec3f(0.01))) * 26.0;
  p += (sw + tang) * dt;
  let rad = length(p);
  if (rad > 340.0 || rad < 35.0) {
    let fi = f32(idx) + fract(frame.time) * 29.0;
    let u = hash11(fi * 1.73) * TAU;
    let v = acos(clamp(hash11(fi * 2.89) * 2.0 - 1.0, -1.0, 1.0));
    let r = 95.0 + hash11(fi * 4.07) * 195.0;
    p = vec3f(r * sin(v) * cos(u), r * cos(v), r * sin(v) * sin(u));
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
  let px_size = clamp(pt.vel.w * 2.1 / max(proj.r + 1.2, 0.35), 1.0, 7.5);
  let ndc_off = vec2f(
    quad.x * px_size * 2.0 / max(frame.screen_wh.x, 1.0),
    quad.y * px_size * 2.0 / max(frame.screen_wh.y, 1.0)
  );
  out.position = vec4f(proj.ndc.xy + ndc_off, 0.0, 1.0);
  out.local_uv = quad;
  out.color = mix(vec3f(1.0, 0.80, 0.46), vec3f(0.36, 0.86, 1.0), pt.pos.w);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.3) * 0.48;
  return vec4f(in.color * a, a);
}

// Complex power z^n in polar form for smooth arbitrary degree n in [3..7]
fn cpow_n(z: vec2f, n: f32) -> vec2f {
  let r = length(z);
  if (r < 1e-5) { return vec2f(0.0); }
  let a = atan2(z.y, z.x) * n;
  let rn = pow(r, n);
  return vec2f(rn * cos(a), rn * sin(a));
}

// Evaluate 6D Calabi-Yau Quintic z1^n + z2^n + z3^n = 1 sliced & rotated in R^6
struct CySample {
  dist: f32,
  phase1: f32,
  phase2: f32,
  sheet: f32,
};

fn eval_calabi_yau_raw(p: vec3f, t: f32) -> vec4f {
  // Embed 3D point p into R^6 = C^3 with a smooth non-trivial 6D slice offset
  let a1 = t * 0.34 * p_rot6d();
  let a2 = t * 0.23 * p_rot6d() + 0.7;
  let a3 = t * 0.19 * p_rot6d() - 0.4;

  var x1 = p.x;
  var y1 = p.y;
  var x2 = p.z;
  var y2 = 0.36 * sin(a2) + p.x * 0.32 - p.y * 0.24;
  var x3 = 0.34 * cos(a3) - p.z * 0.28 + p.y * 0.30;
  var y3 = 0.28 * sin(a1 * 0.8) + p.x * 0.22 + p.z * 0.26;

  // Apply 3 orthogonal 6D unitary plane rotations mixing real & imaginary parts across (z1, z2, z3)
  let r14 = rot2(vec2f(x1, y2), a1);
  x1 = r14.x; y2 = r14.y;
  let r25 = rot2(vec2f(y1, x3), a2);
  y1 = r25.x; x3 = r25.y;
  let r36 = rot2(vec2f(x2, y3), a3);
  x2 = r36.x; y3 = r36.y;

  let z1 = vec2f(x1, y1);
  let z2 = vec2f(x2, y2);
  let z3 = vec2f(x3, y3);

  let n = round(clamp(p_degree(), 3.0, 7.0));
  let w1 = cpow_n(z1, n);
  let w2 = cpow_n(z2, n);
  let w3 = cpow_n(z3, n);

  // Complex polynomial F(z1, z2, z3) = z1^n + z2^n + z3^n - 1 = 0 (codimension-2 in R^6, thickened tube/ribbon in 3D slice)
  // Taking Re(F * e^{i*psi}) gives a smooth multi-handled 2D Calabi-Yau hypersurface in R^3!
  let psi = t * 0.28;
  let f_vec = w1 + w2 + w3 - vec2f(1.0, 0.0);
  let f_proj = f_vec.x * cos(psi) + f_vec.y * sin(psi);
  let f_orth = -f_vec.x * sin(psi) + f_vec.y * cos(psi);

  let ph1 = atan2(z1.y, z1.x);
  let ph2 = atan2(z2.y, z2.x);
  // Combine both real & imaginary parts for rich multi-lobed Riemann surface bridges + outer bounding envelope
  let surf_val = length(vec2f(f_proj, f_orth * 0.52)) - 0.34;
  return vec4f(surf_val, ph1, ph2, atan2(f_vec.y, f_vec.x));
}

fn map_calabi_yau(p_in: vec3f, t: f32) -> CySample {
  // Gentle 3D sculptural rotation so all 5-fold handles sweep past the camera
  var p = p_in;
  let rxz = rot2(p.xz, t * 0.16);
  p = vec3f(rxz.x, p.y, rxz.y);
  let rxy = rot2(p.xy, sin(t * 0.14) * 0.35);
  p = vec3f(rxy.x, rxy.y, p.z);

  let r = length(p);
  if (r > 2.35) {
    return CySample(r - 2.15, 0.0, 0.0, 0.0);
  }

  let c0 = eval_calabi_yau_raw(p, t);
  let eps = 0.008;
  let gx = eval_calabi_yau_raw(p + vec3f(eps, 0.0, 0.0), t).x - c0.x;
  let gy = eval_calabi_yau_raw(p + vec3f(0.0, eps, 0.0), t).x - c0.x;
  let gz = eval_calabi_yau_raw(p + vec3f(0.0, 0.0, eps), t).x - c0.x;
  let grad = max(length(vec3f(gx, gy, gz)) / eps, 0.65);

  // Thin-shell Riemann sheet + delicate holomorphic filigree cutouts + bounding sphere intersection
  let raw_d = c0.x / grad;
  let shell = abs(raw_d) - 0.032;
  let bound = r - 1.92;

  // Optional holomorphic coordinate filigree perforation
  let grid = abs(sin(c0.y * 5.0)) * abs(sin(c0.z * 5.0));
  let carve = (0.14 * p_filigree() - grid * 0.28) * 0.12;
  let d = max(max(shell, bound), carve);
  return CySample(d, c0.y, c0.z, c0.w);
}

fn calc_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.0028, -0.0028);
  return normalize(
    e.xyy * map_calabi_yau(p + e.xyy, t).dist +
    e.yyx * map_calabi_yau(p + e.yyx, t).dist +
    e.yxy * map_calabi_yau(p + e.yxy, t).dist +
    e.xxx * map_calabi_yau(p + e.xxx, t).dist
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

  // Scale world camera (~600 units) cleanly into manifold frame (~3.6 units) preserving stereo IPD!
  let ro = ray.origin * 0.0058;
  let rd = ray.dir;

  var dist = 0.25;
  var hit = false;
  var sample_hit = CySample(0.0, 0.0, 0.0, 0.0);
  var aura = vec3f(0.0);
  var steps = 0;

  for (var i = 0; i < 104; i++) {
    steps = i;
    let p = ro + rd * dist;
    let s = map_calabi_yau(p, t);
    let g = exp(-abs(s.dist) * 26.0) * 0.009;
    let gcol = mix(vec3f(0.96, 0.72, 0.36), vec3f(0.32, 0.84, 1.0), 0.5 + 0.5 * sin(s.sheet));
    aura += gcol * g;
    if (s.dist < 0.0016) {
      hit = true;
      sample_hit = s;
      break;
    }
    if (dist > 10.0) { break; }
    dist += max(s.dist * 0.68, 0.003);
  }

  let bg = mix(vec3f(0.010, 0.014, 0.030), vec3f(0.026, 0.036, 0.068), clamp(rd.y * 0.5 + 0.5, 0.0, 1.0));
  var col = bg + aura * p_glow();

  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t);
    let l1 = normalize(vec3f(0.55, 0.82, 0.48));
    let l2 = normalize(vec3f(-0.65, -0.25, 0.70));
    let diff1 = max(dot(n, l1), 0.0);
    let diff2 = max(dot(n, l2), 0.0);
    let sss = pow(max(dot(-n, l1), 0.0), 1.6) * 0.42;
    let spec = pow(max(dot(reflect(-l1, n), -rd), 0.0), 44.0);
    let fres = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
    let ao = exp(-f32(steps) * 0.018);

    // Thin-film iridescent pearl-porcelain palette indexed by Riemann sheet phase
    let sheet_u = 0.5 + 0.5 * sin(sample_hit.sheet + fres * 2.2);
    let pearl = vec3f(0.92, 0.89, 0.84);
    let opal_cyan = vec3f(0.24, 0.78, 0.92);
    let rose_gold = vec3f(0.94, 0.58, 0.46);
    let base_albedo = mix(mix(opal_cyan, pearl, 0.55), rose_gold, sheet_u * 0.65);

    // Golden holomorphic coordinate veins along arg(z1) and arg(z2)
    let line1 = exp(-abs(sin(sample_hit.phase1 * 5.0)) * 22.0);
    let line2 = exp(-abs(sin(sample_hit.phase2 * 5.0)) * 22.0);
    let vein = clamp(line1 + line2, 0.0, 1.0);
    let gold_inlay = vec3f(1.25, 0.92, 0.42) * vein * (0.65 + 0.55 * p_glow());

    let irid_rim = hsl_to_rgb(fract(sheet_u * 0.6 + fres * 0.45 + 0.55), 0.82, 0.64);
    let lit = base_albedo * (0.26 + diff1 * 0.95 + diff2 * 0.35 + sss) * ao
      + gold_inlay
      + irid_rim * fres * 0.68
      + vec3f(1.0, 0.97, 0.90) * spec * 0.95;

    col = mix(bg, lit, exp(-dist * 0.06)) + aura * p_glow() * 0.75;
  }

  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
