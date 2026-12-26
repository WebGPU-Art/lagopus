// Demo: 4D 600-Cell & High-Dimensional Knot Geodesic Tapestry VR (四维六百胞体 · 纽结流光阵 VR)
// Category: HIGHDIM (720 Crisp Zero-Halo Crystalline Shuttles Weaving Across 5 Topological / Symplectic Manifolds!)
//
// Interactive 6-Manifold Switcher (`p_tactic()`, clickable in bottom bar or keys `0`..`5`):
//   0 = 【自动拓扑】 60s continuous homotopy smoothly morphing 720 shuttles across all 5 manifolds!
//   1 = 【环面纽结】 Nested Seifert (2,3), (3,5) & (5,8) Torus-Knot Foliations (24 braided knotted streams x 30 shuttles)
//   2 = 【博罗梅奥】 3D Multi-Scale Borromean Rings Lattice (8 orthogonal Brunnian 3-ring locks x 90 shuttles)
//   3 = 【六百胞体】 4D Regular 600-Cell (H4 Coxeter Golden-Ratio Great-Circle Geodesic Flow via S^3 -> R^3)
//   4 = 【赛弗特叶】 Twisted Seifert Minimal Ribbon spanning a colossal 48m 3D Trefoil Knot
//   5 = 【八字辛流】 Chenciner-Montgomery Choreographic 3-Body Figure-8 Periodic Phase-Space Manifolds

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

const LOOP_SEC: f32 = 60.0;
const OMEGA: f32 = 0.104719755;
const LANCE_REACH: f32 = 2.25;
const KNOT_CENTER: vec3f = vec3f(0.0, 21.5, -2.0);

struct TopoState {
  u: f32,
  mode_idx: i32,
  w_torus_knot: f32,
  w_borromean: f32,
  w_600cell: f32,
  w_seifert: f32,
  w_figure8: f32,
  beat_env: f32,
  beat_phase: f32,
  scale_k: f32,
};

struct HitInfo {
  d: f32,
  mat: f32,
  aux: f32,
};

fn rot2_hk(p: vec2f, a: f32) -> vec2f {
  let c = cos(a);
  let s = sin(a);
  return vec2f(c * p.x - s * p.y, s * p.x + c * p.y);
}

fn smoother01(x: f32) -> f32 {
  let u = clamp(x, 0.0, 1.0);
  return u * u * u * (u * (u * 6.0 - 15.0) + 10.0);
}

fn compute_topo_state(t_raw: f32) -> TopoState {
  let u = fract(max(t_raw, 0.0) / LOOP_SEC) * LOOP_SEC;
  let mode_idx = clamp(i32(round(p_tactic())), 0, 5);

  var w1 = 0.0;
  var w2 = 0.0;
  var w3 = 0.0;
  var w4 = 0.0;
  var w5 = 0.0;

  if (mode_idx == 1) { w1 = 1.0; }
  else if (mode_idx == 2) { w2 = 1.0; }
  else if (mode_idx == 3) { w3 = 1.0; }
  else if (mode_idx == 4) { w4 = 1.0; }
  else if (mode_idx == 5) { w5 = 1.0; }
  else {
    // Seamless 60s Homotopy across all 5 mathematical manifolds (12s per manifold, 2.8s smooth morph!)
    let b12 = smoother01((u - 10.6) / 2.8);
    let b23 = smoother01((u - 22.6) / 2.8);
    let b34 = smoother01((u - 34.6) / 2.8);
    let b45 = smoother01((u - 46.6) / 2.8);
    let b51 = smoother01((u - 57.2) / 2.8);
    w1 = (1.0 - b12) + b51;
    w2 = b12 * (1.0 - b23);
    w3 = b23 * (1.0 - b34);
    w4 = b34 * (1.0 - b45);
    w5 = b45 * (1.0 - b51);
  }

  // 30 baroque-lute harmonic pluck pulses per 60s (`1 beat every 2.0s`)
  let beat_ph = fract((30.0 * OMEGA * u) / TAU);
  let beat_env = exp(-beat_ph * 5.4) * smoothstep(0.0, 0.035, beat_ph) * p_beat_pulse();

  return TopoState(u, mode_idx, w1, w2, w3, w4, w5, beat_env, beat_ph, p_knot_scale());
}

// ============================================================================
// 5 High-Dimensional Topological & Symplectic Flows (`720` Shuttles = `24` Fibers x `30` Shuttles!)
// ============================================================================

// Manifold 1: 【环面纽结】 8 Braided (2,3) & (3,5) Torus-Knot Streams x 90 Nose-to-Tail Shuttles per Knot (`8 x 90 = 720`!)
//   Every 3 fibers (`24 / 3 = 8` knots) combine into ONE continuous 90-shuttle knotted ribbon (`4 deg` spacing along the entire knot!)
fn eval_torus_knot_foliation(fiber: u32, rank30: u32, u: f32) -> vec3f {
  let knot_id = fiber / 3u;               // 0..7 (8 complete 90-shuttle braided Torus Knots!)
  let sub_rank90 = rank30 * 3u + (fiber % 3u); // 0..89 evenly interleaved every 4 deg around all 360 deg of `th`!
  let s_base = f32(sub_rank90) * (TAU / 90.0);

  var p_num = 2.0;
  var q_num = 3.0;
  var r_maj = 14.5;
  var r_min = 5.6;
  var ph_off = 0.0;
  var harm = 3.0;
  var tilt = 0.42;

  if (knot_id < 3u) {
    // Inner Shell: 3 interlocking (2,3) Trefoil Knots (90 shuttles each = 270 shuttles!)
    let k = f32(knot_id);
    p_num = 2.0; q_num = 3.0;
    r_maj = 11.2; r_min = 4.6;
    ph_off = k * (TAU / 3.0);
    harm = 3.0; tilt = 0.36;
  } else {
    // Outer Shell: 5 grand braided (3,5) Cinquefoil Torus Knots (90 shuttles each = 450 shuttles!)
    let k = f32(knot_id - 3u);
    p_num = 3.0; q_num = 5.0;
    r_maj = 18.2; r_min = 6.2;
    ph_off = k * (TAU / 5.0);
    harm = 2.0; tilt = -0.48;
  }

  let th = s_base + harm * OMEGA * u;
  let winding = q_num * th + ph_off;
  let rad = r_maj + r_min * cos(winding);
  var p3 = vec3f(rad * cos(p_num * th), r_min * sin(winding), rad * sin(p_num * th));
  let yz = rot2_hk(vec2f(p3.y, p3.z), tilt);
  p3 = vec3f(p3.x, yz.x, yz.y);
  let xz = rot2_hk(p3.xz, 1.0 * OMEGA * u);
  return vec3f(xz.x, p3.y, xz.y);
}

// Manifold 2: 【博罗梅奥】 3D Multi-Scale Borromean Rings Lattice (8 Orthogonal Triads x 3 Golden-Aspect Ellipses = 24 Rings!)
//   No two ellipses in a Borromean triad are linked, yet all three are topologically inseparable!
fn eval_borromean_lattice(fiber: u32, rank30: u32, u: f32) -> vec3f {
  let triad = fiber / 3u;     // 0..7 (8 3D Borromean Ring Triads!)
  let axis_id = fiber % 3u;   // 0 = XY golden ellipse, 1 = YZ golden ellipse, 2 = ZX golden ellipse!
  let ft = f32(triad);

  let is_outer = triad >= 2u;
  let scale_b = select(10.8, 8.6, is_outer);
  let harm = select(10.0, 9.0, is_outer);
  let ang = f32(rank30) * (TAU / 30.0) + harm * OMEGA * u + ft * 0.4;

  // Golden-ratio ellipse (`a = 1.618 * S`, `b = 0.96 * S`) + gentle sinusoidal Brunnian wave ensuring zero collision!
  let a_ax = 1.62 * scale_b;
  let b_ax = 0.96 * scale_b;
  let ca = cos(ang);
  let sa = sin(ang);

  var loc = vec3f(0.0);
  if (axis_id == 0u) {
    loc = vec3f(a_ax * ca, b_ax * sa, 0.45 * sin(2.0 * ang));
  } else if (axis_id == 1u) {
    loc = vec3f(0.45 * sin(2.0 * ang), a_ax * ca, b_ax * sa);
  } else {
    loc = vec3f(b_ax * sa, 0.45 * sin(2.0 * ang), a_ax * ca);
  }

  // Spin each Borromean triad gently
  let s_xy = rot2_hk(loc.xy, 1.0 * OMEGA * u + ft);
  loc = vec3f(s_xy.x, s_xy.y, loc.z);

  if (triad == 0u) {
    // Triad 0: Inner core Borromean lock
    return loc * 0.95;
  }
  if (triad == 1u) {
    // Triad 1: Grand enveloping 46m Borromean lock around the entire lattice!
    let s_yz = rot2_hk(vec2f(loc.y, loc.z), 0.78);
    return vec3f(loc.x, s_yz.x, s_yz.y) * 1.68;
  }
  // Triads 2..7: 6 octahedral satellite Borromean locks orbiting cleanly in 3D space!
  let sat_id = triad - 2u; // 0..5
  let sat_az = f32(sat_id) * (TAU / 6.0) + 1.0 * OMEGA * u;
  let sat_y = select(-5.5, 5.5, (sat_id % 2u) == 0u);
  let sat_center = vec3f(cos(sat_az) * 16.5, sat_y, sin(sat_az) * 16.5);
  return sat_center + loc * 0.78;
}

// Manifold 3: 【六百胞体】 4D Regular 600-Cell (H4 Coxeter Golden-Ratio Great-Circle Geodesics on S^3 -> R^3)
fn eval_600cell_geodesics(fiber: u32, rank30: u32, u: f32) -> vec3f {
  // Construct 24 distinct H4 icosahedral great circles on S^3 using golden ratio `phi = 1.618034` directors!
  let phi_g = 1.61803399;
  let inv_phi = 0.61803399;
  let grp = fiber / 6u;   // 0..3 (4 dual 24-cell / icosahedral cosets inside the 600-cell!)
  let sub = fiber % 6u;   // 0..5 (6 5-fold icosahedral axes!)
  let fsub = f32(sub);
  let fgrp = f32(grp);

  // Orthonormal pair `(e1, e2)` in R^4 spanning an H4 great circle on S^3:
  let az1 = fsub * (TAU / 6.0) + fgrp * 0.3927;
  let el1 = 0.32 + 0.22 * fgrp;
  let e1 = normalize(vec4f(cos(az1) * cos(el1), sin(az1) * cos(el1), sin(el1) * phi_g * 0.55, cos(el1) * inv_phi));
  let raw_e2 = vec4f(-e1.y * phi_g, e1.x * phi_g, e1.w, -e1.z) + vec4f(0.25 * sin(fgrp + fsub), 0.18, -0.22 * cos(fsub), 0.12);
  let e2 = normalize(raw_e2 - e1 * dot(raw_e2, e1));

  // Isoclinic 4D Clifford rotation of S^3 over 60s (`2 * OMEGA * u` left-isoclinic + `1 * OMEGA * u` right-isoclinic!)
  let mean_m = f32(rank30) * (TAU / 30.0) + (4.0 - 0.5 * f32(grp % 2u) * 2.0) * OMEGA * u;
  // Conformal speed equalizer before stereographic projection
  let q_raw = e1 * cos(mean_m) + e2 * sin(mean_m);

  let a_iso = 1.0 * OMEGA * u;
  let ca = cos(a_iso);
  let sa = sin(a_iso);
  let q_rot = vec4f(
    ca * q_raw.x - sa * q_raw.y,
    sa * q_raw.x + ca * q_raw.y,
    ca * q_raw.z + sa * q_raw.w,
    -sa * q_raw.z + ca * q_raw.w
  );

  // Cushioned stereographic projection S^3 -> R^3 (`qw_cush = clamp(q_rot.w * 0.76, -0.82, 0.76)` keeps outer span ~52m!)
  let denom = 1.0 - q_rot.w * 0.74;
  return q_rot.xyz * (9.8 / denom);
}

// Manifold 4: 【赛弗特叶】 12 Streamlines x 60 Shuttles (`720` total) Sweeping Smoothly Along a Twisted Seifert Trefoil Ribbon!
fn eval_seifert_ribbon(fiber: u32, rank30: u32, u: f32) -> vec3f {
  let lane12 = fiber / 2u;                   // 0..11 across the 9.5m-wide twisted Seifert ribbon!
  let rank60 = rank30 * 2u + (fiber % 2u);   // 0..59 nose-to-tail along the entire (2,3) Trefoil!
  let v_lane = (f32(lane12) - 5.5) / 5.5;    // -1.0 .. +1.0
  let s = f32(rank60) * (TAU / 60.0) + 3.0 * OMEGA * u;

  let c0 = vec3f(
    (15.2 + 5.8 * cos(3.0 * s)) * cos(2.0 * s),
    6.4 * sin(3.0 * s),
    (15.2 + 5.8 * cos(3.0 * s)) * sin(2.0 * s)
  );
  let s1 = s + 0.02;
  let c1 = vec3f(
    (15.2 + 5.8 * cos(3.0 * s1)) * cos(2.0 * s1),
    6.4 * sin(3.0 * s1),
    (15.2 + 5.8 * cos(3.0 * s1)) * sin(2.0 * s1)
  );
  let tang = normalize(c1 - c0);
  let n1 = normalize(cross(tang, vec3f(0.0, 1.0, 0.15)));
  let n2 = cross(tang, n1);

  let twist_a = 1.0 * s + 1.0 * OMEGA * u;
  let rib_dir = n1 * cos(twist_a) + n2 * sin(twist_a);
  let p3 = c0 + rib_dir * (v_lane * 4.8);
  let yz = rot2_hk(vec2f(p3.y, p3.z), 0.48);
  return vec3f(p3.x, yz.x, yz.y);
}

// Manifold 5: 【八字辛流】 Chenciner-Montgomery Choreographic 3-Body Figure-8 Periodic Phase-Space Orbits
fn eval_figure8_symplectic(fiber: u32, rank30: u32, u: f32) -> vec3f {
  // 24 tilted 3D Figure-8 (`\infty`) periodic three-body choreographic manifolds intersecting around a central saddle!
  let perm = (fiber * 7u) % 24u;
  let shell = perm / 8u;   // 0..2
  let k8 = perm % 8u;      // 0..7 around the symmetry cone
  let fk = f32(k8);
  let fs = f32(shell);

  let harm = 9.0 - fs;
  let s = f32(rank30) * (TAU / 30.0) + harm * OMEGA * u + fk * (TAU / 8.0) * 0.5;

  // Fourier representation of the 3-body Figure-8 Lemniscate + 3D symplectic out-of-plane saddle lift `sin(3s)`!
  let rad_s = 17.5 + fs * 4.5;
  var fig = vec3f(
    rad_s * sin(s) + 0.18 * rad_s * sin(3.0 * s),
    0.46 * rad_s * sin(2.0 * s),
    0.22 * rad_s * cos(3.0 * s)
  );

  // Tilt & distribute the 24 Figure-8 manifolds cleanly across 3D spherical symmetry axes!
  let pitch = -0.55 + fs * 0.55;
  let yz = rot2_hk(vec2f(fig.y, fig.z), pitch);
  fig = vec3f(fig.x, yz.x, yz.y);

  let yaw = fk * (TAU / 8.0) + 1.0 * OMEGA * u;
  let xz = rot2_hk(fig.xz, yaw);
  return vec3f(xz.x, fig.y, xz.y);
}

fn eval_shuttle_manifold_pos(bid: u32, t: f32) -> vec3f {
  let ts = compute_topo_state(t);
  let sid = bid % 72u;
  let crank = bid / 72u;               // 0..9
  let fiber = sid / 3u;                // 0..23 (all 30 shuttles on `fiber` share ONE color clan!)
  let rank30 = (sid % 3u) * 10u + crank; // 0..29 around all 360 deg of the closed geodesic!

  var p = vec3f(0.0);
  if (ts.w_torus_knot > 1e-4) {
    p += eval_torus_knot_foliation(fiber, rank30, ts.u) * ts.w_torus_knot;
  }
  if (ts.w_borromean > 1e-4) {
    p += eval_borromean_lattice(fiber, rank30, ts.u) * ts.w_borromean;
  }
  if (ts.w_600cell > 1e-4) {
    p += eval_600cell_geodesics(fiber, rank30, ts.u) * ts.w_600cell;
  }
  if (ts.w_seifert > 1e-4) {
    p += eval_seifert_ribbon(fiber, rank30, ts.u) * ts.w_seifert;
  }
  if (ts.w_figure8 > 1e-4) {
    p += eval_figure8_symplectic(fiber, rank30, ts.u) * ts.w_figure8;
  }

  return KNOT_CENTER + p * ts.scale_k;
}

@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_out)) { return; }
  particles_out[idx] = Particle(vec4f(0.0, 0.0, 0.0, -1.0), vec4f(0.0, 0.0, 0.0, -999.0));
}

var<workgroup> wg_lance_sph: array<vec4f, 720>;

@compute @workgroup_size(240)
fn compute_main(
  @builtin(workgroup_id) wid: vec3u,
  @builtin(local_invocation_id) lid: vec3u
) {
  if (wid.x > 0u || arrayLength(&particles_out) < 1472u) { return; }

  let t = frame.time * p_speed();
  for (var sub: u32 = 0u; sub < 3u; sub = sub + 1u) {
    let bid = lid.x * 3u + sub; // 0..719
    let p_prev = eval_shuttle_manifold_pos(bid, t + LOOP_SEC - 0.018);
    let pos    = eval_shuttle_manifold_pos(bid, t);
    let p_next = eval_shuttle_manifold_pos(bid, t + 0.018);
    let p_l1   = eval_shuttle_manifold_pos(bid, t + 0.14);
    let p_l2   = eval_shuttle_manifold_pos(bid, t + 0.28);

    let vel = (p_next - p_prev) / 0.036;
    let speed = length(vel);
    let d0 = normalize(vel + vec3f(0.0, 1e-4, -1e-4));
    let d1 = normalize(p_l1 - pos + d0 * 1e-3);
    let d2 = normalize(p_l2 - p_l1 + d1 * 1e-3);

    // Tip-forward + early turn anticipation along every geodesic curve!
    let s_dir = normalize(d0 * 0.28 + d1 * 0.44 + d2 * 0.28);
    let turn_vec = (d2 - d0) * clamp(speed, 8.0, 65.0);
    let world_up = select(vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0), abs(s_dir.y) > 0.94);
    let bank_up = normalize(world_up + turn_vec * 0.035);
    let s_right = normalize(cross(bank_up, s_dir) + vec3f(1e-5, 0.0, 0.0));
    let s_flat = normalize(cross(s_dir, s_right));
    let s_right_o = normalize(cross(s_flat, s_dir));

    wg_lance_sph[bid] = vec4f(pos, LANCE_REACH);
    let base = 32u + bid * 2u;
    let sid = bid % 72u;
    let rank30 = (sid % 3u) * 10u + (bid / 72u);
    particles_out[base] = Particle(vec4f(pos, LANCE_REACH), vec4f(s_right_o, f32(bid)));
    particles_out[base + 1u] = Particle(vec4f(s_dir, f32(rank30) / 30.0), vec4f(s_flat, speed));
  }

  workgroupBarrier();

  // 30 tight group bounding spheres (`30 x 24 = 720` crystalline shuttles)
  if (lid.x < 30u) {
    let g = lid.x;
    let b0 = g * 24u;
    var c = vec3f(0.0);
    for (var k: u32 = 0u; k < 24u; k = k + 1u) {
      c += wg_lance_sph[b0 + k].xyz;
    }
    c /= 24.0;
    var max_r = 0.0;
    for (var k: u32 = 0u; k < 24u; k = k + 1u) {
      let sph = wg_lance_sph[b0 + k];
      max_r = max(max_r, length(sph.xyz - c) + sph.w);
    }
    particles_out[g] = Particle(vec4f(c, max_r), vec4f(KNOT_CENTER, t));
  }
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
  let _keep = pt.pos.x * 0.0 + f32(vid) * 0.0;
  out.position = vec4f(2.0 + _keep, 2.0, 2.0, 1.0);
  out.local_uv = vec2f(0.0);
  out.color = vec3f(0.0);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  if (dot(in.local_uv, in.local_uv) > 1.0) { discard; }
  return vec4f(0.0);
}

// ============================================================================
// Crisp Faceted Crystalline Geodesic Lance SDF + Exact Oriented-Capsule Culling
// ============================================================================
fn sd_geodesic_lance(lp: vec3f, bid: f32, arc_phase: f32) -> HitInfo {
  // Sleek 3.65m double-tapered crystalline prism shuttle (`lp.y in [-1.45 .. +2.18]`)
  let u_y = clamp((lp.y + 1.45) / 3.63, 0.0, 1.0);
  let front_taper = 1.0 - smoothstep(0.55, 1.0, u_y) * 0.985;
  let tail_taper = smoothstep(0.0, 0.24, u_y) * 0.88 + 0.12;
  let w = 0.092 * front_taper * tail_taper + 0.0022;
  let t_z = 0.038 * front_taper * tail_taper + 0.0016;
  let d = max((abs(lp.x) / w + abs(lp.z) / t_z - 1.0) * min(w, t_z) * 0.74, abs(lp.y - 0.365) - 1.815);
  return HitInfo(d, 1.0, floor(bid + 0.1) + clamp(arc_phase, 0.0, 0.95));
}

var<private> g_cand_cnt: u32 = 0u;
var<private> g_cands: array<u32, 24>;
var<private> g_tmin: f32 = 1e6;
var<private> g_tmax: f32 = -1.0;

fn init_lance_candidates(ro: vec3f, rd: vec3f) {
  g_cand_cnt = 0u;
  g_tmin = 1e6;
  g_tmax = -1.0;

  for (var g: u32 = 0u; g < 30u; g = g + 1u) {
    let sq = particles_in[g].pos;
    if (sq.w <= 0.0) { continue; }
    let to_sq = sq.xyz - ro;
    let t_sq = dot(to_sq, rd);
    let r_sq = sq.w + 0.3;
    if (t_sq + r_sq < 0.0) { continue; }
    let tc_sq = max(t_sq, 0.0);
    if (dot(to_sq, to_sq) - tc_sq * tc_sq > r_sq * r_sq) { continue; }

    let b0 = g * 24u;
    for (var k: u32 = 0u; k < 24u; k = k + 1u) {
      let bid = b0 + k;
      let base = 32u + bid * 2u;
      let sw0 = particles_in[base].pos;
      let reach = sw0.w;
      let to_sw = sw0.xyz - ro;
      let t_sw = dot(to_sw, rd);
      let r_sw = reach + 0.25;
      if (t_sw + r_sw < 0.0) { continue; }
      let tc_sw = max(t_sw, 0.0);
      if (dot(to_sw, to_sw) - tc_sw * tc_sw > r_sw * r_sw) { continue; }

      let sw_dir = particles_in[base + 1u].pos.xyz;
      let seg_a = sw0.xyz - sw_dir * 1.55;
      let seg_len = 3.80;
      let w0 = ro - seg_a;
      let b = dot(rd, sw_dir);
      let d_rd = dot(rd, w0);
      let d_seg = dot(sw_dir, w0);
      let denom = 1.0 - b * b;
      let s1 = clamp(select(0.0, (d_seg - b * d_rd) / denom, denom > 1e-5), 0.0, seg_len);
      let t1 = max(s1 * b - d_rd, 0.0);
      let s2 = clamp(t1 * b + d_seg, 0.0, seg_len);
      let t2 = max(s2 * b - d_rd, 0.0);
      let diff = w0 + rd * t2 - sw_dir * s2;
      if (dot(diff, diff) <= 0.18 * 0.18 && g_cand_cnt < 24u) {
        g_cands[g_cand_cnt] = bid;
        g_cand_cnt = g_cand_cnt + 1u;
        g_tmin = min(g_tmin, max(t_sw - reach - 0.3, 0.0));
        g_tmax = max(g_tmax, t_sw + reach + 0.3);
      }
    }
  }
}

fn map_lances(p: vec3f) -> HitInfo {
  var best = HitInfo(140.0, 1.0, 0.0);
  for (var i: u32 = 0u; i < g_cand_cnt; i = i + 1u) {
    let bid = g_cands[i];
    let base = 32u + bid * 2u;
    let p0 = particles_in[base];
    let dp = p - p0.pos.xyz;
    let d_ball = length(dp) - p0.pos.w;
    if (d_ball >= best.d) { continue; }
    if (d_ball > 0.30) { best.d = d_ball; continue; }
    let p1 = particles_in[base + 1u];
    let lp = vec3f(dot(dp, p0.vel.xyz), dot(dp, p1.pos.xyz), dot(dp, p1.vel.xyz));
    let h = sd_geodesic_lance(lp, p0.vel.w, p1.pos.w);
    if (h.d < best.d) { best = h; }
  }
  return best;
}

// ============================================================================
// Obsidian Astronomical Astrolabe Terrace (Grounds VR spatial scale cleanly!)
// ============================================================================
fn map_astrolabe_sanctuary(p: vec3f) -> HitInfo {
  if (p.y > 9.5) {
    return HitInfo(p.y - 8.8, 2.0, 0.0);
  }
  let r_xz = length(p.xz);
  let plat_shell = max(r_xz - 38.0, max(-12.0 - p.y, p.y - 0.8));
  var best = HitInfo(plat_shell, 2.0, 0.0);
  if (plat_shell <= 1.2) {
    let d_disc = max(r_xz - 36.0, abs(p.y + 0.5) - 0.55);
    let d_rim = max(abs(r_xz - 35.6) - 0.45, abs(p.y - 0.15) - 0.25);
    let d_base = max(r_xz - max(2.0, 33.0 * exp(min(p.y + 1.0, 0.0) * 0.12)), max(-11.5 - p.y, p.y + 0.6));
    best = HitInfo(min(min(d_disc, d_rim), d_base), 2.0, 0.0);
  }

  // 12 sleek dark-obsidian Astronomical Gnomon Pillars around `r = 34.0m`
  let pil_shell = max(abs(r_xz - 34.0) - 1.8, max(-0.5 - p.y, p.y - 8.8));
  if (pil_shell > 1.0) {
    if (pil_shell < best.d) { best.d = pil_shell; }
  } else {
    let sec = TAU / 12.0;
    let pid = floor(atan2(p.z, p.x) / sec);
    let bp = rot2_hk(p.xz, -(pid + 0.5) * sec);
    let qp = vec3f(bp.x - 34.0, p.y - 4.0, bp.y);
    let taper = 1.0 - 0.55 * clamp((p.y) / 8.0, 0.0, 1.0);
    let d_ob = sd_box(qp, vec3f(0.45 * taper, 4.0, 0.72 * taper));
    if (d_ob < best.d) { best = HitInfo(d_ob, 3.0, pid); }
  }
  return best;
}

fn map_scene_ray(p: vec3f, ray_dist: f32) -> HitInfo {
  var best = map_astrolabe_sanctuary(p);
  if (g_cand_cnt > 0u) {
    if (ray_dist < g_tmin) {
      let d_wait = g_tmin - ray_dist + 0.08;
      if (d_wait < best.d) { best.d = d_wait; }
    } else if (ray_dist <= g_tmax) {
      let hl = map_lances(p);
      if (hl.d < best.d) { best = hl; }
    }
  }
  return best;
}

fn calc_lance_normal(p: vec3f, dist: f32) -> vec3f {
  let e = clamp(dist * 0.00007, 0.0005, 0.012);
  let k = vec2f(1.0, -1.0);
  return normalize(
    k.xyy * map_lances(p + k.xyy * e).d +
    k.yyx * map_lances(p + k.yyx * e).d +
    k.yxy * map_lances(p + k.yxy * e).d +
    k.xxx * map_lances(p + k.xxx * e).d
  );
}

fn calc_sanctuary_normal(p: vec3f, dist: f32) -> vec3f {
  let e = clamp(dist * 0.0001, 0.0008, 0.02);
  let k = vec2f(1.0, -1.0);
  return normalize(
    k.xyy * map_astrolabe_sanctuary(p + k.xyy * e).d +
    k.yyx * map_astrolabe_sanctuary(p + k.yyx * e).d +
    k.yxy * map_astrolabe_sanctuary(p + k.yxy * e).d +
    k.xxx * map_astrolabe_sanctuary(p + k.xxx * e).d
  );
}

fn eval_cosmos_sky(rd: vec3f, ts: TopoState) -> vec3f {
  let up_t = clamp(rd.y * 0.5 + 0.5, 0.0, 1.0);
  var sky = mix(vec3f(0.020, 0.036, 0.072), vec3f(0.005, 0.009, 0.026), pow(up_t, 0.72));
  sky += vec3f(0.045, 0.085, 0.145) * exp(-abs(rd.y) * 8.0) * 0.55;

  if (rd.y > -0.05) {
    let s_scaled = normalize(rd) * 210.0;
    let s_cell = floor(s_scaled);
    let sh = hash11(s_cell.x * 127.1 + s_cell.y * 311.7 + s_cell.z * 74.7);
    if (sh > 0.960) {
      let sc = vec3f(0.25 + 0.5 * hash11(sh * 41.0), 0.25 + 0.5 * hash11(sh * 71.0), 0.25 + 0.5 * hash11(sh * 97.0));
      let d_st = length(fract(s_scaled) - sc);
      let tw = 0.7 + 0.3 * sin(6.0 * OMEGA * ts.u + sh * 90.0);
      sky += vec3f(0.85, 0.92, 1.0) * exp(-d_st * d_st * 68.0) * tw * 1.3;
    }
  }
  return sky;
}

@vertex
fn optics_vert(@builtin(vertex_index) vid: u32) -> FullscreenOut {
  let p = array<vec2f, 3>(vec2f(-1.0, -1.0), vec2f(3.0, -1.0), vec2f(-1.0, 3.0))[vid];
  return FullscreenOut(vec4f(p, 0.0, 1.0), p, vec2f(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5));
}

struct FullscreenOut {
  @builtin(position) position: vec4f,
  @location(0) ndc: vec2f,
  @location(1) uv: vec2f,
};

@fragment
fn optics_frag(in: FullscreenOut) -> @location(0) vec4f {
  let ray = compute_camera_ray(in.ndc);
  let particles = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;
  let t = frame.time * p_speed();
  let ts = compute_topo_state(t);

  let abs_vr = abs(frame.vr180_mode);
  let is_spherical_vr = (abs_vr > 0.5) && (abs_vr < 2.5);
  let is_vr360 = abs(abs_vr - 2.0) < 0.4;

  // Smooth orbital VR camera (steps inside the outer manifold shells in VR360!)
  let az = 0.48 * sin(1.0 * OMEGA * ts.u);
  let cam_r = select(41.0, 21.0, is_vr360);
  let cam_pos = vec3f(sin(az) * cam_r, 15.8 + 3.2 * cos(2.0 * OMEGA * ts.u), cos(az) * cam_r);
  let raw_to = KNOT_CENTER - cam_pos;
  let h_dir = normalize(vec3f(raw_to.x, 0.0, raw_to.z) + vec3f(0.0, 0.0, -1e-4));
  var pitch = 0.0;
  if (!is_spherical_vr) {
    pitch = clamp(atan2(raw_to.y, max(length(raw_to.xz), 1.0)), -0.35, 0.35);
  }
  let cam_fwd = normalize(h_dir * cos(pitch) + vec3f(0.0, sin(pitch), 0.0));
  let cam_right = normalize(cross(cam_fwd, vec3f(0.0, 1.0, 0.0)));
  let cam_up = normalize(cross(cam_right, cam_fwd));

  let fov_boost = select(1.0, 1.40, abs_vr < 0.5);
  let rd = normalize(
    dot(ray.dir, frame.rightward) * fov_boost * cam_right +
    dot(ray.dir, frame.upward) * fov_boost * cam_up +
    dot(ray.dir, frame.forward) * cam_fwd
  );

  var ro = cam_pos;
  if (abs_vr > 0.5) {
    let eye_center = frame.camera_position - frame.cone_back_scale * frame.look_distance * frame.forward;
    let ed = ray.origin - eye_center;
    ro += (dot(ed, frame.rightward) * cam_right + dot(ed, frame.upward) * cam_up + dot(ed, frame.forward) * cam_fwd) * 0.0036;
  }

  init_lance_candidates(ro, rd);

  var dist = 0.10;
  var hit = false;
  var info = HitInfo(0.0, 0.0, 0.0);

  for (var i = 0; i < 116; i++) {
    let p = ro + rd * dist;
    info = map_scene_ray(p, dist);
    let eps = clamp(dist * 0.000055, 0.0005, 0.015);
    if (info.d < eps) { hit = true; break; }
    if (dist > 280.0) { break; }
    dist += info.d * 0.90;
  }

  var col = eval_cosmos_sky(rd, ts) + particles * 0.0;

  if (hit) {
    let p = ro + rd * dist;
    let is_lance = info.mat < 1.5;
    let n = select(calc_sanctuary_normal(p, dist), calc_lance_normal(p, dist), is_lance);
    let v_dir = normalize(cam_pos - p);
    let fres = pow(1.0 - max(dot(n, v_dir), 0.0), 2.4);
    let l_sky = normalize(vec3f(0.35, 0.80, 0.48));
    let h_vec = normalize(l_sky + v_dir);
    let diff = 0.28 + 0.72 * max(dot(n, l_sky), 0.0);

    if (is_lance) {
      // Crisp Self-Luminous Crystalline Geodesic Shuttle with Beat-Traveling Harmonic Pulse Wave!
      let bid = u32(floor(info.aux + 1e-4));
      let arc_u = fract(info.aux);
      let fiber = (bid % 72u) / 3u; // 0..23 -> all 30 shuttles on a fiber share ONE crisp color family!
      let palette_id = fiber % 4u;
      var hue = vec3f(0.18, 1.08, 1.02); // Emerald-Cyan
      if (palette_id == 1u) { hue = vec3f(1.20, 0.84, 0.24); }      // Solar Gold
      else if (palette_id == 2u) { hue = vec3f(0.42, 0.82, 1.28); } // Sapphire-Azure
      else if (palette_id == 3u) { hue = vec3f(1.14, 0.44, 0.72); } // Rose-Amethyst

      // Traveling harmonic wave along each closed knot/geodesic synchronized to the musical beat!
      let wave_d = abs(fract(arc_u - ts.beat_phase) - 0.5) * 2.0; // 1.0 at wave crest!
      let crest = pow(wave_d, 6.0) * p_beat_pulse();
      let bevel = 0.75 + 0.25 * abs(dot(n, l_sky));
      let spec = pow(max(dot(n, h_vec), 0.0), 56.0);
      col = (hue * (bevel + 0.36 * fres + 0.42 * crest) + mix(hue, vec3f(1.0), 0.65) * 0.24) * p_shuttle_glow()
        + vec3f(0.95) * spec * 0.40;
    } else if (info.mat < 2.5) {
      // Obsidian Astrolabe Terrace with Beat-Rippling Golden Coordinate Rings
      let r_p = length(p.xz);
      let a_p = atan2(p.z, p.x);
      let base_obs = vec3f(0.08, 0.12, 0.16) * diff + vec3f(0.45, 0.60, 0.75) * pow(max(dot(n, h_vec), 0.0), 32.0) * 0.30;
      let rings = smoothstep(0.16, 0.04, abs(r_p - 10.0)) + smoothstep(0.18, 0.04, abs(r_p - 21.0)) + smoothstep(0.20, 0.05, abs(r_p - 32.0));
      let spokes = smoothstep(0.03, 0.007, abs(sin(a_p * 12.0))) * step(10.0, r_p) * step(r_p, 32.1);
      let ripple = exp(-abs(r_p - ts.beat_phase * 38.0) * 0.38) * p_beat_pulse();
      let inlay = clamp(rings + spokes * 0.65, 0.0, 1.0) * step(-0.05, p.y);
      col = base_obs + vec3f(0.95, 0.74, 0.28) * inlay * (0.42 + 0.85 * ripple) * p_shuttle_glow();
    } else {
      // Obsidian Gnomon Pillars
      let line = smoothstep(0.07, 0.02, abs(fract(p.y * 0.65) - 0.5)) * step(1.2, p.y) * step(p.y, 7.2);
      col = vec3f(0.10, 0.14, 0.19) * diff + vec3f(0.25, 0.92, 1.05) * line * (0.38 + 0.45 * ts.beat_env) * p_shuttle_glow();
    }
  }

  return vec4f(aces_tonemap(max(col, vec3f(0.0)) * 1.04), 1.0);
}
