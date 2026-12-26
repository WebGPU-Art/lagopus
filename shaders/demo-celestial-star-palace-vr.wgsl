// Demo: Celestial Star Palace & 180m Grand Armillary Array VR (云海天宫 · 周天星斗大阵 VR)
// Category: ORIG-180 (Monumental Eastern Xianxia Architecture + Colossal Celestial Armillary + Beat-Synced Star-Shuttles)
//
// Interactive 6-Chapter Switcher (`p_tactic()`, clickable in bottom bar or keys `0`..`5`):
//   0 = 【自动巡礼】 60s seamless VR voyage: Sky-Bridge -> Star Terrace -> 180m Armillary Heart -> Cloud Overlook
//   1 = 【山门远眺】 Panoramic view from outer White-Jade Sky-Bridge framing Palace + 180m Armillary overhead
//   2 = 【天街穿行】 Smooth glide along lantern-lit White-Jade Sky-Bridge into the Octagonal Star Terrace
//   3 = 【浑天星枢】 Floating inside the 180m counter-rotating Golden Armillary Rings amidst streaming star-shuttles
//   4 = 【星宿齐鸣】 Beat-synchronized Star-Chords firing from the 12 Constellation Pillars into the zenith Lodestar
//   5 = 【云海俯瞰】 High zenith overlook gazing down through the rotating golden star-rings onto the palace & cloud sea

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
const OMEGA: f32 = 0.104719755; // TAU / 60.0
const SHUTTLE_REACH: f32 = 2.65;
const ARMILLARY_CENTER: vec3f = vec3f(0.0, 54.0, -8.0);

struct PalaceState {
  u: f32,
  mode_idx: i32,
  w_gate: f32,
  w_avenue: f32,
  w_armillary: f32,
  w_chime: f32,
  w_zenith: f32,
  beat_env: f32,      // Sharp musical measure downbeat pulse (24 beats per 60s = every 2.5s!)
  beat_wave_r: f32,   // Outward-propagating radial harmonic ripple radius
  ring_scale: f32,
};

struct HitInfo {
  d: f32,
  mat: f32,
  aux: f32,
};

fn rot2_cp(p: vec2f, a: f32) -> vec2f {
  let c = cos(a);
  let s = sin(a);
  return vec2f(c * p.x - s * p.y, s * p.x + c * p.y);
}

fn smoother01(x: f32) -> f32 {
  let u = clamp(x, 0.0, 1.0);
  return u * u * u * (u * (u * 6.0 - 15.0) + 10.0);
}

fn sd_torus_xz(p: vec3f, r_maj: f32, r_min: f32) -> f32 {
  let q = vec2f(length(p.xz) - r_maj, p.y);
  return length(q) - r_min;
}

fn compute_palace_state(t_raw: f32) -> PalaceState {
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
    let b12 = smoother01((u - 10.5) / 3.0);
    let b24 = smoother01((u - 22.5) / 3.0);
    let b43 = smoother01((u - 34.5) / 3.0);
    let b35 = smoother01((u - 46.5) / 3.0);
    let b51 = smoother01((u - 56.5) / 3.5);
    w1 = (1.0 - b12) + b51;
    w2 = b12 * (1.0 - b24);
    w4 = b24 * (1.0 - b43);
    w3 = b43 * (1.0 - b35);
    w5 = b35 * (1.0 - b51);
  }

  // 24 musical singing-bowl / chime downbeats per 60s (`1 beat every 2.5s` = exact harmonic lock!)
  let beat_ph = fract((24.0 * OMEGA * u) / TAU);
  let raw_pulse = exp(-beat_ph * 5.2) * smoothstep(0.0, 0.04, beat_ph);
  let beat_env = raw_pulse * p_beat_pulse();
  let beat_wave_r = beat_ph * 96.0;

  return PalaceState(u, mode_idx, w1, w2, w3, w4, w5, beat_env, beat_wave_r, p_ring_scale());
}

// ============================================================================
// Armillary Ring Orientation Helper (Shared by SDF & Orbiting Star-Shuttles!)
// ============================================================================
fn armillary_ring_to_world(lp: vec3f, ring_id: u32, u: f32) -> vec3f {
  var q = lp;
  if (ring_id == 0u) {
    let p_yz = rot2_cp(vec2f(q.y, q.z), 0.48);
    q = vec3f(q.x, p_yz.x, p_yz.y);
    let p_xz = rot2_cp(q.xz, 2.0 * OMEGA * u);
    q = vec3f(p_xz.x, q.y, p_xz.y);
  } else if (ring_id == 1u) {
    let p_xy = rot2_cp(q.xy, -0.72);
    q = vec3f(p_xy.x, p_xy.y, q.z);
    let p_xz = rot2_cp(q.xz, -1.0 * OMEGA * u + 0.8);
    q = vec3f(p_xz.x, q.y, p_xz.y);
  } else {
    let p_yz = rot2_cp(vec2f(q.y, q.z), 1.08);
    q = vec3f(q.x, p_yz.x, p_yz.y);
    let p_xz = rot2_cp(q.xz, 1.0 * OMEGA * u + 2.1);
    q = vec3f(p_xz.x, q.y, p_xz.y);
  }
  return ARMILLARY_CENTER + q;
}

fn world_to_armillary_ring(wp: vec3f, ring_id: u32, u: f32) -> vec3f {
  var q = wp - ARMILLARY_CENTER;
  if (ring_id == 0u) {
    let p_xz = rot2_cp(q.xz, -2.0 * OMEGA * u);
    q = vec3f(p_xz.x, q.y, p_xz.y);
    let p_yz = rot2_cp(vec2f(q.y, q.z), -0.48);
    q = vec3f(q.x, p_yz.x, p_yz.y);
  } else if (ring_id == 1u) {
    let p_xz = rot2_cp(q.xz, 1.0 * OMEGA * u - 0.8);
    q = vec3f(p_xz.x, q.y, p_xz.y);
    let p_xy = rot2_cp(q.xy, 0.72);
    q = vec3f(p_xy.x, p_xy.y, q.z);
  } else {
    let p_xz = rot2_cp(q.xz, -1.0 * OMEGA * u - 2.1);
    q = vec3f(p_xz.x, q.y, p_xz.y);
    let p_yz = rot2_cp(vec2f(q.y, q.z), -1.08);
    q = vec3f(q.x, p_yz.x, p_yz.y);
  }
  return q;
}

// ============================================================================
// 576 Crisp Self-Luminous Star-Shuttles / Jade Cranes Kinematics (`compute_main`)
// ============================================================================
fn eval_star_shuttle_pos(bid: u32, t: f32, ps: PalaceState) -> vec3f {
  let u = fract(max(t, 0.0) / LOOP_SEC) * LOOP_SEC;
  let rs = ps.ring_scale;

  if (bid < 240u) {
    // Cohort A (240 shuttles): Weaving in dual helical lanes along the 3 colossal 160m Armillary Rings!
    let ring_id = bid % 3u;
    let slot = bid / 3u; // 0..79 around the ring
    let fslot = f32(slot);
    var r_maj = 32.0 * rs;
    var harm = 4.0;
    if (ring_id == 1u) { r_maj = 52.0 * rs; harm = -3.0; }
    else if (ring_id == 2u) { r_maj = 74.0 * rs; harm = 2.0; }

    let ang = harm * OMEGA * u + fslot * (TAU / 80.0);
    let helix_a = 12.0 * OMEGA * u + fslot * 0.78;
    let r_off = 2.8 + 1.1 * cos(helix_a);
    let y_off = 2.4 * sin(helix_a);
    let lp = vec3f((r_maj + r_off) * cos(ang), y_off, (r_maj + r_off) * sin(ang));
    return armillary_ring_to_world(lp, ring_id, u);
  }

  if (bid < 432u) {
    // Cohort B (192 shuttles): 12 Constellation Pillar -> Zenith Lodestar Beat-Driven Starlight Streams!
    // In `4: 星宿齐鸣` (and smoothly throughout), shuttles spiral up from the 12 Star-Pillars (`r=38m, y=18m`)
    // straight into the Zenith Lodestar (`0, 54, -8`), surging with beat acceleration, then arching wide back down!
    let cid = bid - 240u;     // 0..191
    let pillar = cid % 12u;   // 0..11 around the plaza
    let rank16 = cid / 12u;   // 0..15 along each constellation chord
    let fp = f32(pillar);
    let paz = fp * (TAU / 12.0) + TAU / 24.0;
    let p_base = vec3f(cos(paz) * 37.5, 19.5, sin(paz) * 37.5);
    let p_star = ARMILLARY_CENTER;
    let out_dir = vec3f(cos(paz), 0.0, sin(paz));
    let side_dir = vec3f(-sin(paz), 0.0, cos(paz));

    // 6 full loop cycles per 60s (`10s` per cycle), 16 shuttles evenly spaced around each loop!
    let ph = fract((6.0 * OMEGA * u) / TAU + f32(rank16) / 16.0 + fp * 0.08333);
    if (ph < 0.45) {
      // Ascending golden/cyan starlight beam from Constellation Pillar into the Zenith Lodestar!
      let s = ph / 0.45;
      let swirl = sin(s * PI) * 2.2;
      let swirl_a = s * TAU * 2.0 + fp;
      return mix(p_base, p_star, s) + (out_dir * cos(swirl_a) + side_dir * sin(swirl_a)) * swirl;
    } else {
      // Grand celestial waterfall arc sweeping wide (`r = 66m`) across the palace eaves back to the pillar!
      let s = (ph - 0.45) / 0.55;
      let arc_h = sin(s * PI) * 18.0;
      let rad_flare = sin(s * PI) * 32.0;
      let sweep_az = paz + s * (TAU / 6.0);
      let sw_dir = vec3f(cos(sweep_az), 0.0, sin(sweep_az));
      let base_next = vec3f(cos(paz + TAU / 6.0) * 37.5, 19.5, sin(paz + TAU / 6.0) * 37.5);
      // Wait: keep loop closed at `p_base` (`sweep_az` returns to `paz` via `sin(s * PI)` lateral curl!)
      let _unused = base_next.x;
      let curl_dir = vec3f(cos(paz + sin(s * PI) * 0.52), 0.0, sin(paz + sin(s * PI) * 0.52));
      return mix(p_star, p_base, s) + curl_dir * rad_flare + vec3f(0.0, arc_h, 0.0) + sw_dir * 0.0;
    }
  }

  // Cohort C (144 shuttles): 6 Graceful Crane-Flock Streams circling wide around the Palace & Sky-Bridge (`24` cranes per stream, cleanly spaced!)
  let fid = bid - 432u;    // 0..143
  let flock = fid / 24u;   // 0..5
  let member = fid % 24u;  // 0..23
  let ff = f32(flock);
  let fm = f32(member);
  let ts = 3.0 * OMEGA * u + fm * (TAU / 24.0) + ff * (TAU / 6.0);

  let rad_x = 58.0 + ff * 4.5 + 8.0 * cos(2.0 * ts);
  let rad_z = 54.0 + ff * 3.5;
  let ry = 18.0 + 10.0 * sin(2.0 * ts + ff) + ff * 2.4;
  return vec3f(rad_x * cos(ts), ry, rad_z * sin(ts) - 16.0);
}

@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_out)) { return; }
  particles_out[idx] = Particle(vec4f(0.0, 0.0, 0.0, -1.0), vec4f(0.0, 0.0, 0.0, -999.0));
}

var<workgroup> wg_shuttle_sph: array<vec4f, 576>;

@compute @workgroup_size(192)
fn compute_main(
  @builtin(workgroup_id) wid: vec3u,
  @builtin(local_invocation_id) lid: vec3u
) {
  if (wid.x > 0u || arrayLength(&particles_out) < 1200u) { return; }

  let t = frame.time * p_speed();
  let ps = compute_palace_state(t);
  let ps_prev = compute_palace_state(t + LOOP_SEC - 0.018);
  let ps_next = compute_palace_state(t + 0.018);
  let ps_l1 = compute_palace_state(t + 0.15);
  let ps_l2 = compute_palace_state(t + 0.30);

  for (var sub: u32 = 0u; sub < 3u; sub = sub + 1u) {
    let bid = lid.x * 3u + sub; // 0..575
    let p_prev = eval_star_shuttle_pos(bid, t + LOOP_SEC - 0.018, ps_prev);
    let pos    = eval_star_shuttle_pos(bid, t, ps);
    let p_next = eval_star_shuttle_pos(bid, t + 0.018, ps_next);
    let p_l1   = eval_star_shuttle_pos(bid, t + 0.15, ps_l1);
    let p_l2   = eval_star_shuttle_pos(bid, t + 0.30, ps_l2);

    let vel = (p_next - p_prev) / 0.036;
    let speed = length(vel);
    let d0 = normalize(vel + vec3f(0.0, 1e-4, -1e-4));
    let d1 = normalize(p_l1 - pos + d0 * 1e-3);
    let d2 = normalize(p_l2 - p_l1 + d1 * 1e-3);

    // Tip-forward + early turn anticipation!
    let s_dir = normalize(d0 * 0.28 + d1 * 0.44 + d2 * 0.28);
    let turn_vec = (d2 - d0) * clamp(speed, 8.0, 60.0);
    let world_up = select(vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0), abs(s_dir.y) > 0.94);
    let bank_up = normalize(world_up + turn_vec * 0.035);
    let s_right = normalize(cross(bank_up, s_dir) + vec3f(1e-5, 0.0, 0.0));
    let s_flat = normalize(cross(s_dir, s_right));
    let s_right_o = normalize(cross(s_flat, s_dir));

    wg_shuttle_sph[bid] = vec4f(pos, SHUTTLE_REACH);
    let base = 32u + bid * 2u;
    particles_out[base] = Particle(vec4f(pos, SHUTTLE_REACH), vec4f(s_right_o, f32(bid)));
    particles_out[base + 1u] = Particle(vec4f(s_dir, f32(bid / 192u)), vec4f(s_flat, speed));
  }

  workgroupBarrier();

  // 24 tight group bounding spheres (`24 x 24 = 576` shuttles)
  if (lid.x < 24u) {
    let g = lid.x;
    let b0 = g * 24u;
    var c = vec3f(0.0);
    for (var k: u32 = 0u; k < 24u; k = k + 1u) {
      c += wg_shuttle_sph[b0 + k].xyz;
    }
    c /= 24.0;
    var max_r = 0.0;
    for (var k: u32 = 0u; k < 24u; k = k + 1u) {
      let sph = wg_shuttle_sph[b0 + k];
      max_r = max(max_r, length(sph.xyz - c) + sph.w);
    }
    particles_out[g] = Particle(vec4f(c, max_r), vec4f(ARMILLARY_CENTER, t));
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
// Crisp Self-Luminous Star-Shuttle / Jade-Crane SDF + Capsule Ray Culling
// ============================================================================
fn sd_star_shuttle(lp: vec3f, bid: f32) -> HitInfo {
  // Sleek 4.3m crystalline star-shuttle (`lp.y in [-1.65 .. +2.55]`) + swept jade-light wings!
  let u_b = clamp((lp.y + 1.65) / 4.20, 0.0, 1.0);
  let tip = 1.0 - smoothstep(0.58, 1.0, u_b) * 0.98;
  let tail = smoothstep(0.0, 0.22, u_b) * 0.85 + 0.15;
  let w_core = 0.12 * tip * tail + 0.003;
  let t_core = 0.055 * tip * tail + 0.002;
  let d_core = max((abs(lp.x) / w_core + abs(lp.z) / t_core - 1.0) * min(w_core, t_core) * 0.72, abs(lp.y - 0.45) - 2.10);

  // Swept delta spirit-wings (`lp.y in [-0.85 .. +0.65]`, wingspan `±0.52m`)
  let wing_u = clamp((0.65 - lp.y) / 1.50, 0.0, 1.0);
  let wing_span = sin(wing_u * PI) * 0.50 + 0.03;
  let d_wing = max((abs(lp.x) / wing_span + abs(lp.z) / 0.022 - 1.0) * 0.018, abs(lp.y + 0.10) - 0.75);

  let d = min(d_core, d_wing);
  let wing_flag = select(0.0, 0.5, d_wing < d_core);
  return HitInfo(d, 1.0, bid + wing_flag);
}

var<private> g_cand_cnt: u32 = 0u;
var<private> g_cands: array<u32, 24>;
var<private> g_tmin: f32 = 1e6;
var<private> g_tmax: f32 = -1.0;

fn init_shuttle_candidates(ro: vec3f, rd: vec3f) {
  g_cand_cnt = 0u;
  g_tmin = 1e6;
  g_tmax = -1.0;

  for (var g: u32 = 0u; g < 24u; g = g + 1u) {
    let sq = particles_in[g].pos;
    if (sq.w <= 0.0) { continue; }
    let to_sq = sq.xyz - ro;
    let t_sq = dot(to_sq, rd);
    let r_sq = sq.w + 0.4;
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
      let r_sw = reach + 0.3;
      if (t_sw + r_sw < 0.0) { continue; }
      let tc_sw = max(t_sw, 0.0);
      if (dot(to_sw, to_sw) - tc_sw * tc_sw > r_sw * r_sw) { continue; }

      let sw_dir = particles_in[base + 1u].pos.xyz;
      let seg_a = sw0.xyz - sw_dir * 1.75;
      let seg_len = 4.40;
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
      // Capsule radius `0.58m` covers the `±0.52m` swept delta spirit-wings cleanly!
      if (dot(diff, diff) <= 0.58 * 0.58 && g_cand_cnt < 24u) {
        g_cands[g_cand_cnt] = bid;
        g_cand_cnt = g_cand_cnt + 1u;
        g_tmin = min(g_tmin, max(t_sw - reach - 0.35, 0.0));
        g_tmax = max(g_tmax, t_sw + reach + 0.35);
      }
    }
  }
}

fn map_shuttles(p: vec3f) -> HitInfo {
  var best = HitInfo(140.0, 1.0, 0.0);
  for (var i: u32 = 0u; i < g_cand_cnt; i = i + 1u) {
    let bid = g_cands[i];
    let base = 32u + bid * 2u;
    let p0 = particles_in[base];
    let dp = p - p0.pos.xyz;
    let d_ball = length(dp) - p0.pos.w;
    if (d_ball >= best.d) { continue; }
    if (d_ball > 0.55) { best.d = d_ball; continue; }
    let p1 = particles_in[base + 1u];
    let lp = vec3f(dot(dp, p0.vel.xyz), dot(dp, p1.pos.xyz), dot(dp, p1.vel.xyz));
    let h = sd_star_shuttle(lp, p0.vel.w);
    if (h.d < best.d) { best = h; }
  }
  return best;
}

// ============================================================================
// Monumental Xianxia Architecture & 180m Celestial Armillary SDF
// ============================================================================
fn sd_pagoda_tier(p: vec3f, base_w: f32, col_h: f32, roof_w: f32, roof_h: f32) -> HitInfo {
  // Vermilion columned hall body
  let d_hall = sd_box(p - vec3f(0.0, col_h * 0.5, 0.0), vec3f(base_w, col_h * 0.5, base_w * 0.78));
  // Swept concave Chinese upturned pagoda roof (`飞檐`)!
  let rp = p - vec3f(0.0, col_h, 0.0);
  let u_y = clamp(rp.y / roof_h, 0.0, 1.0);
  // Concave curve `pow(1.0 - u_y, 1.45)` + corner upturn flare!
  let r_horiz = max(abs(rp.x), abs(rp.z) * 1.18);
  let corner_upturn = smoothstep(roof_w * 0.55, roof_w * 1.08, length(rp.xz)) * 1.35;
  let w_roof = roof_w * pow(1.0 - clamp((rp.y - corner_upturn) / roof_h, 0.0, 1.0), 1.32) + 0.45;
  let d_roof = max((r_horiz - w_roof) * 0.72, max(-0.25 - rp.y, rp.y - roof_h - corner_upturn));

  if (d_roof < d_hall) {
    return HitInfo(d_roof, 4.0, u_y); // mat 4 = Golden-Glazed Upturned Pagoda Roof
  }
  return HitInfo(d_hall, 3.0, p.y);   // mat 3 = Palace Hall & Warm Lattice Windows
}

fn map_imperial_palace(p: vec3f) -> HitInfo {
  // Grand 3-Tier Imperial Star-Hall (`紫微天阙`, centered at `(0, 0, -58)`, `54m` tall!)
  let q = p - vec3f(0.0, 0.0, -58.0);
  let shell = sd_box(q - vec3f(0.0, 27.0, 0.0), vec3f(30.0, 31.0, 24.0));
  if (shell > 2.5) {
    return HitInfo(shell, 3.0, 0.0);
  }

  // White-jade stepped palace podium (`y in [0 .. 6.5m]`)
  let d_pod1 = sd_box(q - vec3f(0.0, 1.8, 0.0), vec3f(26.0, 1.8, 19.5));
  let d_pod2 = sd_box(q - vec3f(0.0, 4.8, 0.0), vec3f(22.5, 1.5, 16.5));
  let d_stair = sd_box(q - vec3f(0.0, 3.0, 18.0), vec3f(5.2, 3.2, 5.5));
  var best = HitInfo(min(min(d_pod1, d_pod2), d_stair), 2.0, 0.0);

  let t1 = sd_pagoda_tier(q - vec3f(0.0, 6.2, 0.0), 18.5, 9.5, 24.5, 5.8);
  if (t1.d < best.d) { best = t1; }

  let t2 = sd_pagoda_tier(q - vec3f(0.0, 20.2, 0.0), 14.0, 8.2, 19.2, 5.2);
  if (t2.d < best.d) { best = t2; }

  let t3 = sd_pagoda_tier(q - vec3f(0.0, 32.4, 0.0), 9.6, 7.2, 14.2, 4.8);
  if (t3.d < best.d) { best = t3; }

  // Golden Spire Finial (`鎏金宝顶`, `y in [44 .. 53m]`)
  let sp = q - vec3f(0.0, 47.5, 0.0);
  let d_spire = max(length(sp.xz) - mix(1.4, 0.12, clamp((sp.y + 4.0) / 8.5, 0.0, 1.0)), abs(sp.y) - 4.5);
  let d_orb = length(q - vec3f(0.0, 45.2, 0.0)) - 1.55;
  let d_top = min(d_spire, d_orb);
  if (d_top < best.d) {
    best = HitInfo(d_top, 5.0, 2.0);
  }
  return best;
}

fn map_side_pavilions(p: vec3f) -> HitInfo {
  // 4 symmetric floating Jade Watch-Pavilions at `(±48m, 3.5m, ±22m)`
  let sp = vec3f(abs(p.x) - 48.0, p.y - 3.5, abs(p.z + 6.0) - 26.0);
  let shell = sd_box(sp - vec3f(0.0, 10.0, 0.0), vec3f(14.0, 17.0, 14.0));
  if (shell > 2.5) {
    return HitInfo(shell, 2.0, 0.0);
  }
  let r_xz = length(sp.xz);
  let d_isl = max(r_xz - mix(1.5, 10.5, clamp((sp.y + 9.0) / 9.5, 0.0, 1.0)), max(-9.5 - sp.y, sp.y - 0.8));
  var best = HitInfo(d_isl, 2.0, 0.0);
  let pav = sd_pagoda_tier(sp - vec3f(0.0, 0.8, 0.0), 6.2, 6.2, 9.6, 4.2);
  if (pav.d < best.d) { best = pav; }
  return best;
}

fn map_plaza_and_bridge(p: vec3f) -> HitInfo {
  let r_xz = length(p.xz);

  // 1. Central Octagonal Star Terrace (`r <= 40m`, `y <= 2.2m`) + Sky-Bridge (`z in [36 .. 118m]`, `|x| <= 5.8m`)
  let plat_shell = min(
    max(r_xz - 42.0, max(-14.0 - p.y, p.y - 2.6)),
    sd_box(p - vec3f(0.0, 1.5, 76.0), vec3f(7.5, 5.5, 44.0))
  );
  var best = HitInfo(plat_shell, 2.0, 0.0);

  if (plat_shell <= 1.5) {
    let ang = atan2(p.z, p.x);
    let oct_sec = TAU / 8.0;
    let oct_r = r_xz * cos(abs(fract(ang / oct_sec + 0.5) - 0.5) * oct_sec);
    let d_t1 = max(oct_r - 39.5, abs(p.y + 0.4) - 0.8);
    let d_t2 = max(oct_r - 31.0, abs(p.y - 0.6) - 0.45);
    let d_root = max(r_xz - max(2.0, 36.0 * exp(min(p.y + 1.0, 0.0) * 0.10)), max(-13.5 - p.y, p.y + 0.6));

    // Jade Sky-Bridge (`天街玉桥`, `z in [35 .. 115]`, gently arched)
    let bridge_arch = sin(clamp((p.z - 35.0) / 80.0, 0.0, 1.0) * PI) * 1.8;
    let d_bridge = sd_box(p - vec3f(0.0, 0.35 + bridge_arch, 75.0), vec3f(4.8, 0.55, 40.5));
    let d_rail = sd_box(vec3f(abs(p.x) - 4.45, p.y - (1.25 + bridge_arch), p.z - 75.0), vec3f(0.22, 0.52, 39.5));
    best = HitInfo(min(min(d_t1, d_t2), min(d_root, min(d_bridge, d_rail))), 2.0, 0.0);

    // Bridge Palace Lantern Posts every 12m (`z = 44, 56, 68, 80, 92, 104`)
    if (p.z > 39.0 && p.z < 110.0) {
      let z_cell = clamp(floor((p.z - 44.0) / 12.0 + 0.5), 0.0, 5.0) * 12.0 + 44.0;
      let b_arch_c = sin(clamp((z_cell - 35.0) / 80.0, 0.0, 1.0) * PI) * 1.8;
      let lp = vec3f(abs(p.x) - 4.45, p.y - (1.8 + b_arch_c), p.z - z_cell);
      let d_post = max(length(lp.xz) - 0.14, abs(lp.y - 1.3) - 1.3);
      let d_lamp = sd_box(lp - vec3f(0.0, 2.85, 0.0), vec3f(0.34, 0.42, 0.34));
      if (d_post < best.d) { best = HitInfo(d_post, 2.0, 1.0); }
      if (d_lamp < best.d) { best = HitInfo(d_lamp, 6.0, z_cell); } // mat 6 = Beat-Glowing Palace Lantern!
    }
  }

  // 2. 12 Constellation Star-Pillars (`二十八宿星柱` at `r = 37.5m`, single-sector O(1) eval!)
  let pil_shell = max(abs(r_xz - 37.5) - 2.6, max(-0.5 - p.y, p.y - 21.5));
  if (pil_shell > 1.2) {
    if (pil_shell < best.d) { best.d = pil_shell; }
  } else {
    let sec = TAU / 12.0;
    let pid = floor(atan2(p.z, p.x) / sec);
    let a = (pid + 0.5) * sec;
    let bp = rot2_cp(p.xz, -a);
    let q_pil = vec3f(bp.x - 37.5, p.y, bp.y);
    let d_col = max(length(q_pil.xz) - (1.05 - 0.15 * clamp(p.y / 18.0, 0.0, 1.0)), abs(p.y - 9.5) - 9.0);
    let d_cap = length(q_pil - vec3f(0.0, 19.5, 0.0)) - 1.05;
    if (d_col < best.d) { best = HitInfo(d_col, 2.0, 2.0 + pid); }
    if (d_cap < best.d) { best = HitInfo(d_cap, 6.0, 100.0 + pid); }
  }

  return best;
}

fn map_celestial_armillary(p: vec3f, ps: PalaceState) -> HitInfo {
  let rs = ps.ring_scale;
  let dc = p - ARMILLARY_CENTER;
  let r_dc = length(dc);
  let max_ring_r = 78.0 * rs;
  if (r_dc > max_ring_r + 6.0) {
    return HitInfo(r_dc - max_ring_r - 3.5, 5.0, 0.0);
  }

  // Central Spinning Celestial Lodestar (`紫微帝星`)
  var qs = dc;
  let rxz = rot2_cp(qs.xz, 4.0 * OMEGA * ps.u);
  qs = vec3f(rxz.x, qs.y, rxz.y);
  let star_s = (3.4 + 0.65 * ps.beat_env) * rs;
  let d_oct1 = (abs(qs.x) + abs(qs.y) * 0.72 + abs(qs.z)) * 0.58 - star_s;
  let d_oct2 = (abs(qs.x * 0.7 - qs.z * 0.7) + abs(qs.y) * 1.15 + abs(qs.x * 0.7 + qs.z * 0.7)) * 0.58 - star_s * 0.92;
  var best = HitInfo(min(d_oct1, d_oct2), 6.0, 200.0);

  // 3 Colossal Counter-Rotating Golden Armillary Rings (`r = 32m, 52m, 74m` — evaluated unconditionally without hard shell cutoffs!)
  let r0 = 32.0 * rs;
  let r1 = 52.0 * rs;
  let r2 = 74.0 * rs;

  let lp0 = world_to_armillary_ring(p, 0u, ps.u);
  let d0 = max(abs(length(lp0.xz) - r0) - 0.85, abs(lp0.y) - 1.35);
  if (d0 < best.d) { best = HitInfo(d0, 5.0, atan2(lp0.z, lp0.x)); }

  let lp1 = world_to_armillary_ring(p, 1u, ps.u);
  let d1 = max(abs(length(lp1.xz) - r1) - 1.05, abs(lp1.y) - 1.65);
  if (d1 < best.d) { best = HitInfo(d1, 5.0, atan2(lp1.z, lp1.x) + 10.0); }

  let lp2 = world_to_armillary_ring(p, 2u, ps.u);
  let d2 = max(abs(length(lp2.xz) - r2) - 1.25, abs(lp2.y) - 1.95);
  if (d2 < best.d) { best = HitInfo(d2, 5.0, atan2(lp2.z, lp2.x) + 20.0); }

  return best;
}

fn map_distant_peaks(p: vec3f) -> HitInfo {
  let r_xz = length(p.xz);
  let peak_shell = max(max(195.0 - r_xz, r_xz - 285.0), max(-55.0 - p.y, p.y - 140.0));
  if (peak_shell > 4.0) {
    return HitInfo(peak_shell, 7.0, 0.0);
  }
  let sec = TAU / 16.0;
  let pid = floor(atan2(p.z, p.x) / sec + 0.5);
  let wid = pid - floor(pid / 16.0) * 16.0;
  let bp = rot2_cp(p.xz, -pid * sec);
  let ph = hash11(wid * 19.7 + 5.1);
  let peak_top = 72.0 + hash11(wid * 43.3) * 62.0;
  let peak_bot = -42.0;
  let u_y = clamp((p.y - peak_bot) / (peak_top - peak_bot), 0.0, 1.0);
  let waist = sin(pow(u_y, 0.62) * PI);
  let lp = vec2f(bp.x - (215.0 + ph * 45.0), bp.y + (ph - 0.5) * 20.0);
  let rad = (11.0 + ph * 9.0) * waist + 1.0;
  let d_raw = max((length(lp) - rad) * 0.75, abs(p.y - 0.5 * (peak_top + peak_bot)) - 0.5 * (peak_top - peak_bot));
  // Clamp distance to sector boundary plane (`sec * 0.5`) so rays crossing into a neighbor sector with different `ph` never overshoot!
  let seam_d = max(abs(bp.x) * sin(sec * 0.5) - abs(bp.y) * cos(sec * 0.5), 0.0) + 2.5;
  return HitInfo(min(d_raw, seam_d), 7.0, wid);
}

fn map_static_world(p: vec3f, ps: PalaceState) -> HitInfo {
  var best = map_plaza_and_bridge(p);
  let h_pal = map_imperial_palace(p);
  if (h_pal.d < best.d) { best = h_pal; }
  let h_pav = map_side_pavilions(p);
  if (h_pav.d < best.d) { best = h_pav; }
  let h_arm = map_celestial_armillary(p, ps);
  if (h_arm.d < best.d) { best = h_arm; }
  let h_pk = map_distant_peaks(p);
  if (h_pk.d < best.d) { best = h_pk; }
  return best;
}

fn map_scene_ray(p: vec3f, ray_dist: f32, ps: PalaceState) -> HitInfo {
  var best = map_static_world(p, ps);
  if (g_cand_cnt > 0u) {
    if (ray_dist < g_tmin) {
      let d_wait = g_tmin - ray_dist + 0.08;
      if (d_wait < best.d) { best.d = d_wait; }
    } else if (ray_dist <= g_tmax) {
      let hs = map_shuttles(p);
      if (hs.d < best.d) { best = hs; }
    }
  }
  return best;
}

fn calc_shuttle_normal(p: vec3f, dist: f32) -> vec3f {
  let e = clamp(dist * 0.00008, 0.0006, 0.014);
  let k = vec2f(1.0, -1.0);
  return normalize(
    k.xyy * map_shuttles(p + k.xyy * e).d +
    k.yyx * map_shuttles(p + k.yyx * e).d +
    k.yxy * map_shuttles(p + k.yxy * e).d +
    k.xxx * map_shuttles(p + k.xxx * e).d
  );
}

fn calc_world_normal(p: vec3f, ps: PalaceState, dist: f32) -> vec3f {
  let e = clamp(dist * 0.0001, 0.0008, 0.022);
  let k = vec2f(1.0, -1.0);
  return normalize(
    k.xyy * map_static_world(p + k.xyy * e, ps).d +
    k.yyx * map_static_world(p + k.yyx * e, ps).d +
    k.yxy * map_static_world(p + k.yxy * e, ps).d +
    k.xxx * map_static_world(p + k.xxx * e, ps).d
  );
}

// ============================================================================
// Sky, Moonlit Cloud Sea & Multi-Chapter Smooth VR Camera
// ============================================================================
fn eval_palace_sky(ro: vec3f, rd: vec3f, max_dist: f32, ps: PalaceState) -> vec3f {
  let up_t = clamp(rd.y * 0.5 + 0.5, 0.0, 1.0);
  var sky = mix(vec3f(0.038, 0.072, 0.135), vec3f(0.007, 0.014, 0.042), pow(up_t, 0.68));
  sky += vec3f(0.085, 0.145, 0.22) * exp(-abs(rd.y) * 7.0) * 0.65;

  if (rd.y > -0.04) {
    let s_scaled = normalize(rd) * 200.0;
    let s_cell = floor(s_scaled);
    let sh = hash11(s_cell.x * 127.1 + s_cell.y * 311.7 + s_cell.z * 74.7);
    if (sh > 0.962) {
      let sc = vec3f(0.25 + 0.5 * hash11(sh * 41.0), 0.25 + 0.5 * hash11(sh * 73.0), 0.25 + 0.5 * hash11(sh * 97.0));
      let d_st = length(fract(s_scaled) - sc);
      sky += vec3f(0.88, 0.94, 1.0) * exp(-d_st * d_st * 65.0) * 1.25 * smoothstep(-0.02, 0.25, rd.y);
    }
  }

  // Rolling Moonlit Cloud Sea at `y = -9.5m`
  if (rd.y < -0.01) {
    let tc = (-9.5 - ro.y) / rd.y;
    if (tc > 0.0 && tc < min(max_dist, 360.0)) {
      let cp = ro.xz + rd.xz * tc;
      let drift = vec2f(2.0 * OMEGA * ps.u * 11.0, -1.0 * OMEGA * ps.u * 7.0);
      let w1 = sin(cp.x * 0.028 + drift.x * 0.05 + cos(cp.y * 0.025)) * 0.5 + 0.5;
      let w2 = cos(cp.y * 0.058 - drift.y * 0.06 + sin(cp.x * 0.048)) * 0.5 + 0.5;
      let billow = smoothstep(0.20, 0.86, w1 * 0.6 + w2 * 0.4);
      let palace_warm = exp(-length(cp - vec2f(0.0, -10.0)) * 0.014) * (0.45 + 0.4 * ps.beat_env);
      let c_col = mix(vec3f(0.04, 0.075, 0.13), vec3f(0.22, 0.34, 0.46), billow)
        + vec3f(0.75, 0.55, 0.24) * palace_warm * billow;
      sky = mix(sky, c_col, billow * 0.85 * exp(-tc * 0.0045));
    }
  }
  return sky;
}

struct CameraPose {
  pos: vec3f,
  fwd: vec3f,
  right: vec3f,
  up: vec3f,
};

fn compute_palace_camera(ps: PalaceState, is_spherical_vr: bool) -> CameraPose {
  let u = ps.u;

  // 1: 山门远眺 (Outer Jade Sky-Bridge establishing vista)
  let pos1 = vec3f(sin(1.0 * OMEGA * u) * 3.2, 8.5, 96.0 + 4.0 * cos(1.0 * OMEGA * u));
  let tgt1 = vec3f(0.0, 29.0, -24.0);

  // 2: 天街穿行 (Smooth human-pace glide down the lantern-lit Sky-Bridge onto the Star Terrace)
  let walk_s = 0.5 - 0.5 * cos(1.0 * OMEGA * u);
  let z2 = mix(92.0, 18.0, walk_s);
  let arch2 = sin(clamp((z2 - 35.0) / 80.0, 0.0, 1.0) * PI) * 1.8 * step(35.0, z2);
  let pos2 = vec3f(sin(2.0 * OMEGA * u) * 1.4, 4.6 + arch2, z2);
  let tgt2 = vec3f(0.0, 25.0, -45.0);

  // 3: 浑天星枢 (Inside the 180m Golden Armillary Rings — exact 1-revolution periodic orbit closing at u = 60 -> 0!)
  let az3 = 1.0 * OMEGA * u;
  let pos3 = ARMILLARY_CENTER + vec3f(sin(az3) * 38.0, -6.0 + 4.0 * sin(2.0 * OMEGA * u), cos(az3) * 38.0);
  let tgt3 = ARMILLARY_CENTER + vec3f(0.0, 2.0, 0.0);

  // 4: 星宿齐鸣 (On the Star Terrace watching the 12 Constellation Pillars fire beat-synced streams overhead)
  let az4 = 0.45 * sin(1.0 * OMEGA * u);
  let pos4 = vec3f(sin(az4) * 28.0, 6.2, cos(az4) * 28.0 + 6.0);
  let tgt4 = vec3f(0.0, 36.0, -12.0);

  // 5: 云海俯瞰 (High zenith overlook gazing down through the golden Armillary onto the entire palace)
  let az5 = 0.35 * sin(1.0 * OMEGA * u);
  let pos5 = vec3f(sin(az5) * 76.0, 88.0, cos(az5) * 76.0 + 18.0);
  let tgt5 = vec3f(0.0, 26.0, -22.0);

  let cam_pos = pos1 * ps.w_gate + pos2 * ps.w_avenue + pos3 * ps.w_armillary + pos4 * ps.w_chime + pos5 * ps.w_zenith;
  let cam_tgt = tgt1 * ps.w_gate + tgt2 * ps.w_avenue + tgt3 * ps.w_armillary + tgt4 * ps.w_chime + tgt5 * ps.w_zenith;

  let raw_to = cam_tgt - cam_pos;
  let h_dir = normalize(vec3f(raw_to.x, 0.0, raw_to.z) + vec3f(0.0, 0.0, -1e-4));
  var pitch = 0.0;
  if (!is_spherical_vr) {
    pitch = clamp(atan2(raw_to.y, max(length(raw_to.xz), 1.0)), -0.46, 0.44);
  }
  let fwd = normalize(h_dir * cos(pitch) + vec3f(0.0, sin(pitch), 0.0));
  let right = normalize(cross(fwd, vec3f(0.0, 1.0, 0.0)));
  let up = normalize(cross(right, fwd));
  return CameraPose(cam_pos, fwd, right, up);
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
  let ps = compute_palace_state(t);

  let abs_vr = abs(frame.vr180_mode);
  let is_spherical_vr = (abs_vr > 0.5) && (abs_vr < 2.5);
  let cam = compute_palace_camera(ps, is_spherical_vr);

  let fov_boost = select(1.0, 1.38, abs_vr < 0.5);
  let rd = normalize(
    dot(ray.dir, frame.rightward) * fov_boost * cam.right +
    dot(ray.dir, frame.upward) * fov_boost * cam.up +
    dot(ray.dir, frame.forward) * cam.fwd
  );

  var ro = cam.pos;
  if (abs_vr > 0.5) {
    let eye_center = frame.camera_position - frame.cone_back_scale * frame.look_distance * frame.forward;
    let ed = ray.origin - eye_center;
    ro += (dot(ed, frame.rightward) * cam.right + dot(ed, frame.upward) * cam.up + dot(ed, frame.forward) * cam.fwd) * 0.0036;
  }

  init_shuttle_candidates(ro, rd);

  var dist = 0.10;
  var hit = false;
  var info = HitInfo(0.0, 0.0, 0.0);

  for (var i = 0; i < 128; i++) {
    let p = ro + rd * dist;
    info = map_scene_ray(p, dist, ps);
    let eps = clamp(dist * 0.00006, 0.0006, 0.018);
    if (info.d < eps) { hit = true; break; }
    if (dist > 380.0) { break; }
    dist += info.d * 0.88;
  }

  var col = eval_palace_sky(ro, rd, select(380.0, dist, hit), ps) + particles * 0.0;

  if (hit) {
    let p = ro + rd * dist;
    let is_sh = info.mat < 1.5;
    let n = select(calc_world_normal(p, ps, dist), calc_shuttle_normal(p, dist), is_sh);
    let v_dir = normalize(cam.pos - p);
    let fres = pow(1.0 - max(dot(n, v_dir), 0.0), 2.5);
    let l_moon = normalize(vec3f(0.38, 0.76, 0.52));
    let h_vec = normalize(l_moon + v_dir);
    let diff = 0.30 + 0.70 * max(dot(n, l_moon), 0.0);

    if (info.mat < 1.5) {
      // Crisp Self-Luminous Star-Shuttle / Jade Crane (zero blurry halo!)
      let bid = u32(floor(info.aux + 1e-4));
      let is_wing = fract(info.aux) > 0.25;
      let clan = (bid / 12u) % 3u;
      var hue = vec3f(1.18, 0.86, 0.26); // Solar Gold
      if (clan == 1u) { hue = vec3f(0.20, 1.08, 1.02); } // Jade Cyan
      else if (clan == 2u) { hue = vec3f(0.45, 0.90, 1.25); } // Celestial Ice-Blue
      let wing_tint = select(hue, mix(hue, vec3f(1.0, 0.96, 0.85), 0.45), is_wing);
      let beat_boost = 1.0 + 0.25 * ps.beat_env;
      col = (wing_tint * (0.78 + 0.35 * fres) + vec3f(0.22)) * p_star_glow() * beat_boost;
    } else if (info.mat < 2.5) {
      // Carved White-Jade Terrace, Balustrades & Beat-Rippling Golden Star-Inlays
      let tile = 0.94 + 0.06 * cos(p.x * 1.4) * cos(p.z * 1.4);
      var jade = vec3f(0.24, 0.31, 0.35) * tile * diff + vec3f(0.45, 0.58, 0.65) * pow(max(dot(n, h_vec), 0.0), 28.0) * 0.28;
      let r_p = length(p.xz);
      let a_p = atan2(p.z, p.x);
      let ring_inlay = smoothstep(0.18, 0.04, abs(r_p - 12.0)) + smoothstep(0.20, 0.04, abs(r_p - 24.0)) + smoothstep(0.22, 0.05, abs(r_p - 35.5));
      let spoke_inlay = smoothstep(0.03, 0.007, abs(sin(a_p * 12.0))) * step(12.0, r_p) * step(r_p, 35.6);
      let wave_ring = exp(-abs(r_p - ps.beat_wave_r) * 0.35) * p_beat_pulse();
      let inlay = clamp(ring_inlay + spoke_inlay * 0.7, 0.0, 1.0) * step(0.1, p.y) * step(p.y, 2.2);
      jade += vec3f(1.18, 0.84, 0.26) * inlay * (0.55 + 0.85 * wave_ring) * p_star_glow();
      col = jade;
    } else if (info.mat < 3.5) {
      // Palace Vermilion Columns & Warm Lantern-Lit Lattice Windows
      let win_x = smoothstep(0.15, 0.25, abs(fract(p.x * 0.35) - 0.5));
      let win_y = smoothstep(0.18, 0.28, abs(fract(p.y * 0.42) - 0.5));
      let is_window = (1.0 - win_x) * (1.0 - win_y);
      let wall = vec3f(0.34, 0.09, 0.08) * diff;
      let warm_lit = vec3f(1.22, 0.78, 0.28) * (0.85 + 0.30 * ps.beat_env) * p_star_glow();
      col = mix(wall, warm_lit, is_window * 0.78);
    } else if (info.mat < 4.5) {
      // Golden-Glazed Upturned Pagoda Roof Tiles (`琉璃金瓦`)
      let ridge = 0.88 + 0.12 * cos(p.x * 3.2);
      let spec = pow(max(dot(n, h_vec), 0.0), 36.0);
      col = vec3f(0.56, 0.38, 0.11) * ridge * diff + vec3f(1.15, 0.88, 0.35) * (spec * 0.55 + fres * 0.25);
    } else if (info.mat < 5.5) {
      // 180m Celestial Golden Armillary Rings with Engraved Star-Degree Marks!
      let deg_tick = smoothstep(0.04, 0.01, abs(sin(info.aux * 36.0)));
      let spec = pow(max(dot(n, h_vec), 0.0), 44.0);
      let gold_body = vec3f(0.68, 0.50, 0.16) * diff + vec3f(1.25, 0.98, 0.45) * spec * 0.65;
      let star_rune = vec3f(0.30, 1.15, 1.12) * deg_tick * (0.65 + 0.55 * ps.beat_env) * p_star_glow();
      col = gold_body + star_rune;
    } else if (info.mat < 6.5) {
      // Beat-Pulsing Palace Lanterns, Star-Pillar Caps & Zenith Celestial Lodestar!
      let is_lodestar = info.aux > 180.0;
      let base_emit = select(vec3f(1.22, 0.78, 0.25), vec3f(1.25, 0.96, 0.42), is_lodestar);
      let pulse = 1.0 + 0.45 * ps.beat_env;
      col = (base_emit * (0.85 + 0.35 * fres) + vec3f(0.18)) * p_star_glow() * pulse;
    } else {
      // Distant Mist-Wrapped Immortal Peaks
      col = vec3f(0.06, 0.11, 0.17) * diff;
    }

    let fog_t = 1.0 - exp(-max(dist - 30.0, 0.0) * 0.0042);
    col = mix(col, eval_palace_sky(ro, rd, 380.0, ps), clamp(fog_t, 0.0, 0.88));
  }

  return vec4f(aces_tonemap(max(col, vec3f(0.0)) * 1.04), 1.0);
}
