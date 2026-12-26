// Demo: O'Neill Ringworld Orbital Shipyard & Deep-Space Fleet VR (星环船坞 · 奥尼尔深空巨构 VR)
// Category: ORIG-180 (290m-Diameter Rotating O'Neill Megastructure + Spinal Capital Drydock + 576 Autonomous Fleet Craft)
//
// Interactive 6-Chapter Switcher (`p_tactic()`, clickable in bottom bar or keys `0`..`5`):
//   0 = 【自动航行】 60s seamless orbital tour across the rotating cylinder, spinal drydock & polar planet aperture
//   1 = 【巨构全貌】 Wide vista inside the 290m cylinder rim looking up at the 360° curved city-dock overhead
//   2 = 【主轴航道】 Cruising alongside bi-directional zero-G orbital shuttle highways
//   3 = 【环形泊位】 Close-up orbital gantry rings & helical drone swarms constructing the 160m Capital Explorer
//   4 = 【跃迁编队】 Beat-synchronized Mass-Driver Fleet Launch down the twin accelerator rails
//   5 = 【行星视窗】 At the open polar megastructure aperture gazing out at the giant ringed gas planet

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
const CRAFT_REACH: f32 = 2.85;
const CYL_RADIUS: f32 = 138.0;
const CYL_HALF_Z: f32 = 250.0;

struct DockState {
  u: f32,
  mode_idx: i32,
  w_vista: f32,
  w_highway: f32,
  w_berth: f32,
  w_launch: f32,
  w_planet: f32,
  beat_env: f32,
  rail_wave_z: f32,
  cyl_rot: f32,
};

struct HitInfo {
  d: f32,
  mat: f32,
  aux: f32,
};

fn rot2_od(p: vec2f, a: f32) -> vec2f {
  let c = cos(a);
  let s = sin(a);
  return vec2f(c * p.x - s * p.y, s * p.x + c * p.y);
}

fn smoother01(x: f32) -> f32 {
  let u = clamp(x, 0.0, 1.0);
  return u * u * u * (u * (u * 6.0 - 15.0) + 10.0);
}

fn compute_dock_state(t_raw: f32) -> DockState {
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
    let b23 = smoother01((u - 22.5) / 3.0);
    let b34 = smoother01((u - 34.5) / 3.0);
    let b45 = smoother01((u - 46.5) / 3.0);
    let b51 = smoother01((u - 56.5) / 3.5);
    w1 = (1.0 - b12) + b51;
    w2 = b12 * (1.0 - b23);
    w3 = b23 * (1.0 - b34);
    w4 = b34 * (1.0 - b45);
    w5 = b45 * (1.0 - b51);
  }

  // 30 synchronized orbital beacon / mass-driver pulses per 60s (`1 beat every 2.0s`)
  let beat_ph = fract((30.0 * OMEGA * u) / TAU);
  let beat_env = exp(-beat_ph * 5.0) * smoothstep(0.0, 0.04, beat_ph) * p_beat_pulse();
  let rail_wave_z = mix(180.0, -240.0, beat_ph);
  // Exact integer rotation closure over 60s when `spin_rate == 1.0` (1 full 60-deg sector = `TAU / 6` per 60s!)
  let cyl_rot = (OMEGA * u) * 0.5 * round(max(p_spin_rate(), 0.0) * 2.0);

  return DockState(u, mode_idx, w1, w2, w3, w4, w5, beat_env, rail_wave_z, cyl_rot);
}

// ============================================================================
// 576 Crisp Autonomous Orbital Spacecraft & Engineering Drones (`compute_main`)
// ============================================================================
fn eval_fleet_craft_pos(bid: u32, t: f32) -> vec3f {
  let u = fract(max(t, 0.0) / LOOP_SEC) * LOOP_SEC;

  if (bid < 240u) {
    // Cohort A (240 craft): Bi-Directional Multi-Lane Orbital Transit Highways (`r = 48m .. 92m`)!
    // 12 lanes (6 inbound toward `-Z`, 6 outbound toward `+Z`) with smooth sinusoidal lane-weave banking!
    let lane = bid % 12u;
    let slot = bid / 12u; // 0..19 along the 460m closed oval highway loop
    let fl = f32(lane);
    let fs = f32(slot);
    let is_outbound = (lane % 2u) == 0u;
    let r_lane = 50.0 + f32(lane / 2u) * 8.2;
    let az_base = fl * (TAU / 12.0) + 0.25;

    // Closed 3D elongated racetrack loop (`z in [-215 .. +215]`) so every vessel smoothly turns around at the end-caps!
    let ph = fract((3.0 * OMEGA * u) / TAU + fs / 20.0 + fl * 0.07);
    let ang = select(-ph * TAU, ph * TAU, is_outbound);
    let z_pos = 205.0 * sin(ang);
    // Widen radius slightly on turnaround arcs (`cos(ang)`) and weave gently in azimuth!
    let az = az_base + 0.24 * cos(ang) + 0.06 * sin(ang * 3.0 + fl);
    let rad = r_lane + 12.0 * pow(abs(cos(ang)), 2.0);
    return vec3f(cos(az) * rad, sin(az) * rad, z_pos);
  }

  if (bid < 432u) {
    // Cohort B (192 craft): Helical Engineering Drone Swarms orbiting the Central 140m Capital Ship Drydock (`r = 18m .. 36m`)!
    let did = bid - 240u;     // 0..191
    let ring_grp = did % 6u;  // 0..5
    let rank32 = did / 6u;    // 0..31
    let fg = f32(ring_grp);
    let fr = f32(rank32);

    let orb = (5.0 - f32(ring_grp % 3u)) * select(-1.0, 1.0, (ring_grp % 2u) == 0u) * OMEGA * u + fr * (TAU / 32.0);
    let r_helix = 21.0 + fg * 3.2 + 2.4 * sin(orb * 3.0 + fg);
    let z_helix = -68.0 + fg * 27.0 + 18.0 * cos(orb * 2.0 + fr * 0.2);
    return vec3f(cos(orb) * r_helix, sin(orb) * r_helix, z_helix);
  }

  // Cohort C (144 craft): Twin Mass-Driver Hyper-Transit Launch Squadrons (`z: +160m -> -260m` high-speed launch + outer return!)
  let lid_c = bid - 432u;     // 0..143
  let wave = lid_c / 12u;     // 0..11 (12 waves of 12 delta-interceptors!)
  let wing_slot = lid_c % 12u; // 0..11
  let fw = f32(wave);
  let fk = f32(wing_slot);

  // 10 launch cycles per 60s (`6.0s` per cycle), staggered across the 12 waves (`0.5s` between squadron launches!)
  let ph = fract((10.0 * OMEGA * u) / TAU + fw / 12.0 - fk * 0.004);
  let side_sign = select(-1.0, 1.0, wing_slot >= 6u);
  let echelon = f32(wing_slot % 6u); // 0..5 V-echelon wingmen!
  let rail_x = side_sign * (13.5 + echelon * 1.45);
  let rail_y = -11.5 - echelon * 0.65;

  if (ph < 0.36) {
    // High-acceleration Mass-Driver Launch straight toward the open polar planet aperture (`z: +145 -> -255`)!
    let s = ph / 0.36;
    let acc_s = 0.16 * s + 0.84 * s * s;
    return vec3f(rail_x, rail_y, mix(145.0, -255.0, acc_s));
  } else {
    // Wide sweeping outer-cylinder banking return (`r ~ 84m`) back to the aft staging breech (`z = +145`)!
    let s = (ph - 0.36) / 0.64;
    let flare = sin(s * PI);
    let ret_x = mix(rail_x, side_sign * (76.0 + echelon * 2.5), flare);
    let ret_y = mix(rail_y, 24.0 + echelon * 3.0, flare);
    let ret_z = mix(-255.0, 145.0, 0.5 - 0.5 * cos(s * PI));
    return vec3f(ret_x, ret_y, ret_z);
  }
}

@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_out)) { return; }
  particles_out[idx] = Particle(vec4f(0.0, 0.0, 0.0, -1.0), vec4f(0.0, 0.0, 0.0, -999.0));
}

var<workgroup> wg_craft_sph: array<vec4f, 576>;

@compute @workgroup_size(192)
fn compute_main(
  @builtin(workgroup_id) wid: vec3u,
  @builtin(local_invocation_id) lid: vec3u
) {
  if (wid.x > 0u || arrayLength(&particles_out) < 1200u) { return; }

  let t = frame.time * p_speed();
  for (var sub: u32 = 0u; sub < 3u; sub = sub + 1u) {
    let bid = lid.x * 3u + sub;
    let p_prev = eval_fleet_craft_pos(bid, t + LOOP_SEC - 0.018);
    let pos    = eval_fleet_craft_pos(bid, t);
    let p_next = eval_fleet_craft_pos(bid, t + 0.018);
    let p_l1   = eval_fleet_craft_pos(bid, t + 0.14);
    let p_l2   = eval_fleet_craft_pos(bid, t + 0.28);

    let vel = (p_next - p_prev) / 0.036;
    let speed = length(vel);
    let d0 = normalize(vel + vec3f(0.0, 1e-4, -1e-4));
    let d1 = normalize(p_l1 - pos + d0 * 1e-3);
    let d2 = normalize(p_l2 - p_l1 + d1 * 1e-3);

    // Nose ALWAYS points along forward flight vector + early turn anticipation!
    let s_dir = normalize(d0 * 0.28 + d1 * 0.44 + d2 * 0.28);
    let turn_vec = (d2 - d0) * clamp(speed, 8.0, 80.0);
    // Radial "up" inside O'Neill cylinder points inward toward central zero-G axis `(0, 0, z)`!
    let radial_in = normalize(vec3f(-pos.x, -pos.y, 0.0) + vec3f(0.0, 1.0, 0.0) * 1e-3);
    let ref_up = select(radial_in, vec3f(0.0, 1.0, 0.0), abs(dot(radial_in, s_dir)) > 0.92);
    let bank_up = normalize(ref_up + turn_vec * 0.032);
    let s_right = normalize(cross(bank_up, s_dir) + vec3f(1e-5, 0.0, 0.0));
    let s_flat = normalize(cross(s_dir, s_right));
    let s_right_o = normalize(cross(s_flat, s_dir));

    wg_craft_sph[bid] = vec4f(pos, CRAFT_REACH);
    let base = 32u + bid * 2u;
    particles_out[base] = Particle(vec4f(pos, CRAFT_REACH), vec4f(s_right_o, f32(bid)));
    particles_out[base + 1u] = Particle(vec4f(s_dir, f32(bid / 192u)), vec4f(s_flat, speed));
  }

  workgroupBarrier();

  if (lid.x < 24u) {
    let g = lid.x;
    let b0 = g * 24u;
    var c = vec3f(0.0);
    for (var k: u32 = 0u; k < 24u; k = k + 1u) {
      c += wg_craft_sph[b0 + k].xyz;
    }
    c /= 24.0;
    var max_r = 0.0;
    for (var k: u32 = 0u; k < 24u; k = k + 1u) {
      let sph = wg_craft_sph[b0 + k];
      max_r = max(max_r, length(sph.xyz - c) + sph.w);
    }
    particles_out[g] = Particle(vec4f(c, max_r), vec4f(0.0, 0.0, 0.0, t));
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
// Crisp Hard-Edged Sci-Fi Delta Corvette SDF + Capsule Ray Pre-Filter
// ============================================================================
fn sd_delta_corvette(lp: vec3f, bid: f32) -> HitInfo {
  // 4.6m sleek angular sci-fi delta spacecraft (`lp.y in [-1.80 .. +2.75]`):
  //   - Crisp self-luminous cockpit & ventral light-strips + bright ion-drive nozzle at tail (`lp.y < -1.45`)!
  let u_y = clamp((lp.y + 1.80) / 4.55, 0.0, 1.0);
  let nose_taper = 1.0 - smoothstep(0.45, 1.0, u_y) * 0.96;
  let wing_w = mix(0.62, 0.04, pow(u_y, 0.82)) * smoothstep(0.0, 0.08, u_y) + 0.02;
  let hull_t = (0.14 * nose_taper + 0.015) * (1.0 - 0.65 * clamp(abs(lp.x) / max(wing_w, 0.05), 0.0, 1.0));
  let d_hull = max((abs(lp.x) / wing_w + abs(lp.z) / max(hull_t, 0.018) - 1.0) * min(wing_w, max(hull_t, 0.018)) * 0.72, abs(lp.y - 0.48) - 2.28);

  // Twin Ion-Thruster Nozzles at aft (`lp.y in [-1.92 .. -1.62]`)
  let tp = vec3f(abs(lp.x) - 0.19, lp.y + 1.78, lp.z);
  let d_thruster = max(length(tp.xz) - 0.085, abs(tp.y) - 0.16);
  if (d_thruster < d_hull) {
    return HitInfo(d_thruster, 2.0, bid); // mat 2 = Blazing Cyan/Amber Ion Thruster!
  }
  let edge_u = clamp(abs(lp.x) / max(wing_w, 1e-3), 0.0, 0.95);
  return HitInfo(d_hull, 1.0, bid + edge_u * 0.9);
}

var<private> g_cand_cnt: u32 = 0u;
var<private> g_cands: array<u32, 24>;
var<private> g_tmin: f32 = 1e6;
var<private> g_tmax: f32 = -1.0;

fn init_craft_candidates(ro: vec3f, rd: vec3f) {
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
      let r_sw = reach + 0.35;
      if (t_sw + r_sw < 0.0) { continue; }
      let tc_sw = max(t_sw, 0.0);
      if (dot(to_sw, to_sw) - tc_sw * tc_sw > r_sw * r_sw) { continue; }

      let sw_dir = particles_in[base + 1u].pos.xyz;
      let seg_a = sw0.xyz - sw_dir * 1.98;
      let seg_len = 4.80;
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
      if (dot(diff, diff) <= 0.68 * 0.68 && g_cand_cnt < 24u) {
        g_cands[g_cand_cnt] = bid;
        g_cand_cnt = g_cand_cnt + 1u;
        g_tmin = min(g_tmin, max(t_sw - reach - 0.4, 0.0));
        g_tmax = max(g_tmax, t_sw + reach + 0.4);
      }
    }
  }
}

fn map_fleet(p: vec3f) -> HitInfo {
  var best = HitInfo(160.0, 1.0, 0.0);
  for (var i: u32 = 0u; i < g_cand_cnt; i = i + 1u) {
    let bid = g_cands[i];
    let base = 32u + bid * 2u;
    let p0 = particles_in[base];
    let dp = p - p0.pos.xyz;
    let d_ball = length(dp) - p0.pos.w;
    if (d_ball >= best.d) { continue; }
    if (d_ball > 0.65) { best.d = d_ball; continue; }
    let p1 = particles_in[base + 1u];
    let lp = vec3f(dot(dp, p0.vel.xyz), dot(dp, p1.pos.xyz), dot(dp, p1.vel.xyz));
    let h = sd_delta_corvette(lp, p0.vel.w);
    if (h.d < best.d) { best = h; }
  }
  return best;
}

// ============================================================================
// 290m-Diameter Rotating O'Neill Cylinder & Central Spinal Capital Drydock SDF
// ============================================================================
fn map_oneill_cylinder(p: vec3f, ds: DockState) -> HitInfo {
  let r_xy = length(p.xy);
  // Outer cylinder shell sits at `r_xy in [120 .. 148]`, `|z| <= 250m`
  let shell_d = max(120.0 - r_xy, abs(p.z) - CYL_HALF_Z);
  if (shell_d > 3.0) {
    return HitInfo(shell_d, 3.0, 0.0);
  }

  let q_xy = rot2_od(p.xy, -ds.cyl_rot);
  let ang = atan2(q_xy.y, q_xy.x);

  // 6 Rotating City/Docking Sectors separated by narrow Starlight Viewport Slits!
  let sec6 = cos(ang * 6.0);
  // Base cylinder inner wall (`r = 138m`, thickness `5m`) with open polar portals at `z = ±250m`!
  let d_wall = max(abs(r_xy - CYL_RADIUS) - 4.0, abs(p.z) - CYL_HALF_Z);

  // Tiered Habitat & Hangar Megablocks protruding inward (`up to 12.5m` tall!) on the 6 land sectors (`sec6 > -0.35`)
  let sec_a = TAU / 48.0;
  let u_a = (ang + PI) / sec_a;
  let u_z = (p.z + 250.0) / 16.0;
  let cell_a = floor(u_a);
  let cell_z = floor(u_z);
  let bh = hash11(cell_a * 37.1 + cell_z * 13.7);
  let land_mask = smoothstep(-0.45, -0.10, sec6);
  let bldg_h = (3.0 + 9.5 * bh * bh) * land_mask;
  let d_city_cell = max(CYL_RADIUS - bldg_h - r_xy, abs(p.z) - (CYL_HALF_Z - 12.0));
  // Conservative distance bound to angular & longitudinal cell seams so taller neighboring buildings are never skipped!
  let frac_a = fract(u_a);
  let frac_z = fract(u_z);
  let d_seam_a = min(frac_a, 1.0 - frac_a) * sec_a * r_xy;
  let d_seam_z = min(frac_z, 1.0 - frac_z) * 16.0;
  let d_neighbor_cap = max(CYL_RADIUS - 12.5 - r_xy, min(d_seam_a, d_seam_z) + 0.25);
  let d_city = min(d_city_cell, d_neighbor_cap);

  // Massive Circumferential Structural Ring-Ribs every `50m` along `Z` (`r in [126 .. 142]`)!
  let z_rib = abs(fract((p.z + 25.0) / 50.0) - 0.5) * 50.0;
  let d_rib = max(max(126.5 - r_xy, r_xy - 142.0), max(z_rib - 2.4, abs(p.z) - CYL_HALF_Z));

  var best = HitInfo(min(d_wall, d_city), 3.0, bh + land_mask * 2.0);
  if (d_rib < best.d) {
    best = HitInfo(d_rib, 4.0, z_rib);
  }
  return best;
}

fn map_spinal_drydock(p: vec3f, ds: DockState) -> HitInfo {
  let r_xy = length(p.xy);
  // Bounding cylinder `r_xy <= 46m`, `|z| <= 210m`
  let spine_shell = max(r_xy - 46.0, abs(p.z) - 210.0);
  if (spine_shell > 2.5) {
    return HitInfo(spine_shell, 4.0, 0.0);
  }

  // 1. Central 144m Capital Explorer Vessel under construction (`z in [-72 .. +72]`, `r <= 11m` — continuous SDF without hard cutoffs!)
  let u_ship = clamp((72.0 - p.z) / 144.0, 0.0, 1.0);
  let bow_taper = 1.0 - smoothstep(0.58, 1.0, u_ship) * 0.88;
  let w_ship = (9.2 * bow_taper + 0.9) * (0.85 + 0.15 * smoothstep(34.0, 24.0, abs(p.z)));
  let h_ship = 4.8 * bow_taper + 0.6;
  let d_ship_hull = max((abs(p.x) / w_ship + abs(p.y) / h_ship - 1.0) * min(w_ship, h_ship) * 0.72, abs(p.z) - 72.0);
  let d_bridge_tower = sd_box(p - vec3f(0.0, 6.2, 24.0), vec3f(2.8, 2.6, 11.0));
  let d_ship = min(d_ship_hull, d_bridge_tower);
  let d_drive = max(abs(r_xy - 5.4) - 1.35, abs(p.z - 72.5) - 2.2);

  var best = HitInfo(d_ship, 5.0, u_ship);
  if (d_drive < best.d) { best = HitInfo(d_drive, 6.0, 10.0); }

  // 2. 4 Counter-Rotating Orbital Gantry Cradles (`z = -54, -18, +18, +54`, `r = 30m .. 35.5m`, cell-seam clamped!)
  let g_idx = clamp(floor((p.z + 72.0) / 36.0), 0.0, 3.0);
  let gz = -54.0 + g_idx * 36.0;
  let g_rad = 30.0 + (g_idx % 2.0) * 5.5;
  let d_gantry_raw = max(abs(r_xy - g_rad) - 1.35, abs(p.z - gz) - 1.85);
  let d_gantry_seam = max(18.0 - abs(p.z - gz), 0.0) + 2.0;
  if (d_gantry_raw < best.d) {
    let g_spin = select(-1.0, 1.0, (i32(g_idx) % 2) == 0) * 2.0 * OMEGA * ds.u;
    let ga = atan2(p.y, p.x) + g_spin;
    best = HitInfo(min(d_gantry_raw, d_gantry_seam), 4.0, 10.0 + ga);
  } else {
    best.d = min(best.d, max(d_gantry_seam, abs(r_xy - 32.75) - 6.0));
  }

  // 3. Twin Mass-Driver Accelerator Rails (`x = ±17.5m, y = -13.0m, z in [-205 .. +165]`)
  let rp = vec3f(abs(p.x) - 17.5, p.y + 13.0, p.z + 20.0);
  let d_rail = sd_box(rp, vec3f(0.95, 0.85, 185.0));
  if (d_rail < best.d) {
    best = HitInfo(d_rail, 6.0, p.z); // Beat-wave pulsing accelerator rail!
  }

  return best;
}

fn map_static_megastructure(p: vec3f, ds: DockState) -> HitInfo {
  var best = map_oneill_cylinder(p, ds);
  let hd = map_spinal_drydock(p, ds);
  if (hd.d < best.d) { best = hd; }
  return best;
}

fn map_scene_ray(p: vec3f, ray_dist: f32, ds: DockState) -> HitInfo {
  var best = map_static_megastructure(p, ds);
  if (g_cand_cnt > 0u) {
    if (ray_dist < g_tmin) {
      let d_wait = g_tmin - ray_dist + 0.08;
      if (d_wait < best.d) { best.d = d_wait; }
    } else if (ray_dist <= g_tmax) {
      let hf = map_fleet(p);
      if (hf.d < best.d) { best = hf; }
    }
  }
  return best;
}

fn calc_craft_normal(p: vec3f, dist: f32) -> vec3f {
  let e = clamp(dist * 0.00008, 0.0006, 0.015);
  let k = vec2f(1.0, -1.0);
  return normalize(
    k.xyy * map_fleet(p + k.xyy * e).d +
    k.yyx * map_fleet(p + k.yyx * e).d +
    k.yxy * map_fleet(p + k.yxy * e).d +
    k.xxx * map_fleet(p + k.xxx * e).d
  );
}

fn calc_mega_normal(p: vec3f, ds: DockState, dist: f32) -> vec3f {
  let e = clamp(dist * 0.00012, 0.001, 0.03);
  let k = vec2f(1.0, -1.0);
  return normalize(
    k.xyy * map_static_megastructure(p + k.xyy * e, ds).d +
    k.yyx * map_static_megastructure(p + k.yyx * e, ds).d +
    k.yxy * map_static_megastructure(p + k.yxy * e, ds).d +
    k.xxx * map_static_megastructure(p + k.xxx * e, ds).d
  );
}

// ============================================================================
// Deep Space Starfield & Giant Ringed Exoplanet Outside the Polar Aperture (`-Z`)
// ============================================================================
fn eval_deep_space_and_planet(ro: vec3f, rd: vec3f, ds: DockState) -> vec3f {
  var space = mix(vec3f(0.005, 0.009, 0.022), vec3f(0.014, 0.028, 0.055), exp(-abs(rd.y + 0.15) * 4.5));

  // Pinpoint stars
  let s_scaled = rd * 220.0;
  let s_cell = floor(s_scaled);
  let sh = hash11(s_cell.x * 127.1 + s_cell.y * 311.7 + s_cell.z * 74.7);
  if (sh > 0.958) {
    let sc = vec3f(0.25 + 0.5 * hash11(sh * 37.0), 0.25 + 0.5 * hash11(sh * 67.0), 0.25 + 0.5 * hash11(sh * 97.0));
    let d_st = length(fract(s_scaled) - sc);
    space += mix(vec3f(0.75, 0.88, 1.0), vec3f(1.0, 0.86, 0.68), hash11(sh * 19.0)) * exp(-d_st * d_st * 70.0) * 1.35;
  }

  // Colossal Ringed Gas-Giant Planet centered along `planet_c` beyond the `-Z` polar aperture!
  let planet_c = ro + vec3f(-165.0, 68.0, -760.0);
  let planet_r = 165.0;
  let l_sun = normalize(vec3f(0.68, 0.45, 0.58));

  let oc = ro - planet_c;
  let b = dot(oc, rd);
  let c = dot(oc, oc) - planet_r * planet_r;
  let disc = b * b - c;
  var t_planet = 1e9;

  if (disc > 0.0) {
    let tp = -b - sqrt(disc);
    if (tp > 0.0) {
      t_planet = tp;
      let hp = ro + rd * tp;
      let np = normalize(hp - planet_c);
      let lat = np.y * 14.0 + 0.6 * sin(np.x * 8.0 + ds.u * OMEGA);
      let bands = 0.5 + 0.5 * sin(lat * 2.4 + cos(lat * 1.3));
      let base_gas = mix(vec3f(0.24, 0.34, 0.52), vec3f(0.78, 0.62, 0.44), bands);
      let ndl = clamp(dot(np, l_sun), 0.0, 1.0);
      let atmo = pow(1.0 - max(dot(np, -rd), 0.0), 3.2);
      space = base_gas * (0.04 + 0.96 * pow(ndl, 0.85)) + vec3f(0.32, 0.65, 0.98) * atmo * (0.25 + 0.75 * ndl);
    }
  }

  // Planetary Rings Plane (`normal = normalize(vec3f(0.22, 0.88, 0.42))`)
  let ring_n = normalize(vec3f(0.24, 0.86, 0.45));
  let denom_r = dot(rd, ring_n);
  if (abs(denom_r) > 1e-4) {
    let tr = dot(planet_c - ro, ring_n) / denom_r;
    if (tr > 0.0 && tr < t_planet) {
      let rp = (ro + rd * tr) - planet_c;
      let rr = length(rp);
      if (rr > planet_r * 1.24 && rr < planet_r * 2.28) {
        let u_ring = (rr - planet_r * 1.24) / (planet_r * 1.04);
        let cassini = smoothstep(0.03, 0.08, abs(u_ring - 0.56));
        let fine_rings = 0.65 + 0.35 * sin(u_ring * 95.0) * cos(u_ring * 31.0);
        // Planet shadow across the backside of the rings!
        let sh_proj = rp - l_sun * dot(rp, l_sun);
        let in_shadow = select(1.0, 0.12, dot(rp, l_sun) < 0.0 && length(sh_proj) < planet_r * 0.98);
        let ring_alpha = (0.72 * fine_rings * cassini) * smoothstep(0.0, 0.06, u_ring) * (1.0 - smoothstep(0.92, 1.0, u_ring));
        let ring_col = mix(vec3f(0.45, 0.52, 0.62), vec3f(0.85, 0.76, 0.58), fine_rings) * in_shadow;
        space = mix(space, ring_col, ring_alpha);
      }
    }
  }

  return space;
}

struct CameraPose {
  pos: vec3f,
  fwd: vec3f,
  right: vec3f,
  up: vec3f,
};

fn compute_dock_camera(ds: DockState, is_spherical_vr: bool) -> CameraPose {
  let u = ds.u;

  // 1: 巨构全貌 (Grand vista from lower-right cylinder terrace gazing across the 290m interior & spinal drydock)
  let az1 = -0.68 + 0.12 * sin(1.0 * OMEGA * u);
  let pos1 = vec3f(cos(az1) * 96.0, sin(az1) * 96.0, 148.0 + 12.0 * cos(1.0 * OMEGA * u));
  let tgt1 = vec3f(-12.0, 14.0, -45.0);

  // 2: 主轴航道 (Cruising right alongside the bi-directional orbital shuttle highway!)
  let pos2 = vec3f(46.0 + 4.0 * sin(2.0 * OMEGA * u), -18.0 + 4.0 * cos(1.0 * OMEGA * u), mix(135.0, -95.0, 0.5 - 0.5 * cos(1.0 * OMEGA * u)));
  let tgt2 = vec3f(12.0, 4.0, pos2.z - 85.0);

  // 3: 环形泊位 (Close-up inspection of the rotating gantry cradles & 144m Capital Explorer — exact 60s closed orbit!)
  let az3 = 1.0 * OMEGA * u + 0.4;
  let pos3 = vec3f(cos(az3) * 44.0, sin(az3) * 28.0 + 8.0, 42.0 + 22.0 * cos(1.0 * OMEGA * u));
  let tgt3 = vec3f(0.0, 0.0, -12.0);

  // 4: 跃迁编队 (Overlooking the twin beat-pulsing Mass-Driver Launch Rails as interceptor waves blast out!)
  let pos4 = vec3f(28.0 + 3.0 * sin(1.0 * OMEGA * u), -4.5, 92.0);
  let tgt4 = vec3f(0.0, -12.0, -120.0);

  // 5: 行星视窗 (Frames the colossal rotating O'Neill cylinder polar portal ring around the giant ringed exoplanet!)
  let pos5 = vec3f(54.0 + 8.0 * sin(1.0 * OMEGA * u), -38.0, -78.0);
  let tgt5 = vec3f(-36.0, 16.0, -420.0);

  let cam_pos = pos1 * ds.w_vista + pos2 * ds.w_highway + pos3 * ds.w_berth + pos4 * ds.w_launch + pos5 * ds.w_planet;
  let cam_tgt = tgt1 * ds.w_vista + tgt2 * ds.w_highway + tgt3 * ds.w_berth + tgt4 * ds.w_launch + tgt5 * ds.w_planet;

  let raw_to = cam_tgt - cam_pos;
  let h_dir = normalize(vec3f(raw_to.x, 0.0, raw_to.z) + vec3f(0.0, 0.0, -1e-4));
  var pitch = 0.0;
  if (!is_spherical_vr) {
    pitch = clamp(atan2(raw_to.y, max(length(raw_to.xz), 1.0)), -0.40, 0.40);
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
  let ds = compute_dock_state(t);

  let abs_vr = abs(frame.vr180_mode);
  let is_spherical_vr = (abs_vr > 0.5) && (abs_vr < 2.5);
  let cam = compute_dock_camera(ds, is_spherical_vr);

  let fov_boost = select(1.0, 1.40, abs_vr < 0.5);
  let rd = normalize(
    dot(ray.dir, frame.rightward) * fov_boost * cam.right +
    dot(ray.dir, frame.upward) * fov_boost * cam.up +
    dot(ray.dir, frame.forward) * cam.fwd
  );

  var ro = cam.pos;
  if (abs_vr > 0.5) {
    let eye_center = frame.camera_position - frame.cone_back_scale * frame.look_distance * frame.forward;
    let ed = ray.origin - eye_center;
    ro += (dot(ed, frame.rightward) * cam.right + dot(ed, frame.upward) * cam.up + dot(ed, frame.forward) * cam.fwd) * 0.0040;
  }

  init_craft_candidates(ro, rd);

  var dist = 0.12;
  var hit = false;
  var info = HitInfo(0.0, 0.0, 0.0);

  for (var i = 0; i < 128; i++) {
    let p = ro + rd * dist;
    info = map_scene_ray(p, dist, ds);
    let eps = clamp(dist * 0.000065, 0.0006, 0.022);
    if (info.d < eps) { hit = true; break; }
    if (dist > 460.0) { break; }
    dist += info.d * 0.88;
  }

  var col = eval_deep_space_and_planet(ro, rd, ds) + particles * 0.0;

  if (hit) {
    let p = ro + rd * dist;
    let is_craft = info.mat < 2.5;
    let n = select(calc_mega_normal(p, ds, dist), calc_craft_normal(p, dist), is_craft);
    let v_dir = normalize(cam.pos - p);
    let fres = pow(1.0 - max(dot(n, v_dir), 0.0), 2.5);
    let l_star = normalize(vec3f(0.42, 0.35, -0.84));
    let h_vec = normalize(l_star + v_dir);
    let diff = 0.26 + 0.74 * max(dot(n, l_star), 0.0);

    if (info.mat < 1.5) {
      // Crisp Self-Luminous Delta Corvette Hull + Running Lights (zero blurry halo!)
      let bid = u32(floor(info.aux + 1e-4));
      let edge_u = clamp(fract(info.aux) / 0.9, 0.0, 1.0);
      let squad = (bid / 12u) % 3u;
      var trim = vec3f(0.20, 1.08, 1.15); // Orbital Cyan
      if (squad == 1u) { trim = vec3f(1.22, 0.76, 0.20); } // Industrial Amber
      else if (squad == 2u) { trim = vec3f(0.48, 0.82, 1.25); } // Fleet Cobalt
      let cockpit = smoothstep(0.32, 0.0, edge_u);
      let wing_strip = smoothstep(0.76, 1.0, edge_u);
      let hull_metal = vec3f(0.28, 0.33, 0.40) * diff + vec3f(0.8) * pow(max(dot(n, h_vec), 0.0), 40.0) * 0.4;
      col = hull_metal + trim * (0.35 + cockpit * 0.75 + wing_strip * 0.85 + fres * 0.35) * p_fleet_glow();
    } else if (info.mat < 2.5) {
      // Blazing Ion-Thruster Nozzle
      let bid = u32(floor(info.aux + 1e-4));
      let is_amber = ((bid / 12u) % 3u) == 1u;
      let ion = select(vec3f(0.30, 1.18, 1.28), vec3f(1.28, 0.86, 0.28), is_amber);
      col = (ion + vec3f(0.24)) * p_fleet_glow();
    } else if (info.mat < 3.5) {
      // Rotating O'Neill Cylinder Inner City & Docking Sectors (`290m` diameter arching 360° overhead!)
      let q_xy = rot2_od(p.xy, -ds.cyl_rot);
      let ang = atan2(q_xy.y, q_xy.x);
      let base_metal = vec3f(0.08, 0.11, 0.15) * diff;
      // High-frequency crisp illuminated city / hangar window grids along the curved megawall!
      let win_a = step(0.58, fract(ang * 190.0));
      let win_z = step(0.52, fract(p.z * 0.45));
      let win_hash = hash11(floor(ang * 190.0) * 17.3 + floor(p.z * 0.45) * 31.7);
      let lit_mask = win_a * win_z * step(0.42, win_hash) * step(1.0, info.aux);
      let win_col = select(vec3f(0.95, 0.72, 0.34), vec3f(0.25, 0.88, 1.05), win_hash > 0.78);
      // Longitudinal transit highway light-lines along the cylinder wall
      let hwy_line = smoothstep(0.008, 0.002, abs(sin(ang * 18.0))) * step(1.0, info.aux);
      col = base_metal + win_col * lit_mask * 0.72 * p_fleet_glow() + vec3f(0.22, 0.85, 0.98) * hwy_line * 0.48;
    } else if (info.mat < 4.5) {
      // Structural Ring-Ribs & Rotating Drydock Gantry Cradles with Beat-Synced Aviation Beacons!
      let metal = vec3f(0.16, 0.20, 0.26) * diff + vec3f(0.65, 0.75, 0.88) * pow(max(dot(n, h_vec), 0.0), 32.0) * 0.35;
      var beacon = vec3f(0.0);
      if (info.aux >= 8.0) {
        let ga = info.aux - 10.0;
        let tick = smoothstep(0.06, 0.015, abs(sin(ga * 12.0)));
        beacon = vec3f(1.18, 0.74, 0.18) * tick * (0.55 + 0.75 * ds.beat_env) * p_fleet_glow();
      } else {
        let ang_r = atan2(p.y, p.x);
        let rib_lamp = smoothstep(0.03, 0.008, abs(sin(ang_r * 12.0)));
        beacon = vec3f(1.15, 0.42, 0.16) * rib_lamp * (0.35 + 0.85 * ds.beat_env) * p_fleet_glow();
      }
      col = metal + beacon;
    } else if (info.mat < 5.5) {
      // 144m Central Capital Explorer Vessel Hull
      let panel = 0.92 + 0.08 * cos(p.z * 0.8) * cos(p.x * 1.5);
      let deck_lights = step(0.72, fract(p.z * 0.35)) * step(0.65, fract(p.y * 0.9));
      col = vec3f(0.22, 0.26, 0.32) * panel * diff
        + vec3f(0.95, 0.85, 0.55) * deck_lights * 0.65 * p_fleet_glow()
        + vec3f(0.25, 0.92, 1.08) * fres * 0.28;
    } else {
      // Twin Mass-Driver Accelerator Rails & Capital Fusion Ring (Beat-Wave Surge!)
      let is_fusion = info.aux > 5.0 && abs(p.z - 72.5) < 3.0;
      if (is_fusion) {
        col = vec3f(0.32, 1.12, 1.28) * (0.85 + 0.45 * ds.beat_env) * p_fleet_glow();
      } else {
        let coil = smoothstep(0.35, 0.08, abs(fract(p.z * 0.25) - 0.5));
        let surge = exp(-abs(p.z - ds.rail_wave_z) * 0.08) * p_beat_pulse();
        col = vec3f(0.14, 0.18, 0.24) * diff + vec3f(0.22, 1.15, 1.25) * coil * (0.45 + 1.15 * surge) * p_fleet_glow();
      }
    }

    // Subtle interior cylinder atmospheric scatter so 290m depth reads clearly without washing out stars!
    let atmo_t = 1.0 - exp(-max(dist - 45.0, 0.0) * 0.0024);
    col = mix(col, vec3f(0.03, 0.065, 0.11), clamp(atmo_t, 0.0, 0.58));
  }

  return vec4f(aces_tonemap(max(col, vec3f(0.0)) * 1.04), 1.0);
}
