// Demo: 72 Luminous Immortal Flying Swords — Pure Sword-Light Combat Arts (VR180 / VR360 / Spatial / 8K)
// Category: ORIG-180 (Authentic Xianxia Luminous Flying-Sword Choreography)
//
// Core Aesthetic & Kinematic Principles:
//   1. Pure Elongated Luminous Blades (~5.1m slender diamond light-blades, minimal streamlined collar & short tang,
//      zero gaudy crossguard wings, zero noisy surface patterns — every sword is a radiant condensed lance of light!).
//   2. 288 Independent 3D GPU Sword Instances (72 Mother Swords + 216 3D Split Sword-Lights), grouped into 24 tight
//      dynamic bounding spheres in `compute_main` for O(1) ray pre-filtering!
//   3. Interactive 8-Mode Tactic Switcher (`p_tactic()`, clickable live in browser bottom bar or keys `0`..`7`):
//        0 = 【自动演武】 60s seamless combat cycle across all sword arts
//        1 = 【游鱼盘旋】 3 agile schools of glowing swords wheeling, diving & banking across the sky (tips = velocity!)
//        2 = 【导弹齐射】 6-wave x 12-sword arched missile salvos locking on & skewering straight through the enemy at 105 m/s
//        3 = 【莲花合围】 4-layer 3D blooming lotus petals cupping the enemy, all 72 tips aimed inward + rapid whip-stabs
//        4 = 【螺旋分光】 剑影分光·螺旋追星: each sword splits into 4 fore-and-aft corkscrewing helical sword-lights drilling through target
//        5 = 【远距分光】 剑影分光·漫天散射: 1 sword splits mid-flight into 4 wide-flung (10..16m) arcing beams converging on target
//        6 = 【百剑巨剑】 巨剑术·百剑凝形: 288 separate glowing swords assemble with crisp air-gaps into one 44m Giant Sword silhouette
//                         that wheels & thrusts as a unified radiant colossus through the Demon Core!
//        7 = 【连珠剑雨】 剑影分光·前后连珠: 288 nose-to-tail tandem light-swords raining across 72 3D inclinations at high speed!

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
const OMEGA: f32 = 0.104719755; // TAU / 60.0 — integer multiples close seamlessly at 60s -> 0s!
const SWORD_REACH: f32 = 3.58;  // Covers elongated 5.74m pure blade (-2.20m minimal spirit-tail .. +3.54m razor tip)

struct CombatState {
  u: f32,
  mode_idx: i32,
  w_fish: f32,
  w_missile: f32,
  w_lotus: f32,
  w_helix_split: f32,
  w_scatter_split: f32,
  w_giant_swarm: f32,
  w_tandem_rain: f32,
  w_hopf: f32,
  clone_active: f32,      // 0.0 = 72 Mother Swords; 1.0 = 288 Split/Giant Swords (`bid < 288`)
  hopf_extra_active: f32, // 1.0 in Mode 8 (`霍夫剑阵`) -> activates all 720 Hopf-Split Sword-Lights (`24 circles x 30 swords`)!
  demon_amt: f32,
  shock_amt: f32,
  core_pos: vec3f,
};

struct HitInfo {
  d: f32,
  mat: f32,
  aux: f32,
};

fn rot2_xs(p: vec2f, a: f32) -> vec2f {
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

fn hermite_p(p0: vec3f, v0: vec3f, p1: vec3f, v1: vec3f, s_raw: f32) -> vec3f {
  let s = clamp(s_raw, 0.0, 1.0);
  let s2 = s * s;
  let s3 = s2 * s;
  let h00 = 2.0 * s3 - 3.0 * s2 + 1.0;
  let h10 = s3 - 2.0 * s2 + s;
  let h01 = -2.0 * s3 + 3.0 * s2;
  let h11 = s3 - s2;
  return p0 * h00 + v0 * h10 + p1 * h01 + v1 * h11;
}

fn compute_combat_state(t_raw: f32) -> CombatState {
  let u = fract(max(t_raw, 0.0) / LOOP_SEC) * LOOP_SEC;
  let mode_idx = clamp(i32(round(p_tactic())), 0, 8);

  var w_fish = 0.0;
  var w_missile = 0.0;
  var w_lotus = 0.0;
  var w_helix = 0.0;
  var w_scatter = 0.0;
  var w_giant = 0.0;
  var w_tandem = 0.0;
  var w_hopf = 0.0;

  if (mode_idx == 1) {
    w_fish = 1.0;
  } else if (mode_idx == 2) {
    w_missile = 1.0;
  } else if (mode_idx == 3) {
    w_lotus = 1.0;
  } else if (mode_idx == 4) {
    w_helix = 1.0;
  } else if (mode_idx == 5) {
    w_scatter = 1.0;
  } else if (mode_idx == 6) {
    w_giant = 1.0;
  } else if (mode_idx == 7) {
    w_tandem = 1.0;
  } else if (mode_idx == 8) {
    w_hopf = 1.0;
  } else {
    // Mode 0: Seamless 60s Automatic Showcase across all 8 sword arts:
    //   0..8s  : 游鱼盘旋 (Fish-School Swooping)
    //   8..16s : 导弹齐射 (Batch Missile Salvo Piercing)
    //  16..24s : 莲花合围 (Blooming Lotus Corolla Siege)
    //  24..31s : 螺旋分光 (3D Helical Light-Splitting)
    //  31..38s : 远距分光 (Mid-Flight Wide-Arc Light-Splitting)
    //  38..47s : 霍夫剑阵 (4D -> 3D Hopf Fibration Interlocking Circle Sword Array!)
    //  47..55s : 百剑巨剑 (288 Separated Swords Assemble into 52m Giant Sword!)
    //  55..60s : 连珠剑雨 -> 游鱼盘旋 (Tandem Sword-Light Rain closing seamlessly to 0s!)
    let b12 = smoother01((u - 7.0) / 2.2);
    let b23 = smoother01((u - 15.0) / 2.2);
    let b34 = smoother01((u - 23.0) / 2.2);
    let b45 = smoother01((u - 30.0) / 2.0);
    let b58 = smoother01((u - 37.0) / 2.2);
    let b86 = smoother01((u - 46.0) / 2.4);
    let b67 = smoother01((u - 54.0) / 2.0);
    let b71 = smoother01((u - 57.6) / 2.4);

    w_fish = (1.0 - b12) + b71;
    w_missile = b12 * (1.0 - b23);
    w_lotus = b23 * (1.0 - b34);
    w_helix = b34 * (1.0 - b45);
    w_scatter = b45 * (1.0 - b58);
    w_hopf = b58 * (1.0 - b86);
    w_giant = b86 * (1.0 - b67);
    w_tandem = b67 * (1.0 - b71);
  }

  // In Modes 4, 5, 6, 7 (or `:split` > 1.25), 288 blades materialize; in Mode 8 (`霍夫剑阵`), all 720 Hopf-Split blades materialize!
  let extra_split = clamp((p_split() - 1.15) * 2.0, 0.0, 1.0);
  let clone_active = clamp(w_giant + w_hopf + (w_helix + w_scatter + w_tandem) * clamp(p_split(), 0.0, 1.0) + extra_split, 0.0, 1.0);
  let hopf_extra_active = clamp(w_hopf * clamp(p_split(), 0.25, 1.0), 0.0, 1.0);
  // Keep central Demon Core subtle/compact during Hopf Fibration so the central Villarceau linked-circle throat is crystal clear!
  let demon_amt = clamp(1.0 - w_fish - 0.82 * w_hopf, 0.0, 1.0);

  let sway_scale = mix(1.0, 0.30, clamp(w_lotus + w_giant + w_hopf, 0.0, 1.0));
  let base_y = mix(16.0, 21.5, w_hopf);
  let core_pos = vec3f(
    sin(2.0 * OMEGA * u) * 3.6 * sway_scale,
    base_y + cos(3.0 * OMEGA * u) * 1.6 * sway_scale,
    mix(0.0, -2.5, w_hopf) + cos(1.0 * OMEGA * u) * 2.4 * sway_scale
  );

  // Periodic shockwave burst when the 288-sword Composite Giant Sword thrusts through `core_pos`!
  let gs_cyc = fract((6.0 * OMEGA * u) / TAU);
  let shock_amt = w_giant * smoother01((gs_cyc - 0.44) / 0.06) * (1.0 - smoother01((gs_cyc - 0.56) / 0.28));

  return CombatState(
    u,
    mode_idx,
    w_fish,
    w_missile,
    w_lotus,
    w_helix,
    w_scatter,
    w_giant,
    w_tandem,
    w_hopf,
    clone_active,
    hopf_extra_active,
    demon_amt,
    shock_amt,
    core_pos
  );
}

// ============================================================================
// 7 Distinct Offensive Sword-Light Kinematics (Evaluated ONLY in `compute_main`!)
// `bid` in 0..287:
//   - `mother_id = bid % 72u` (0..71)
//   - `clone_rank = bid / 72u` (0 = Mother Sword, 1..3 = 3D Split Light-Swords!)
// ============================================================================

// Mode 1: 【游鱼盘旋】 3 Agile Predatory Schools Wheeling, Diving & Banking Across the Open Sky
fn eval_pos_fish_school(bid: u32, t: f32) -> vec3f {
  let sid = bid % 72u;
  let crank = bid / 72u;
  let school = sid / 24u;
  let member = sid % 24u;
  let fm = f32(member);
  let fsid = f32(sid);

  // Optional trailing fish-light clones swim fore-and-aft along the same streamline when `:split` > 1.15
  let lag = fm * 0.088 + f32(crank) * 0.14 + hash11(fsid * 3.17) * 0.035;
  let ts = (t - lag) * 6.0 * OMEGA;

  var spine: vec3f;
  var spine2: vec3f;
  let dt_s = 0.035;
  let ts2 = ts + dt_s;
  if (school == 0u) {
    spine = vec3f(24.0 * sin(ts), 15.5 + 8.8 * sin(2.0 * ts + 0.6), 16.0 * sin(2.0 * ts));
    spine2 = vec3f(24.0 * sin(ts2), 15.5 + 8.8 * sin(2.0 * ts2 + 0.6), 16.0 * sin(2.0 * ts2));
  } else if (school == 1u) {
    let a = -ts + 1.05;
    let a2 = -ts2 + 1.05;
    spine = vec3f(cos(a) * (20.0 + 5.2 * cos(2.0 * ts)), 16.8 + 8.4 * cos(ts + 0.9), sin(a) * (20.0 + 5.2 * cos(2.0 * ts)));
    spine2 = vec3f(cos(a2) * (20.0 + 5.2 * cos(2.0 * ts2)), 16.8 + 8.4 * cos(ts2 + 0.9), sin(a2) * (20.0 + 5.2 * cos(2.0 * ts2)));
  } else {
    let a = ts + 2.4;
    let a2 = ts2 + 2.4;
    spine = vec3f(21.5 * cos(a) * (0.78 + 0.25 * sin(2.0 * a)), 15.0 + 9.4 * sin(a * 2.0 - 0.5), 19.0 * sin(a));
    spine2 = vec3f(21.5 * cos(a2) * (0.78 + 0.25 * sin(2.0 * a2)), 15.0 + 9.4 * sin(a2 * 2.0 - 0.5), 19.0 * sin(a2));
  }

  let tang = normalize(spine2 - spine + vec3f(1e-4, 0.0, 0.0));
  let side = normalize(cross(vec3f(0.0, 1.0, 0.0), tang));
  let binorm = cross(tang, side);

  let golden_ang = fm * 2.39996 + f32(crank) * 1.57 + sin(ts * 2.0 + fm * 0.45) * 0.55;
  let school_spread = (0.85 + 2.35 * sqrt((fm + 0.5) / 24.0)) * (0.88 + 0.26 * sin(ts * 3.0));
  let swim_wiggle = sin(t * 7.5398 - fm * 0.85 + fsid) * 0.30;

  return spine
    + side * (cos(golden_ang) * school_spread + swim_wiggle)
    + binorm * (sin(golden_ang) * school_spread * 0.72);
}

// Mode 2: 【导弹齐射】 6-Wave x 12-Sword Ripple-Fired Homing Missile Salvos & 105 m/s Piercing Stabs!
fn eval_pos_missile_salvo(bid: u32, t: f32, core_pos: vec3f) -> vec3f {
  let sid = bid % 72u;
  let crank = bid / 72u;
  let wave = sid / 12u;
  let slot = sid % 12u;
  let fw = f32(wave);
  let fk = f32(slot);
  let fsid = f32(sid);

  let cycle_sec = 3.0;
  let ph = fract((t + fw * 0.50 + fk * 0.018 - f32(crank) * 0.065) / cycle_sec);

  let az = fw * (TAU / 6.0) + 0.38;
  let launch_dir = vec3f(sin(az), 0.0, cos(az));
  let rack_right = vec3f(cos(az), 0.0, -sin(az));
  let rack_center = core_pos + launch_dir * 23.0 + vec3f(0.0, -1.5 + f32(wave % 3u) * 3.8, 0.0);

  let dk = (fk - 5.5) / 5.5;
  let fan_arch_y = (1.0 - dk * dk) * 3.6;
  let p_rack = rack_center + rack_right * (dk * 7.2) + vec3f(0.0, fan_arch_y, 0.0);
  let fan_out = normalize(rack_right * (dk * 0.95) + vec3f(0.0, 0.68 + (1.0 - dk * dk) * 0.35, 0.0) + launch_dir * 0.25);

  let hit_ang = fk * (TAU / 12.0) + fw * 0.52 + f32(crank) * 1.57;
  let hit_r = 0.25 + 0.85 * hash11(fsid * 11.3 + f32(crank) * 5.1);
  let p_impact = core_pos + rack_right * (cos(hit_ang) * hit_r) + vec3f(0.0, sin(hit_ang) * hit_r, 0.0);

  let p_apex = p_rack + fan_out * 4.8 - launch_dir * 3.2;
  let pierce_dir = normalize(p_impact - p_apex);
  let p_exit = p_impact + pierce_dir * 18.5;

  if (ph < 0.22) {
    let s = ph / 0.22;
    return hermite_p(p_rack, fan_out * 19.0, p_apex, pierce_dir * 15.0, s);
  } else if (ph < 0.50) {
    let u_dive = (ph - 0.22) / 0.28;
    let accel_s = 0.20 * u_dive + 0.80 * u_dive * u_dive;
    return mix(p_apex, p_exit, accel_s);
  } else {
    let s = (ph - 0.50) / 0.50;
    let side_turn = select(-1.0, 1.0, dk >= 0.0);
    let p_mid = core_pos + rack_right * (side_turn * (19.0 + abs(dk) * 5.0)) + vec3f(0.0, 5.8 + fan_arch_y, 0.0) + launch_dir * 4.2;
    let v_mid = normalize(p_rack - p_exit + rack_right * (side_turn * 8.0)) * 35.0;
    if (s < 0.5) {
      return hermite_p(p_exit, pierce_dir * 44.0, p_mid, v_mid, s * 2.0);
    } else {
      return hermite_p(p_mid, v_mid, p_rack, fan_out * 19.0, (s - 0.5) * 2.0);
    }
  }
}

// Mode 3: 【莲花合围】 4-Layer Blooming 3D Lotus Corolla Surrounding & Skewering Enemy (100% Tip-Forward + Early Turn-In!)
fn eval_pos_lotus_siege(bid: u32, t: f32, core_pos: vec3f) -> vec3f {
  let sid = bid % 72u;
  let crank = bid / 72u;
  let u = fract(max(t, 0.0) / LOOP_SEC) * LOOP_SEC;

  // 4 concentric 3D lotus-corolla petal tiers radially cupping `core_pos`
  var r_tier = 10.5;
  var elev = 0.45;
  var az = 0.0;
  var curl_sign = 1.0;

  if (sid < 12u) {
    let k = f32(sid);
    r_tier = 7.6;
    elev = 0.48 + 0.07 * sin(k * 2.0);
    az = k * (TAU / 12.0) + 1.0 * OMEGA * u;
    curl_sign = 1.0;
  } else if (sid < 30u) {
    let k = f32(sid - 12u);
    r_tier = 9.8;
    elev = 0.15 + 0.10 * cos(k * 3.0);
    az = (k + 0.5) * (TAU / 18.0) - 1.0 * OMEGA * u;
    curl_sign = -1.0;
  } else if (sid < 50u) {
    let k = f32(sid - 30u);
    r_tier = 12.0;
    elev = -0.26 + 0.09 * sin(k * 2.0);
    az = k * (TAU / 20.0) + 1.0 * OMEGA * u;
    curl_sign = 1.0;
  } else {
    let k = f32(sid - 50u);
    let is_upper = ((sid - 50u) % 2u) == 0u;
    r_tier = 14.2;
    elev = select(-0.55, 0.58, is_upper);
    az = k * (TAU / 22.0) - 1.0 * OMEGA * u;
    curl_sign = select(-1.0, 1.0, is_upper);
  }

  r_tier += f32(crank) * 2.2;
  az += f32(crank) * 0.26;

  let ce = cos(elev);
  let petal_out = normalize(vec3f(ce * cos(az), sin(elev), ce * sin(az)));
  let horiz_tan = normalize(vec3f(-sin(az), 0.0, cos(az)));
  let vert_tan = cross(petal_out, horiz_tan);
  let petal_side = normalize(horiz_tan * (0.78 * curl_sign) + vert_tan * 0.62);

  let group12 = f32(sid % 12u);
  let tier_off = f32(sid / 18u) * 0.055 + f32(crank) * 0.06;
  let ph = fract((12.0 * OMEGA * u) / TAU - group12 / 12.0 - tier_off);

  let p_poise_far  = core_pos + petal_out * (r_tier + 3.8);
  let p_poise_near = core_pos + petal_out * r_tier;
  let p_exit       = core_pos - petal_out * 10.5 + petal_side * 1.8;
  let p_outer_arc  = core_pos + petal_out * 2.4 + petal_side * (r_tier + 4.8);

  let v_poise_rate = -petal_out * 8.0;
  let v_stab_entry = -petal_out * 16.0;
  let v_exit_rate  = normalize(-petal_out * 0.72 + petal_side * 0.69) * 88.0;
  let v_arc_rate   = normalize(petal_out * 0.88 - petal_side * 0.47) * 74.0;

  if (ph < 0.48) {
    // Slow poised radial advance (`剑瓣蓄势推进` — tips aimed dead-center at `core_pos`, gliding steadily forward!)
    let s = ph / 0.48;
    return hermite_p(p_poise_far, v_poise_rate * 0.48, p_poise_near, v_stab_entry * 0.48, s);
  } else if (ph < 0.66) {
    // High-velocity piercing thrust straight through `core_pos`!
    let s = (ph - 0.48) / 0.18;
    return hermite_p(p_poise_near, v_stab_entry * 0.18, p_exit, v_exit_rate * 0.18, s);
  } else if (ph < 0.83) {
    // Wide petal peel-out onto outer return rim
    let s = (ph - 0.66) / 0.17;
    return hermite_p(p_exit, v_exit_rate * 0.17, p_outer_arc, v_arc_rate * 0.17, s);
  } else {
    // Outer petal curve turning early back onto the radial inward lock vector `-petal_out`!
    let s = (ph - 0.83) / 0.17;
    return hermite_p(p_outer_arc, v_arc_rate * 0.17, p_poise_far, v_poise_rate * 0.17, s);
  }
}

// Mode 4: 【螺旋分光】 剑影分光·螺旋追星 (6 Sweeping Corkscrew Streams — Each Sword Splits into 4 Fore-and-Aft Spiralling Light-Blades!)
fn eval_helical_stream_center(stream_id: u32, slot_in_stream: u32, t_eval: f32, core_pos: vec3f, out_b1: ptr<function, vec3f>, out_b2: ptr<function, vec3f>, out_orb: ptr<function, f32>) -> vec3f {
  let fs = f32(stream_id);
  let fslot = f32(slot_in_stream);
  // 6 grand 3D orbital attack streams around `core_pos` (`12` mother swords x `4` helical blades = `48` blades per stream!)
  let az = fs * (TAU / 6.0) + 1.0 * OMEGA * t_eval;
  let elev = sin(fs * 2.0944 + 0.35) * 0.44;
  let dir1 = normalize(vec3f(cos(az) * cos(elev), sin(elev), sin(az) * cos(elev)));
  let ref_v = select(vec3f(0.0, 1.0, 0.0), vec3f(1.0, 0.0, 0.0), abs(dir1.y) > 0.9);
  let dir2 = normalize(cross(ref_v, dir1));
  let dir3 = cross(dir1, dir2);
  *out_b1 = dir2;
  *out_b2 = dir3;

  let orb = 6.0 * OMEGA * t_eval + fs * 1.0472 + fslot * (TAU / 12.0);
  *out_orb = orb;
  // Exact Frenet normal basis `(n1, n2)` perpendicular to instantaneous stream tangent `tang` everywhere around the orbit!
  let tang = normalize(-dir1 * (28.0 * sin(orb)) + dir2 * (14.5 * cos(orb)) + dir3 * (4.4 * cos(orb * 2.0)));
  let n1 = normalize(cross(tang, dir3) + dir2 * 1e-4);
  let n2 = cross(tang, n1);
  *out_b1 = n1;
  *out_b2 = n2;
  return core_pos + dir1 * (28.0 * cos(orb)) + dir2 * (14.5 * sin(orb)) + dir3 * (2.2 * sin(orb * 2.0));
}

fn eval_pos_helical_split(bid: u32, t: f32, core_pos: vec3f) -> vec3f {
  let sid = bid % 72u;
  let crank = bid / 72u; // 0 = Lead Mother Sword, 1..3 = 3 Fore-and-Aft Corkscrewing Split Light-Swords!
  let stream_id = sid % 6u;
  let slot_id = sid / 6u; // 0..11 along the stream
  let fc = f32(crank);

  // Fore-and-aft spacing along the flight curve (`0.0s, -0.095s, -0.190s, -0.285s` -> ~2.5m..7.5m behind leader!)
  let t_lag = t - fc * 0.095;
  var b1 = vec3f(0.0);
  var b2 = vec3f(0.0);
  var orb = 0.0;
  let center_p = eval_helical_stream_center(stream_id, slot_id, t_lag, core_pos, &b1, &b2, &orb);

  if (crank == 0u) {
    return center_p;
  }
  // Smooth helical corkscrew (`18 * OMEGA` = 3 graceful DNA twists per orbit): tangential swirl speed (~4.5 m/s) is always
  // well below forward flight speed (~25 m/s), so all 4 split light-blades stay sleekly pitched forward at ~12-18 deg!
  let dive_bloom = 0.55 + 0.45 * abs(sin(orb));
  let helix_r = (0.95 + fc * 0.48) * dive_bloom;
  let helix_ang = t * (18.0 * OMEGA) + fc * (TAU / 3.0) + f32(slot_id) * 0.65 + f32(stream_id) * 1.1;
  return center_p + (b1 * cos(helix_ang) + b2 * sin(helix_ang)) * helix_r;
}

// For Mode 7 (`连珠剑雨`): 72 3D piercing chords across the sky
fn eval_mother_slash_orbit(sid: u32, t_eval: f32, core_pos: vec3f, out_b1: ptr<function, vec3f>, out_b2: ptr<function, vec3f>) -> vec3f {
  let fsid = f32(sid);
  let z_fib = 1.0 - 2.0 * ((fsid + 0.5) / 72.0);
  let r_fib = sqrt(max(1.0 - z_fib * z_fib, 0.0));
  let phi_fib = fsid * 2.3999632;
  let dir1 = normalize(vec3f(r_fib * cos(phi_fib), z_fib * 0.72, r_fib * sin(phi_fib)) + vec3f(1e-4, 0.0, 0.0));
  let ref_v = select(vec3f(0.0, 1.0, 0.0), vec3f(1.0, 0.0, 0.0), abs(dir1.y) > 0.9);
  let dir2 = normalize(cross(ref_v, dir1));
  let dir3 = cross(dir1, dir2);
  *out_b1 = dir2;
  *out_b2 = dir3;

  let orb = 10.0 * OMEGA * t_eval + fsid * (TAU / 72.0) * 5.0;
  let miss_off = (0.45 + 0.85 * fract(fsid * 0.37)) * select(-1.0, 1.0, (sid % 2u) == 0u);
  return core_pos + dir1 * (24.0 * cos(orb)) + dir2 * (4.0 * sin(orb) + miss_off);
}

// Mode 5: 【远距分光】 剑影分光·漫天散射 (6 Clear Waves: 1 Unified Sword Splits Mid-Air into 4 Wide-Flung 12m Curved Beams + Fore-and-Aft Stagger!)
fn eval_pos_scatter_split(bid: u32, t: f32, core_pos: vec3f) -> vec3f {
  let sid = bid % 72u;
  let crank = bid / 72u; // 0..3 = 1 Mother Sword + 3 Wide-Flung Split Light-Swords!
  let wave = sid / 12u;  // 0..5 (6 distinct directional waves so mid-air 1->4 splitting is unmistakably visible!)
  let slot = sid % 12u;  // 0..11 within the wave
  let fw = f32(wave);
  let fslot = f32(slot);
  let fc = f32(crank);

  // 10 full 6-wave cycles per 60s (`cycle = 6.0s`), staggered across the 6 waves (`1.0s` between waves)
  let cycle_sec = LOOP_SEC / 10.0;
  // Fore-and-aft split stagger (`fc * 0.018` phase offset) so the 4 split sword-lights are ALSO staggered front-to-back, NEVER parallel!
  let ph = fract((t + fw * (cycle_sec / 6.0) + fslot * 0.032 - fc * 0.016) / cycle_sec);

  // Coherent launch sector for this wave (`12` mother swords in a clean 3D crescent fan)
  let base_az = fw * (TAU / 6.0) + 1.0 * OMEGA * t;
  let slot_az = base_az + (fslot - 5.5) * 0.085;
  let slot_el = 0.22 + 0.16 * sin(fw * 1.7) + (f32(slot % 3u) - 1.0) * 0.08;
  let launch_axis = normalize(vec3f(cos(slot_az) * cos(slot_el), sin(slot_el), sin(slot_az) * cos(slot_el)));
  let side_a = normalize(cross(vec3f(0.0, 1.0, 0.0), launch_axis));
  let side_b = cross(launch_axis, side_a);

  let p_start = core_pos + launch_axis * 28.0;
  let p_through = core_pos - launch_axis * 18.0;

  // 4 distinct 3D burst directions (wide X-wing / star burst, up to 12.5m apart in mid-flight!)
  let split_az = fc * (PI * 0.5) + PI * 0.25 + fslot * 0.35;
  let spread_dir = side_a * cos(split_az) + side_b * (sin(split_az) * 0.72);
  let max_spread = 5.8 + fc * 2.3; // 5.8m, 8.1m, 10.4m, 12.7m asymmetric 3D spread!

  if (ph < 0.44) {
    // Active 1 -> 4 Split Attack Run:
    //   s in [0.00 .. 0.18]: Flies forward as ONE unified blazing sword (`split_env == 0`)!
    //   s in [0.18 .. 0.65]: Dramatically splits wide apart (`up to 12.7m`) in 4 curved 3D trajectories!
    //   s -> 0.74: All 4 wide-flung beams curve sharply inward to pierce `core_pos` from 4 wide angles!
    let s = ph / 0.44;
    let accel_s = 0.22 * s + 0.78 * s * s;
    let base_line = mix(p_start, p_through, accel_s);
    // Zero spread for first 18% so you WATCH 1 sword split into 4 lights mid-flight!
    let split_open = smoothstep(0.10, 0.38, accel_s);
    let impact_pinch = sin(clamp((accel_s - 0.08) / 0.53, 0.0, 1.0) * PI);
    let post_fan = smoothstep(0.61, 1.0, accel_s) * 0.48;
    return base_line + spread_dir * (max_spread * (split_open * impact_pinch + post_fan));
  } else {
    // Perimeter wheel & reform back into 1 unified sword at `p_start` (`r = 28m`), keeping central sky clean!
    let s = (ph - 0.44) / 0.56;
    let fuse_env = 1.0 - smoother01(clamp(s * 1.35, 0.0, 1.0));
    let arc_mid = core_pos + side_a * (26.0 * select(-1.0, 1.0, (slot % 2u) == 0u)) + vec3f(0.0, 6.0, 0.0) + spread_dir * (max_spread * 0.35 * fuse_env);
    let v_mid = normalize(p_start - p_through) * 32.0;
    if (s < 0.5) {
      return hermite_p(p_through + spread_dir * (max_spread * 0.48), -launch_axis * 38.0, arc_mid, v_mid, s * 2.0);
    } else {
      return hermite_p(arc_mid, v_mid, p_start, -launch_axis * 14.0, (s - 0.5) * 2.0);
    }
  }
}

// Mode 6: 【巨剑术 · 百剑凝形】 288 Air-Gapped Glowing Swords Assemble into One 52-Meter Broad-Faced Composite Giant Sword!
struct GiantFormationPose {
  center: vec3f,
  fwd: vec3f,
  right: vec3f,
  flat_n: vec3f,
};

fn eval_giant_pass_center(t_in: f32, core_pos: vec3f) -> vec3f {
  let u = fract(max(t_in, 0.0) / LOOP_SEC) * LOOP_SEC;
  let ph = fract((6.0 * OMEGA * u) / TAU);
  // Exact C^1-continuous 3-phase Giant Sword attack orbit (`0.34`, `0.32`, `0.34`) so the 52m Giant Sword
  // wheels smoothly across the central sky and cleaves straight through `core_pos` without any velocity kink!
  let az = sin(1.0 * OMEGA * u) * 0.30 + 0.88;
  let atk_axis = normalize(vec3f(-cos(az), -0.32, -sin(az) * 0.38));
  let p_high = core_pos - atk_axis * 19.5 + vec3f(0.0, 2.2, -3.5);
  let p_low  = core_pos + atk_axis * 23.5 + vec3f(0.0, -1.2, -3.5);
  let p_top  = core_pos + vec3f(7.5, 20.5, -10.5);

  let v_top_rate  = normalize(p_high - p_low + vec3f(-18.0, -4.0, 3.0)) * 78.0;
  let v_high_rate = atk_axis * 105.0;
  let v_low_rate  = atk_axis * 145.0;

  if (ph < 0.34) {
    let s = ph / 0.34;
    return hermite_p(p_top, v_top_rate * 0.34, p_high, v_high_rate * 0.34, s);
  } else if (ph < 0.66) {
    // Pure straight-line high-speed Giant-Sword Piercing Cleave right through `core_pos`!
    let s = (ph - 0.34) / 0.32;
    return hermite_p(p_high, v_high_rate * 0.32, p_low, v_low_rate * 0.32, s);
  } else {
    let s = (ph - 0.66) / 0.34;
    return hermite_p(p_low, v_low_rate * 0.34, p_top, v_top_rate * 0.34, s);
  }
}

fn eval_giant_formation_pose(t: f32, core_pos: vec3f) -> GiantFormationPose {
  // Turn-anticipating Giant Sword heading: looks `0.30s` and `0.62s` ahead along the trajectory so the 52m Giant Sword
  // begins pitching & banking its giant spearhead into every sky turn slightly EARLY!
  let c_prev = eval_giant_pass_center(max(t - 0.04, 0.0), core_pos);
  let c_now  = eval_giant_pass_center(t, core_pos);
  let c_lead1 = eval_giant_pass_center(t + 0.30, core_pos);
  let c_lead2 = eval_giant_pass_center(t + 0.62, core_pos);

  let d0 = normalize(c_now - c_prev + vec3f(-1e-4, -1e-4, 0.0));
  let d1 = normalize(c_lead1 - c_now + d0 * 1e-4);
  let d2 = normalize(c_lead2 - c_lead1 + d1 * 1e-4);
  let fwd = normalize(d0 * 0.28 + d1 * 0.44 + d2 * 0.28);

  let view_face = normalize(vec3f(0.10, 0.28, 0.95));
  let right = normalize(cross(fwd, view_face) + vec3f(0.0, 1e-4, 0.0));
  let flat_n = normalize(cross(right, fwd));
  return GiantFormationPose(c_now, fwd, right, flat_n);
}

fn eval_giant_sword_slot_local(bid: u32, t: f32) -> vec3f {
  // Exact 1-to-1 clan-aware slot assignment across all 288 independent swords:
  //   - The 96 Solar-Gold swords (`clan == 1`) assemble into the Hilt Tang, Streamlined Collar, & Blazing Central Spine Ridge!
  //   - The 192 Jade-Cyan & Ice-Azure swords (`clan == 0, 2`) assemble into the Broad Air-Gapped Diamond Blade Wings & Razor Spearhead Tip!
  //   - Longitudinal tier pitch (`>= 5.3m > 3.8m` sword length) + brick-stagger guarantees ZERO nose-to-tail overlap!
  let gs = p_giant();
  let fbid = f32(bid);
  let shimmer = vec3f(
    sin(t * 3.1416 + fbid * 1.7) * 0.10,
    cos(t * 2.0944 + fbid * 2.3) * 0.12,
    sin(t * 3.7699 + fbid * 3.1) * 0.08
  );

  let sid = bid % 72u;
  let crank = bid / 72u; // 0..3
  let is_gold = (sid >= 12u && sid < 24u) || (sid >= 48u && sid < 60u);

  var lx = 0.0;
  var ly = 0.0;
  var lz = 0.0;

  if (is_gold) {
    // 96 Solar-Gold Swords (`g_idx in 0..95`): 48 Hilt/Collar + 48 Central Spine Ridge!
    let g_sub = select(sid - 12u, 12u + (sid - 48u), sid >= 48u); // 0..23
    let g_idx = crank * 24u + g_sub; // 0..95 exact bijection!

    if (g_idx < 48u) {
      // A. Weakened Streamlined Collar (`16` swords) + Tapered Hilt Tail (`32` swords, `ly in [-23.8m .. -14.8m]`)
      if (g_idx < 16u) {
        let norm_h = (f32(g_idx) - 7.5) / 7.5;
        ly = -15.2 + select(-0.82, 0.82, (g_idx % 2u) == 0u);
        lx = norm_h * 2.85; // Narrower than `±4.35m` blade root -> sleek weakened collar!
        lz = (1.0 - abs(norm_h)) * 0.68 * select(-1.0, 1.0, (g_idx % 2u) == 0u);
      } else {
        let tang_id = g_idx - 16u; // 0..31 (`2` rows spaced `5.0m` apart x `16` brick-staggered lanes)
        let tier = tang_id / 16u;  // 0..1
        let lane = tang_id % 16u;  // 0..15
        let norm_t = (f32(lane) - 7.5) / 7.5;
        let brick_t = select(-1.02, 1.02, (lane % 2u) == 0u);
        ly = mix(-18.5, -23.3, f32(tier)) + brick_t;
        let w_tang = mix(1.42, 0.84, f32(tier));
        lx = norm_t * w_tang;
        lz = (1.0 - abs(norm_t)) * 0.52 * select(-1.0, 1.0, ((lane + tier) % 2u) == 0u);
      }
    } else {
      // B. Blazing Solar-Gold Central Spine Core (`48` swords: `8` longitudinal tiers x `6` spine lanes, `ly in [-12.6m .. +24.8m]`)
      //    8 tiers over 37.4m => `Δly = 5.34m > 3.8m` sword length -> crisp air-gaps along the entire golden spine!
      let sp_id = g_idx - 48u; // 0..47
      let tier = sp_id / 6u;   // 0..7
      let lane = sp_id % 6u;   // 0..5 across central ridge (`lx in [-0.95m .. +0.95m]`)
      let u_sp = f32(tier) / 7.0;
      let brick_s = select(-0.92, 0.92, (lane % 2u) == 0u);
      ly = mix(23.8, -12.4, u_sp) + brick_s;
      let spine_taper = mix(0.32, 1.0, smoothstep(0.0, 0.35, u_sp));
      let norm_s = (f32(lane) - 2.5) / 2.5;
      lx = norm_s * 1.05 * spine_taper;
      lz = (1.12 - 0.35 * abs(norm_s)) * spine_taper * select(-1.0, 1.0, ((lane + tier) % 2u) == 0u);
    }
  } else {
    // 192 Jade-Cyan & Ice-Azure Swords (`c_idx in 0..191`): 48 Giant Spearhead Tip + 144 Left/Right Broad Razor Wings!
    var c_sub = sid;
    if (sid >= 24u && sid < 48u) {
      c_sub = 12u + (sid - 24u);
    } else if (sid >= 60u) {
      c_sub = 36u + (sid - 60u);
    }
    let c_idx = crank * 48u + c_sub; // 0..191 exact bijection!

    if (c_idx < 48u) {
      // C. Giant Razor Spearhead Tip (`48` swords + 1 apex from row 0: 7 chevron rows `ly in [+15.4m .. +29.5m]`)
      let r_f = floor(sqrt(f32(c_idx + 1u))); // rows 1..6 + lead apex!
      let row = min(u32(r_f), 6u);
      let row_start = row * row - 1u;
      let col_cnt = 2u * row + 1u;
      let col_idx = min(c_idx - select(0u, row_start, c_idx >= row_start), col_cnt - 1u);
      let half_c = f32(col_cnt - 1u) * 0.5;
      let norm_c = select(0.0, (f32(col_idx) - half_c) / max(half_c, 1.0), c_idx > 0u);

      let u_row = select(0.0, f32(row) / 6.0, c_idx > 0u);
      let brick_tip = select(-0.92, 0.92, (col_idx % 2u) == 0u) * smoothstep(0.0, 0.35, u_row);
      ly = mix(29.5, 15.6, u_row) + brick_tip;
      let w_tip = mix(0.0, 5.05, pow(u_row, 0.84));
      // Push cyan tip swords toward the razor left/right cutting bevels around the golden central spine!
      let wing_push = sign(norm_c) * mix(abs(norm_c), pow(abs(norm_c), 0.72), smoothstep(0.2, 1.0, u_row));
      lx = wing_push * w_tip;
      lz = (1.0 - abs(wing_push)) * 0.78 * select(-1.0, 1.0, ((row + col_idx) % 2u) == 0u);
    } else {
      // D. Left & Right Broad Luminous Blade Wings (`144` swords: `6` longitudinal tiers x `24` wing lanes, `ly in [-12.8m .. +12.8m]`)
      //    `12` lanes on Left Wing (`lx in [-5.05m .. -1.35m]`) + `12` lanes on Right Wing (`lx in [+1.35m .. +5.05m]`)!
      //    6 tiers over 25.2m => `Δly = 5.04m > 3.8m` sword length + brick-stagger => crystal-clear air-gaps around every blade!
      let wing_id = c_idx - 48u; // 0..143
      let tier = wing_id / 24u;  // 0..5
      let lane24 = wing_id % 24u; // 0..23 (`0..11` = left wing, `12..23` = right wing)
      let side_sign = select(-1.0, 1.0, lane24 >= 12u);
      let side_lane = lane24 % 12u; // 0..11 from inner bevel (`1.32m`) out to razor cutting edge (`5.05m`)!

      let u_tier = f32(tier) / 5.0;
      let brick_w = select(-1.22, 1.22, (side_lane % 2u) == 0u);
      ly = mix(12.6, -12.6, u_tier) + brick_w;

      let u_out = f32(side_lane) / 11.0; // 0 near golden spine -> 1 at outer razor edge
      let w_outer = mix(5.05, 4.35, u_tier);
      lx = side_sign * mix(1.32, w_outer, u_out);
      lz = (1.0 - u_out) * 0.76 * select(-1.0, 1.0, ((side_lane + tier) % 2u) == 0u);
    }
  }

  return (vec3f(lx, ly, lz) + shimmer) * gs;
}

fn eval_pos_composite_giant_sword(bid: u32, t: f32, core_pos: vec3f) -> vec3f {
  let pose = eval_giant_formation_pose(t, core_pos);
  let loc = eval_giant_sword_slot_local(bid, t);
  return pose.center + pose.right * loc.x + pose.fwd * loc.y + pose.flat_n * loc.z;
}

// Mode 7: 【连珠剑雨】 剑影分光·前后连珠 (288 Fore-and-Aft Tandem Light-Swords Streaking Across 72 3D Orbits!)
fn eval_pos_tandem_rain(bid: u32, t: f32, core_pos: vec3f) -> vec3f {
  let sid = bid % 72u;
  let crank = bid / 72u; // 0..3 lined up nose-to-tail 5.2m apart along each high-speed piercing chord!
  let t_lag = t - f32(crank) * 0.072;
  var b1 = vec3f(0.0);
  var b2 = vec3f(0.0);
  let p_base = eval_mother_slash_orbit(sid, t_lag, core_pos, &b1, &b2);
  // Slight 0.35m lateral offset so each tandem follower gleams distinctly without overlapping its leader!
  let off_ang = f32(crank) * 2.1 + f32(sid);
  let spread = select(0.0, 0.38, crank > 0u);
  return p_base + (b1 * cos(off_ang) + b2 * sin(off_ang)) * spread;
}

// Mode 8: 【霍夫剑阵】 霍夫纤维丛剑影分光阵 (Exact S^3 -> S^2 -> R^3 Stereographic Hopf Fibration!)
//   - 72 Mother Swords split 1-to-10 into `720` luminous blades forming **24 Complete, Topologically-Linked 3D Hopf Circles**
//     (`30` nose-to-tail swords outlining all 360 deg of EVERY single Hopf circle — `24 x 30 = 720`!).
//   - Every pair of the 24 circles has Hopf linking number = 1 (each circle threads right through the interior of the others!).
//   - Because `12` is divisible by `3`, all 30 swords on circle `fiber_raw = sid / 3` share ONE pure color clan
//     (8 Solar-Gold circles, 8 Jade-Cyan circles, 8 Ice-Azure circles interwoven across 3 nested Clifford-torus shells!).
fn eval_pos_hopf_fibration(bid: u32, t: f32, core_pos: vec3f) -> vec3f {
  let sid = bid % 72u;                 // 0..71
  let crank = bid / 72u;               // 0..9 (10x Hopf Sword-Light Split!)
  let fiber_raw = sid / 3u;            // 0..23 (24 distinct linked Hopf circles!)
  let rank30 = (sid % 3u) * 10u + crank; // 0..29 (30 swords spaced every 12 deg around all 360 deg of the circle!)

  // Coprime permutation (`gcd(5, 24) == 1`) distributes Gold, Jade-Cyan, and Ice-Azure circles evenly across 3 nested shells!
  let perm_f = (fiber_raw * 5u) % 24u;

  var theta = 0.38;
  var phi = 0.0;
  var rev_harm = 5.0;
  var phase_seed = 0.0;

  if (perm_f < 6u) {
    // Shell 0: Inner Linked Core Torus (6 complete 30-sword Hopf circles = 180 blades, inner throat 5.8m .. outer 15.2m)
    let k = f32(perm_f);
    theta = 0.38;
    phi = k * (TAU / 6.0);
    rev_harm = 5.0;
    phase_seed = k * 0.35;
  } else if (perm_f < 14u) {
    // Shell 1: Middle Villarceau Foliation (8 complete 30-sword Hopf circles = 240 blades, threading through Shell 0!)
    let k = f32(perm_f - 6u);
    theta = 0.62;
    phi = (k + 0.5) * (TAU / 8.0);
    rev_harm = 4.0;
    phase_seed = k * 0.28 + 0.2;
  } else {
    // Shell 2: Grand Celestial Hopf Cathedral (10 complete 30-sword Hopf circles = 300 blades, spanning 56m across 3D space!)
    let k = f32(perm_f - 14u);
    theta = 0.84;
    phi = (k + 0.25) * (TAU / 10.0);
    rev_harm = 3.0;
    phase_seed = k * 0.22 + 0.5;
  }

  // All 30 swords on `fiber_raw` ride the EXACT SAME geometric Hopf circle (`TAU / 30` spacing) so every circle reads with 100% clarity!
  let mean_m = rev_harm * OMEGA * t + phase_seed + f32(rank30) * (TAU / 30.0);
  let st = sin(theta);
  let ct = cos(theta);

  // Conformal arc-length speed equalizer `beta(M) = M + (0.74 * sin(theta)) * cos(M)`:
  // Keeps all 30 swords evenly spaced in 3D Euclidean meters around the entire circle instead of bunching at the throat!
  let ecc = 0.74 * st;
  let beta = mean_m + ecc * cos(mean_m);
  let psi = beta - phi;

  // Point `q` on unit 3-sphere S^3 in R^4:
  let qx = ct * cos(psi);
  let qy = ct * sin(psi);
  let qz = st * cos(beta);
  let qw = st * sin(beta); // <= sin(0.84) = 0.7446 < 1 -> exact smooth Euclidean circle in R^3!

  // Exact Stereographic Projection S^3 \ {(0,0,0,1)} -> R^3 (`r_scale = 9.4m`):
  let r_scale = 9.4;
  let denom = 1.0 - qw;
  var p3 = vec3f(qx, qz, qy) * (r_scale / denom);

  // Oblique 40-deg 3D tilt + gentle precession so you look right into the interlocking Villarceau circles & central vortex!
  let tilt_pitch = 0.68 + 0.10 * sin(1.0 * OMEGA * t);
  let p_yz = rot2_xs(vec2f(p3.y, p3.z), tilt_pitch);
  p3 = vec3f(p3.x, p_yz.x, p_yz.y);

  let precess_yaw = 1.0 * OMEGA * t + 0.35;
  let p_xz = rot2_xs(vec2f(p3.x, p3.z), precess_yaw);
  p3 = vec3f(p_xz.x, p3.y, p_xz.y);

  return core_pos + p3;
}

fn eval_blended_blade_pos(bid: u32, t: f32) -> vec3f {
  let cs = compute_combat_state(t);
  let bid288 = bid % 288u; // Guarantees `bid in 288..719` converge cleanly into Giant/Split slots during mode transitions!
  var pos = vec3f(0.0);
  if (cs.w_fish > 1e-4) {
    pos += eval_pos_fish_school(bid288, t) * cs.w_fish;
  }
  if (cs.w_missile > 1e-4) {
    pos += eval_pos_missile_salvo(bid288, t, cs.core_pos) * cs.w_missile;
  }
  if (cs.w_lotus > 1e-4) {
    pos += eval_pos_lotus_siege(bid288, t, cs.core_pos) * cs.w_lotus;
  }
  if (cs.w_helix_split > 1e-4) {
    pos += eval_pos_helical_split(bid288, t, cs.core_pos) * cs.w_helix_split;
  }
  if (cs.w_scatter_split > 1e-4) {
    pos += eval_pos_scatter_split(bid288, t, cs.core_pos) * cs.w_scatter_split;
  }
  if (cs.w_giant_swarm > 1e-4) {
    pos += eval_pos_composite_giant_sword(bid288, t, cs.core_pos) * cs.w_giant_swarm;
  }
  if (cs.w_tandem_rain > 1e-4) {
    pos += eval_pos_tandem_rain(bid288, t, cs.core_pos) * cs.w_tandem_rain;
  }
  if (cs.w_hopf > 1e-4) {
    pos += eval_pos_hopf_fibration(bid, t, cs.core_pos) * cs.w_hopf;
  }
  return pos;
}

@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_out)) { return; }
  particles_out[idx] = Particle(vec4f(0.0, 0.0, 0.0, -1.0), vec4f(0.0, 0.0, 0.0, -999.0));
}

// 240 threads x 3 blades/thread = 720 independent 3D blades in ONE WebGPU-compliant workgroup (<= 256 limit)!
var<workgroup> wg_blade_sph: array<vec4f, 720>;

@compute @workgroup_size(240)
fn compute_main(
  @builtin(workgroup_id) wid: vec3u,
  @builtin(local_invocation_id) lid: vec3u
) {
  if (wid.x > 0u || arrayLength(&particles_out) < 1472u) { return; }

  let t = frame.time * p_speed();
  let cs = compute_combat_state(t);
  let gs_pose = eval_giant_formation_pose(t, cs.core_pos);
  let dt = 0.016;

  // Each of the 240 threads computes 3 independent 3D flying-sword instances (`bid = lid.x * 3 + sub` in `0..719`)
  for (var sub: u32 = 0u; sub < 3u; sub = sub + 1u) {
    let bid = lid.x * 3u + sub;
    let is_clone = bid >= 72u;
    let is_hopf_extra = bid >= 288u;
    var active_w = select(1.0, cs.clone_active, is_clone);
    if (is_hopf_extra) {
      active_w = cs.hopf_extra_active;
    }

    if (active_w < 0.02) {
      wg_blade_sph[bid] = vec4f(0.0, 0.0, 0.0, -1.0);
      let base_off = 32u + bid * 2u;
      particles_out[base_off] = Particle(vec4f(0.0, 0.0, 0.0, -1.0), vec4f(1.0, 0.0, 0.0, f32(bid)));
      particles_out[base_off + 1u] = Particle(vec4f(0.0, 1.0, 0.0, 0.0), vec4f(0.0, 0.0, 1.0, 0.0));
    } else {
      let p_prev = eval_blended_blade_pos(bid, t + LOOP_SEC - dt);
      let pos = eval_blended_blade_pos(bid, t);
      let p_next = eval_blended_blade_pos(bid, t + dt);

      // Look-ahead trajectory points (`+0.14s` and `+0.28s` = ~3.5m..7.0m ahead along the flight curve!)
      // so every sword's tip ALWAYS points forward AND begins pitching/banking into turns ~0.22s EARLY!
      let p_lead1 = eval_blended_blade_pos(bid, t + 0.14);
      let p_lead2 = eval_blended_blade_pos(bid, t + 0.28);

      let vel = (p_next - p_prev) / (2.0 * dt);
      let speed = length(vel);
      let d_now = normalize(vel + vec3f(0.0, 1e-4, -1e-4));
      let d_lead1 = normalize(p_lead1 - pos + d_now * 1e-3);
      let d_lead2 = normalize(p_lead2 - p_lead1 + d_lead1 * 1e-3);

      // Turn-anticipating forward heading (`剑尖始终朝向行进方向，入弯前提前切入弯心`!)
      let lead_dir = normalize(d_now * 0.28 + d_lead1 * 0.44 + d_lead2 * 0.28);
      var s_dir = lead_dir;
      if (cs.w_giant_swarm > 1e-3) {
        s_dir = normalize(mix(lead_dir, gs_pose.fwd, cs.w_giant_swarm * 0.84));
      }

      let turn_vec = (d_lead2 - d_now) * clamp(speed, 8.0, 65.0);
      let world_up = select(vec3f(0.0, 1.0, 0.0), vec3f(0.0, 0.0, 1.0), abs(s_dir.y) > 0.94);
      let bank_gain = 0.032 * (1.0 - cs.w_giant_swarm);
      let bank_up = normalize(world_up + turn_vec * bank_gain);
      var s_right = normalize(cross(bank_up, s_dir) + vec3f(1e-5, 0.0, 0.0));
      if (cs.w_giant_swarm > 0.5) {
        s_right = normalize(mix(s_right, gs_pose.right, cs.w_giant_swarm));
      }
      let s_flat = normalize(cross(s_dir, s_right));
      let s_right_ortho = normalize(cross(s_flat, s_dir));

      // Scale individual swords to `0.64x` (~3.65m) during Mode 8 (`霍夫剑阵`) & `0.66x` during Mode 6 (`百剑巨剑`)
      // so 30 swords cleanly trace each curved 360-deg Hopf circle with crisp separation!
      let indiv_scale = mix(mix(1.0, 0.66 * p_giant(), cs.w_giant_swarm), 0.64, cs.w_hopf);
      let reach = SWORD_REACH * mix(0.35, 1.0, active_w) * indiv_scale;
      wg_blade_sph[bid] = vec4f(pos, reach);

      let base = 32u + bid * 2u;
      let blade_kind = select(0.0, 1.0, is_clone) * active_w;
      particles_out[base] = Particle(vec4f(pos, reach), vec4f(s_right_ortho, f32(bid)));
      particles_out[base + 1u] = Particle(vec4f(s_dir, blade_kind), vec4f(s_flat, speed));
    }
  }

  workgroupBarrier();

  // Threads 0..29 compute 30 exact tight bounding spheres (24 blades per group = 720 blades) for O(1) ray culling!
  if (lid.x < 30u) {
    let g = lid.x;
    let b0 = g * 24u;
    var c = vec3f(0.0);
    var cnt = 0.0;
    for (var k: u32 = 0u; k < 24u; k = k + 1u) {
      let sph = wg_blade_sph[b0 + k];
      if (sph.w > 0.0) {
        c += sph.xyz;
        cnt += 1.0;
      }
    }
    if (cnt < 0.5) {
      particles_out[g] = Particle(vec4f(0.0, 0.0, 0.0, -1.0), vec4f(cs.core_pos, t));
    } else {
      c /= cnt;
      var max_r = 0.0;
      for (var k: u32 = 0u; k < 24u; k = k + 1u) {
        let sph = wg_blade_sph[b0 + k];
        if (sph.w > 0.0) {
          max_r = max(max_r, length(sph.xyz - c) + sph.w);
        }
      }
      particles_out[g] = Particle(vec4f(c, max_r), vec4f(cs.core_pos, t));
    }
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
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  return vec4f(0.0);
}

// ============================================================================
// Pure Elongated Luminous Immortal Sword SDF (修长纯粹自发光灵剑，极简弱化剑吞与短剑茎)
// Total length ~5.12m:
//   - Pure razor-clean diamond blade: `lp.y in [-1.34 .. +3.16]` (4.50m long, zero surface clutter!)
//   - Minimal streamlined collar & short tang: `lp.y in [-1.96 .. -1.34]` (0.62m slim aerodynamic tail)
//   - Split Sword-Light clones (`blade_kind > 0.5`): pure 4.8m condensed needle of immortal light!
// ============================================================================
fn sd_pure_luminous_jian(lp: vec3f, blade_id: f32, blade_kind: f32) -> HitInfo {
  // 1. Elongated 5.14m Pure Diamond-Faceted Luminous Blade (`lp.y in [-1.62 .. +3.52]`, total sword 5.72m!)
  let u_b = clamp((lp.y + 1.62) / 5.14, 0.0, 1.0);
  // Long, sleek spear-point taper over the front 38% (`u_b: 0.62 -> 1.0`) for an unmistakable razor-sharp sword tip!
  let tip_taper = 1.0 - smoothstep(0.62, 1.0, u_b) * 0.985;
  let slim_scale = select(1.0, 0.82, blade_kind > 0.5);
  let w_b = (mix(0.118, 0.086, u_b * 0.65) * tip_taper + 0.0024) * slim_scale;
  let t_b = (mix(0.036, 0.023, u_b * 0.65) * (1.0 - smoothstep(0.64, 1.0, u_b) * 0.96) + 0.0015) * slim_scale;

  // Clean 4-bevel razor diamond cross-section (central spine ridge -> razor edges, zero grooves/patterns!)
  let d_diamond = (abs(lp.x) / w_b + abs(lp.z) / t_b - 1.0) * min(w_b, t_b) * 0.74;
  let d_blade = max(d_diamond, abs(lp.y - 0.95) - 2.57);

  if (blade_kind > 0.5) {
    // Split Sword-Light (`剑影分光` / `巨剑分剑光`): 100% pure condensed energy blade without physical hilt!
    return HitInfo(d_blade, 5.0, blade_id);
  }

  let edge_ratio = clamp(abs(lp.x) / max(w_b, 1e-4), 0.0, 0.95);
  var best = HitInfo(d_blade, 1.0, blade_id + edge_ratio * 0.9);

  // 2. Weakened, Seamless Tapered Spirit-Tail (`极简弱化流线剑茎`, `lp.y in [-2.20 .. -1.60]`, NO wider boxy collar!)
  //    Smoothly tapers from `0.082m` diamond heel (narrower than the `0.118m` blade root!) down to `0.014m` tail tip!
  let u_h = clamp((-1.60 - lp.y) / 0.60, 0.0, 1.0);
  let w_h = mix(0.082, 0.014, pow(u_h, 0.75));
  let t_h = mix(0.028, 0.011, pow(u_h, 0.75));
  let d_tail_xy = (abs(lp.x) / w_h + abs(lp.z) / t_h - 1.0) * min(w_h, t_h) * 0.74;
  let d_tail = max(d_tail_xy, abs(lp.y + 1.90) - 0.30);
  if (d_tail < best.d) {
    best = HitInfo(d_tail, 2.0, blade_id + u_h * 0.9);
  }

  return best;
}

// ============================================================================
// Exact Oriented-Capsule Ray Pre-Filter (Runs ONCE per pixel — 270x tighter than sphere culling!)
// Rejects ~93% of non-sword pixels completely (`g_ray_sword_cnt == 0u`) and bounds `[g_sword_tmin, g_sword_tmax]`!
// ============================================================================
var<private> g_ray_sword_cnt: u32 = 0u;
var<private> g_ray_swords: array<u32, 24>;
var<private> g_sword_tmin: f32 = 1e6;
var<private> g_sword_tmax: f32 = -1.0;

fn init_ray_sword_candidates(ro: vec3f, rd: vec3f) {
  g_ray_sword_cnt = 0u;
  g_sword_tmin = 1e6;
  g_sword_tmax = -1.0;

  for (var g: u32 = 0u; g < 30u; g = g + 1u) {
    let sq = particles_in[g].pos;
    if (sq.w <= 0.0) { continue; }

    let to_sq = sq.xyz - ro;
    let t_sq = dot(to_sq, rd);
    let r_sq = sq.w + 0.30;
    if (t_sq + r_sq < 0.0) { continue; }
    let tc_sq = max(t_sq, 0.0);
    if (dot(to_sq, to_sq) - tc_sq * tc_sq > r_sq * r_sq) { continue; }

    let b0 = g * 24u;
    for (var k: u32 = 0u; k < 24u; k = k + 1u) {
      let bid = b0 + k;
      let base = 32u + bid * 2u;
      let sw0 = particles_in[base].pos;
      let reach = sw0.w;
      if (reach <= 0.0) { continue; }

      // Fast sphere reject first
      let to_sw = sw0.xyz - ro;
      let t_sw = dot(to_sw, rd);
      let r_sw = reach + 0.25;
      if (t_sw + r_sw < 0.0) { continue; }
      let tc_sw = max(t_sw, 0.0);
      if (dot(to_sw, to_sw) - tc_sw * tc_sw > r_sw * r_sw) { continue; }

      // Exact Ray-vs-Oriented-Sword-Capsule test (`r_cap ~ 0.24m` vs `5.7m` length -> 270x area reduction!)
      let sw_dir = particles_in[base + 1u].pos.xyz;
      let seg_a = sw0.xyz - sw_dir * (0.64 * reach);
      let seg_len = 1.64 * reach;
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
      let r_cap = 0.22 * (reach / SWORD_REACH) + 0.035;

      if (dot(diff, diff) <= r_cap * r_cap && g_ray_sword_cnt < 24u) {
        g_ray_swords[g_ray_sword_cnt] = bid;
        g_ray_sword_cnt = g_ray_sword_cnt + 1u;
        let pad_t = reach + 0.35;
        g_sword_tmin = min(g_sword_tmin, max(t_sw - pad_t, 0.0));
        g_sword_tmax = max(g_sword_tmax, t_sw + pad_t);
      }
    }
  }
}

fn map_288_flying_swords(p: vec3f) -> HitInfo {
  if (g_ray_sword_cnt == 0u) {
    return HitInfo(120.0, 1.0, 0.0);
  }
  var best = HitInfo(120.0, 1.0, 0.0);
  for (var i: u32 = 0u; i < g_ray_sword_cnt; i = i + 1u) {
    let bid = g_ray_swords[i];
    let base = 32u + bid * 2u;
    let p0 = particles_in[base];
    let dp = p - p0.pos.xyz;
    let d_ball = length(dp) - p0.pos.w;
    if (d_ball >= best.d) { continue; }
    if (d_ball > 0.35) {
      best.d = d_ball;
      continue;
    }
    let p1 = particles_in[base + 1u];
    let b_scale = clamp(p0.pos.w / SWORD_REACH, 0.25, 1.5);
    let lp = vec3f(dot(dp, p0.vel.xyz), dot(dp, p1.pos.xyz), dot(dp, p1.vel.xyz)) / b_scale;
    var hit_s = sd_pure_luminous_jian(lp, p0.vel.w, p1.pos.w);
    hit_s.d *= b_scale;
    if (hit_s.d < best.d) {
      best = hit_s;
    }
  }
  return best;
}

// ============================================================================
// Abyssal Demon Core & Immortal White-Jade Cliff Environment
// ============================================================================
fn map_demon_core(p: vec3f, cs: CombatState) -> HitInfo {
  let dc = p - cs.core_pos;
  let r_dc = length(dc);

  if (cs.demon_amt < 0.01) {
    return HitInfo(max(r_dc - 2.0, 14.0), 7.0, 0.0);
  }
  if (r_dc > 26.0) {
    return HitInfo(r_dc - 24.5, 7.0, 0.0);
  }

  let scale_c = mix(0.25, 1.0, cs.demon_amt) * (1.0 - 0.18 * cs.shock_amt);
  var q = dc;
  let rxz = rot2_xs(q.xz, 6.0 * OMEGA * cs.u);
  q = vec3f(rxz.x, q.y, rxz.y);
  let rxy = rot2_xs(q.xy, -4.0 * OMEGA * cs.u);
  q = vec3f(rxy.x, rxy.y, q.z);

  let oct1 = (abs(q.x) * 1.15 + abs(q.y) * 0.78 + abs(q.z) * 1.15) * 0.57735 - 1.65 * scale_c;
  let oct2 = (abs(q.x * 0.7 - q.z * 0.7) * 1.15 + abs(q.y) * 0.85 + abs(q.x * 0.7 + q.z * 0.7) * 1.15) * 0.57735 - 1.56 * scale_c;
  let d_core = min(oct1, oct2);

  let q_ring1 = vec3f(q.x, q.y * 0.82 - q.z * 0.57, q.y * 0.57 + q.z * 0.82);
  let q_ring2 = vec3f(q.x * 0.78 + q.y * 0.62, -q.x * 0.62 + q.y * 0.78, q.z);
  let d_shackle = min(sd_torus_xz(q_ring1, 2.85 * scale_c, 0.10 * scale_c), sd_torus_xz(q_ring2, 3.35 * scale_c, 0.085 * scale_c));
  var best = HitInfo(min(d_core, d_shackle), 7.0, cs.shock_amt);

  if (cs.shock_amt > 0.02) {
    let shock_r = mix(2.8, 22.0, cs.shock_amt);
    let d_shock = sd_torus_xz(dc, shock_r, mix(0.32, 0.08, cs.shock_amt));
    if (d_shock < best.d) {
      // Negative `aux = -99.0` is strictly disjoint from all valid blade IDs (`0..719`), preserving blade 99's sword normal!
      best = HitInfo(d_shock, 5.0, -99.0);
    }
  }
  return best;
}

fn eval_sword_stele_sector(p: vec3f, sec_id: f32, sec: f32) -> HitInfo {
  let n_steles = 8.0;
  let wid = sec_id - floor(sec_id / n_steles) * n_steles;
  let a = sec_id * sec + sec * 0.5;
  let bp = rot2_xs(p.xz, -a);
  let sh = hash11(wid * 31.7 + 4.3);

  let tilt = (sh - 0.5) * 0.16;
  let stele_h = 10.5 + sh * 4.2;
  var sp = vec3f(bp.x - 31.2, p.y - stele_h * 0.46, bp.y);
  let s_xy = rot2_xs(sp.xy, tilt);
  sp = vec3f(s_xy.x, s_xy.y, sp.z);

  let taper = clamp((sp.y + stele_h * 0.5) / stele_h, 0.0, 1.0);
  let w_z = mix(1.35, 0.85, taper) * (1.0 - smoothstep(0.82, 1.0, taper) * 0.88) + 0.06;
  let w_x = mix(0.46, 0.28, taper);
  let d_stele = max(abs(sp.x) / w_x + abs(sp.z) / w_z - 1.0, 0.0) * min(w_x, w_z) * 0.7
    + min(max(abs(sp.x) - w_x, abs(sp.z) - w_z), 0.0);
  let d_body = max(d_stele, abs(sp.y) - stele_h * 0.5);
  let d_ped = sd_box(vec3f(bp.x - 31.2, p.y - 0.55, bp.y), vec3f(1.45, 0.65, 1.85));
  let seam_s = max(abs(bp.x) * sin(sec * 0.5) - abs(bp.y) * cos(sec * 0.5), 0.0) + 1.5;
  return HitInfo(min(min(d_body, d_ped), seam_s), 8.0, wid);
}

fn eval_floating_peak_sector(p: vec3f, sec_id: f32, sec: f32) -> HitInfo {
  let n_peaks = 16.0;
  let wid = sec_id - floor(sec_id / n_peaks) * n_peaks;
  let a = sec_id * sec;
  let bp = rot2_xs(p.xz, -a);
  let ph = hash11(wid * 17.3 + 9.1);
  let ph2 = hash11(wid * 53.9 + 2.7);

  let peak_dist = 196.0 + ph * 46.0;
  let peak_top = 66.0 + ph2 * 62.0;
  let peak_bot = -38.0 - ph * 18.0;
  let mid_y = 0.5 * (peak_top + peak_bot);
  let half_h = 0.5 * (peak_top - peak_bot);
  let u_y = clamp((p.y - peak_bot) / (peak_top - peak_bot), 0.0, 1.0);
  let waist = sin(pow(u_y, 0.62) * PI) * (1.0 - 0.25 * smoothstep(0.75, 1.0, u_y));
  let local_p = vec2f(bp.x - peak_dist, bp.y + (ph - 0.5) * 24.0);
  let p_ang = atan2(local_p.y, local_p.x);
  let crag = (sin(p_ang * 5.0 + ph * 10.0) * 1.6 + cos(p_ang * 11.0 - p.y * 0.08) * 0.75 + sin(p.y * 0.22) * 0.55) * waist;
  let rad_here = (9.5 + ph * 8.5) * waist + 0.8;
  let d_peak = max((length(local_p) - max(0.6, rad_here + crag)) * 0.72, abs(p.y - mid_y) - half_h);
  let seam_p = max(abs(bp.x) * sin(sec * 0.5) - abs(bp.y) * cos(sec * 0.5), 0.0) + 2.5;
  return HitInfo(min(d_peak, seam_p), 8.0, 20.0 + wid + ph * 0.5);
}

fn map_environment(p: vec3f) -> HitInfo {
  let r_xz = length(p.xz);

  // Fast upper-sky early out: when `p.y > 16.5` and `r_xz < 174.0`, both the platform (`y <= 1.2`) and steles (`y <= 15.8`)
  // are strictly below `p.y - 15.2`, and the outer peaks (`r_xz >= 178.0`) are strictly outside `178.0 - r_xz`!
  if (p.y > 16.5 && r_xz < 174.0) {
    return HitInfo(min(p.y - 15.2, 178.0 - r_xz), 6.0, 0.0);
  }

  let plat_shell = max(r_xz - 36.0, max(-15.0 - p.y, p.y - 1.2));
  var best: HitInfo;
  if (plat_shell > 1.5) {
    best = HitInfo(plat_shell, 6.0, 0.0);
  } else {
    let ang = atan2(p.z, p.x);
    let oct_sec = TAU / 8.0;
    let oct_ang = abs(fract(ang / oct_sec + 0.5) - 0.5) * oct_sec;
    let oct_r = r_xz * cos(oct_ang);

    let d_deck = max(oct_r - 33.8, abs(p.y + 0.65) - 0.65);
    let d_rim = max(abs(oct_r - 33.6) - 0.45, abs(p.y - 0.18) - 0.22);
    let root_r = max(2.0, 31.5 * exp(min(p.y + 1.2, 0.0) * 0.11));
    let d_root = max(r_xz - root_r, max(-14.5 - p.y, p.y + 0.8));
    best = HitInfo(min(min(d_deck, d_rim), d_root), 6.0, 0.0);
  }

  let stele_shell = max(abs(r_xz - 31.2) - 3.6, max(-1.0 - p.y, p.y - 15.8));
  if (stele_shell > 1.2) {
    if (stele_shell < best.d) { best.d = stele_shell; }
  } else {
    // Each stele sits dead-center in its sector (`±0.06 rad << ±0.39 rad` sector boundary) -> 1 exact sector eval instead of 3!
    let ang_s = atan2(p.z, p.x);
    let sec_s = TAU / 8.0;
    let sid0 = floor(ang_s / sec_s);
    let sh = eval_sword_stele_sector(p, sid0, sec_s);
    if (sh.d < best.d) { best = sh; }
  }

  let peak_shell = max(max(176.0 - r_xz, r_xz - 264.0), max(-58.0 - p.y, p.y - 132.0));
  if (peak_shell > 4.0) {
    if (peak_shell < best.d) { best.d = peak_shell; }
  } else {
    // Each distant peak sits well inside its `TAU/16` sector (`±0.095 rad < ±0.196 rad`) -> 1 exact sector eval instead of 3!
    let ang_p = atan2(p.z, p.x);
    let sec_p = TAU / 16.0;
    let pid0 = floor(ang_p / sec_p + 0.5);
    let ph = eval_floating_peak_sector(p, pid0, sec_p);
    if (ph.d < best.d) { best = ph; }
  }

  return best;
}

fn map_scene_ray(p: vec3f, ray_dist: f32, cs: CombatState) -> HitInfo {
  var best = map_environment(p);

  if (g_ray_sword_cnt > 0u) {
    if (ray_dist < g_sword_tmin) {
      let d_wait = g_sword_tmin - ray_dist + 0.08;
      if (d_wait < best.d) { best.d = d_wait; }
    } else if (ray_dist <= g_sword_tmax) {
      let s_hit = map_288_flying_swords(p);
      if (s_hit.d < best.d) { best = s_hit; }
    }
  }

  let d_hit = map_demon_core(p, cs);
  if (d_hit.d < best.d) { best = d_hit; }

  return best;
}

fn map_non_sword_scene(p: vec3f, cs: CombatState) -> f32 {
  return min(map_environment(p).d, map_demon_core(p, cs).d);
}

fn calc_sword_normal(p: vec3f, dist: f32) -> vec3f {
  let e = clamp(dist * 0.00007, 0.0005, 0.012);
  let k = vec2f(1.0, -1.0);
  return normalize(
    k.xyy * map_288_flying_swords(p + k.xyy * e).d +
    k.yyx * map_288_flying_swords(p + k.yyx * e).d +
    k.yxy * map_288_flying_swords(p + k.yxy * e).d +
    k.xxx * map_288_flying_swords(p + k.xxx * e).d
  );
}

fn calc_env_normal(p: vec3f, cs: CombatState, dist: f32) -> vec3f {
  let e = clamp(dist * 0.00008, 0.0006, 0.016);
  let k = vec2f(1.0, -1.0);
  return normalize(
    k.xyy * map_non_sword_scene(p + k.xyy * e, cs) +
    k.yyx * map_non_sword_scene(p + k.yyx * e, cs) +
    k.yxy * map_non_sword_scene(p + k.yxy * e, cs) +
    k.xxx * map_non_sword_scene(p + k.xxx * e, cs)
  );
}

fn calc_ao(p: vec3f, n: vec3f, cs: CombatState) -> f32 {
  var occ = 0.0;
  var sca = 1.0;
  for (var i = 0; i < 3; i++) {
    let h = 0.04 + 0.18 * f32(i);
    let d = map_non_sword_scene(p + n * h, cs);
    occ += (h - d) * sca;
    sca *= 0.65;
  }
  return clamp(1.0 - 1.4 * occ, 0.28, 1.0);
}

// ============================================================================
// Celestial Sky, Cloud Sea & Supersonic Sword-Light Contrails / Composite Aura
// ============================================================================
fn eval_xianxia_sky_and_clouds(ro: vec3f, rd: vec3f, max_dist: f32, cs: CombatState) -> vec3f {
  let up_t = clamp(rd.y * 0.5 + 0.5, 0.0, 1.0);
  var sky = mix(vec3f(0.028, 0.064, 0.096), vec3f(0.008, 0.016, 0.046), pow(up_t, 0.72));
  let horizon_mist = exp(-abs(rd.y) * 7.5);
  sky += vec3f(0.055, 0.145, 0.168) * horizon_mist * 0.65;

  if (rd.y > -0.05) {
    let s_dir = normalize(rd);
    let s_scaled = s_dir * 190.0;
    let s_cell = floor(s_scaled);
    let s_frac = fract(s_scaled);
    let sh = hash11(s_cell.x * 127.1 + s_cell.y * 311.7 + s_cell.z * 74.7);
    if (sh > 0.965) {
      let sc_pos = vec3f(
        0.25 + 0.5 * hash11(sh * 43.1),
        0.25 + 0.5 * hash11(sh * 71.7),
        0.25 + 0.5 * hash11(sh * 97.3)
      );
      let d_st = length(s_frac - sc_pos);
      let pinpoint = exp(-d_st * d_st * 68.0);
      let tw = 0.65 + 0.35 * sin(6.0 * OMEGA * cs.u + sh * 120.0);
      sky += vec3f(0.80, 0.93, 1.0) * pinpoint * tw * 1.35 * smoothstep(-0.02, 0.25, rd.y);
    }
  }

  if (rd.y < -0.01) {
    let t_cloud = (-8.5 - ro.y) / rd.y;
    if (t_cloud > 0.0 && t_cloud < min(max_dist, 340.0)) {
      let cp = ro.xz + rd.xz * t_cloud;
      let drift = vec2f(2.0 * OMEGA * cs.u * 9.0, -1.0 * OMEGA * cs.u * 6.0);
      let w1 = sin(cp.x * 0.032 + drift.x * 0.05 + cos(cp.y * 0.028)) * 0.5 + 0.5;
      let w2 = cos(cp.y * 0.065 - drift.y * 0.07 + sin(cp.x * 0.055)) * 0.5 + 0.5;
      let billow = smoothstep(0.22, 0.88, w1 * 0.62 + w2 * 0.38);
      let dist_fade = exp(-t_cloud * 0.0055);
      let qi_underlight = exp(-length(cp) * 0.022) * (0.35 + 0.65 * cs.w_giant_swarm);
      let cloud_col = mix(vec3f(0.032, 0.072, 0.108), vec3f(0.16, 0.34, 0.36), billow)
        + vec3f(0.55, 0.72, 0.58) * qi_underlight * billow * p_qi_glow();
      sky = mix(sky, cloud_col, billow * 0.82 * dist_fade);
    }
  }

  return sky;
}

fn eval_blade_palette(bid_f: f32, is_clone: bool) -> vec3f {
  let mother_id = u32(bid_f + 0.1) % 72u;
  let clan = (mother_id / 12u) % 3u;
  // Crisp, rich self-luminous sword hues (vivid surface emission without overblown halo/glare!)
  var c = vec3f(0.18, 1.06, 1.02);
  if (clan == 1u) {
    c = vec3f(1.16, 0.84, 0.24);
  } else if (clan == 2u) {
    c = vec3f(0.34, 0.88, 1.22);
  }
  return select(c, c * 1.06, is_clone);
}

// ============================================================================
// Dynamic Battle Camera Choreography (Frames all 7 Sword Arts Clearly!)
// ============================================================================
struct CameraPose {
  pos: vec3f,
  fwd: vec3f,
  right: vec3f,
  up: vec3f,
  ipd_scale: f32,
};

fn compute_xianxia_camera(t_raw: f32, is_spherical_vr: bool, cs: CombatState) -> CameraPose {
  let u = cs.u;

  let az1 = sin(1.0 * OMEGA * u) * 0.52;
  let pos_fish = vec3f(sin(az1) * 30.0, 13.0 + 2.5 * cos(2.0 * OMEGA * u), cos(az1) * 30.0);

  let az2 = 0.55 + 0.35 * sin(2.0 * OMEGA * u);
  let pos_missile = cs.core_pos + vec3f(sin(az2) * 29.5, 2.2, cos(az2) * 29.5);

  let az3 = 1.0 * OMEGA * u;
  let pos_lotus = cs.core_pos + vec3f(sin(az3) * 33.5, 4.5 + 2.0 * sin(2.0 * OMEGA * u), cos(az3) * 33.5);

  let az4 = -1.0 * OMEGA * u - 0.25;
  let pos_split = cs.core_pos + vec3f(sin(az4) * 28.5, 1.5 + 2.5 * cos(2.0 * OMEGA * u), cos(az4) * 28.5);

  let az6 = 0.20 * sin(1.0 * OMEGA * u);
  let pos_giant = cs.core_pos + vec3f(sin(az6) * 58.0, 4.0, cos(az6) * 58.0);

  let az8 = 0.42 * sin(1.0 * OMEGA * u);
  let is_vr360 = abs(abs(frame.vr180_mode) - 2.0) < 0.4;
  let hopf_cam_r = select(38.5, 20.5, is_vr360);
  let pos_hopf = vec3f(sin(az8) * hopf_cam_r, 16.5 + 3.0 * cos(2.0 * OMEGA * u), cos(az8) * hopf_cam_r);

  let w_splits = cs.w_helix_split + cs.w_scatter_split + cs.w_tandem_rain;
  let cam_pos = pos_fish * cs.w_fish
    + pos_missile * cs.w_missile
    + pos_lotus * cs.w_lotus
    + pos_split * w_splits
    + pos_giant * cs.w_giant_swarm
    + pos_hopf * cs.w_hopf;

  let gs_center = eval_giant_pass_center(u, cs.core_pos);
  let giant_focus = mix(cs.core_pos, gs_center, 0.58);
  let cam_target = vec3f(0.0, 15.5, 0.0) * cs.w_fish
    + giant_focus * cs.w_giant_swarm
    + cs.core_pos * max(0.0, 1.0 - cs.w_fish - cs.w_giant_swarm);

  let raw_to_target = cam_target - cam_pos;
  let horiz_dir = normalize(vec3f(raw_to_target.x, 0.0, raw_to_target.z) + vec3f(0.0, 0.0, -1e-4));

  var pitch = 0.0;
  if (!is_spherical_vr) {
    let dist_h = max(length(raw_to_target.xz), 1.0);
    pitch = clamp(atan2(raw_to_target.y, dist_h), -0.32, 0.35);
  }

  let cp = cos(pitch);
  let sp = sin(pitch);
  let fwd = normalize(horiz_dir * cp + vec3f(0.0, sp, 0.0));
  let right = normalize(cross(fwd, vec3f(0.0, 1.0, 0.0)));
  let up = normalize(cross(right, fwd));

  return CameraPose(cam_pos, fwd, right, up, 0.0036);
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
  let cs = compute_combat_state(t);

  let abs_vr = abs(frame.vr180_mode);
  let is_spherical_vr = (abs_vr > 0.5) && (abs_vr < 2.5);
  let cam = compute_xianxia_camera(t, is_spherical_vr, cs);

  let fov_boost = select(1.0, 1.42, abs_vr < 0.5);
  let local_x = dot(ray.dir, frame.rightward) * fov_boost;
  let local_y = dot(ray.dir, frame.upward) * fov_boost;
  let local_z = dot(ray.dir, frame.forward);
  let rd = normalize(local_x * cam.right + local_y * cam.up + local_z * cam.fwd);

  var ro = cam.pos;
  if (abs_vr > 0.5) {
    let eye_center = frame.camera_position - frame.cone_back_scale * frame.look_distance * frame.forward;
    let eye_delta = ray.origin - eye_center;
    let eye_lx = dot(eye_delta, frame.rightward);
    let eye_ly = dot(eye_delta, frame.upward);
    let eye_lz = dot(eye_delta, frame.forward);
    ro += (eye_lx * cam.right + eye_ly * cam.up + eye_lz * cam.fwd) * cam.ipd_scale;
  }

  init_ray_sword_candidates(ro, rd);

  var dist = 0.08;
  var hit = false;
  var info = HitInfo(0.0, 0.0, 0.0);

  // Fast 128-step Lipschitz-safe raymarch (zero per-step halo accumulation, capsule-interval culled!)
  for (var i = 0; i < 128; i++) {
    let p = ro + rd * dist;
    info = map_scene_ray(p, dist, cs);

    let hit_eps = clamp(dist * 0.000055, 0.0005, 0.014);
    if (info.d < hit_eps) {
      hit = true;
      break;
    }
    if (dist > 340.0) { break; }
    dist += info.d * 0.88;
  }

  let occ_dist = select(340.0, dist, hit);
  var col = eval_xianxia_sky_and_clouds(ro, rd, occ_dist, cs) + particles * 0.0;

  if (hit) {
    let p = ro + rd * dist;
    let is_shockwave = info.aux < -1.0;
    let is_sword_mat = info.mat < 5.5 && !is_shockwave;
    let n = select(calc_env_normal(p, cs, dist), calc_sword_normal(p, dist), is_sword_mat);
    let ao = select(1.0, calc_ao(p, n, cs), !is_sword_mat && dist < 130.0 && info.mat < 7.5);
    let v_cyc = normalize(cam.pos - p);
    let fres = pow(1.0 - max(dot(n, v_cyc), 0.0), 2.4);
    let l_sky = normalize(vec3f(0.36, 0.78, 0.51));
    let h_sky = normalize(l_sky + v_cyc);

    if (info.mat < 1.5) {
      // 1. Crisp Self-Luminous Sword Blade (剑体本身清晰自发光，锐利切面与脊线，无外溢光晕!)
      let bid_f = floor(info.aux + 1e-4);
      let edge_t = clamp(fract(info.aux) / 0.9, 0.0, 1.0);
      let sword_hue = eval_blade_palette(bid_f, false);
      let bevel_shade = 0.72 + 0.28 * abs(dot(n, l_sky));
      let spec = pow(max(dot(n, h_sky), 0.0), 56.0);
      let spine_core = smoothstep(0.32, 0.0, edge_t);
      let razor_edge = smoothstep(0.76, 1.0, edge_t);
      let self_emit = sword_hue * (bevel_shade + 0.35 * fres)
        + mix(sword_hue, vec3f(1.0), 0.65) * (spine_core * 0.42 + razor_edge * 0.34);
      col = self_emit * p_qi_glow() + vec3f(0.95) * spec * 0.45;
    } else if (info.mat < 2.5) {
      // 2. Weakened, Seamless Semi-Luminous Spirit-Tail (`弱化流线短剑茎` — subdued self-emission)
      let bid_f = floor(info.aux + 1e-4);
      let tail_u = clamp(fract(info.aux) / 0.9, 0.0, 1.0);
      let sword_hue = eval_blade_palette(bid_f, false);
      let tail_glow = mix(0.56, 0.16, tail_u);
      col = sword_hue * tail_glow * p_qi_glow() + sword_hue * fres * 0.18;
    } else if (info.mat < 5.5) {
      if (is_shockwave) {
        col = (vec3f(1.28, 0.92, 0.36) * (0.85 + 0.45 * fres) + vec3f(0.25)) * p_qi_glow();
      } else {
        // 5. Crisp Self-Luminous Split Sword-Light (`剑影分光` — pure razor-sharp luminous blade without blurry halo!)
        let bid_f = floor(info.aux + 1e-4);
        let ph_col = eval_blade_palette(bid_f, true);
        let bevel_shade = 0.76 + 0.24 * abs(dot(n, l_sky));
        col = (ph_col * (bevel_shade + 0.42 * fres) + mix(ph_col, vec3f(1.0), 0.60) * 0.28) * p_qi_glow();
      }
    } else if (info.mat < 6.5) {
      let r_plat = length(p.xz);
      let a_plat = atan2(p.z, p.x);
      let jade_tile = 0.94 + 0.06 * cos(p.x * 1.8) * cos(p.z * 1.8);
      let jade_base = vec3f(0.13, 0.22, 0.24) * jade_tile;
      let diff = (0.32 + 0.68 * max(dot(n, l_sky), 0.0)) * ao;
      let spec = pow(max(dot(n, h_sky), 0.0), 28.0);

      let ring1 = smoothstep(0.16, 0.04, abs(r_plat - 9.2));
      let ring2 = smoothstep(0.18, 0.04, abs(r_plat - 18.5));
      let ring3 = smoothstep(0.20, 0.05, abs(r_plat - 28.2));
      let spokes = smoothstep(0.035, 0.008, abs(sin(a_plat * 8.0))) * step(9.0, r_plat) * step(r_plat, 28.3);
      let lotus_petals = smoothstep(0.16, 0.03, abs(r_plat - (13.5 + 3.2 * abs(sin(a_plat * 6.0)))));
      let array_inlay = clamp(ring1 + ring2 + ring3 + spokes * 0.75 + lotus_petals * 0.85, 0.0, 1.0) * step(-0.15, p.y);
      let inlay_power = (0.38 + 0.75 * cs.w_lotus + 0.85 * cs.w_giant_swarm) * p_qi_glow();

      col = jade_base * diff + vec3f(0.55, 0.78, 0.82) * spec * 0.30 + vec3f(0.18, 1.18, 1.10) * array_inlay * inlay_power;
    } else if (info.mat < 7.5) {
      let shock = clamp(info.aux, 0.0, 1.0);
      let obs_base = vec3f(0.05, 0.03, 0.07);
      let q_vein = (p - cs.core_pos) * 3.8;
      let w1 = abs(sin(q_vein.x * 1.7 + cos(q_vein.y * 2.1 + 4.0 * OMEGA * cs.u) + sin(q_vein.z * 1.9)));
      let w2 = abs(cos(q_vein.z * 2.3 - sin(q_vein.x * 2.0 - 3.0 * OMEGA * cs.u) + cos(q_vein.y * 1.6)));
      let crack = pow(smoothstep(0.24, 0.02, min(w1, w2)), 1.35);
      let vein_col = mix(vec3f(1.95, 0.20, 0.42), vec3f(2.25, 1.75, 0.48), shock);
      let rim_col = mix(vec3f(0.95, 0.14, 0.36), vec3f(1.55, 1.25, 0.45), shock);
      let diff = 0.25 + 0.75 * max(dot(n, l_sky), 0.0);
      col = obs_base * diff + vein_col * crack * 1.35 * p_qi_glow() + rim_col * fres * 0.90;
    } else {
      let is_peak = info.aux >= 19.5;
      let rock_base = select(vec3f(0.13, 0.19, 0.21), vec3f(0.06, 0.12, 0.15), is_peak);
      let diff = (0.30 + 0.70 * max(dot(n, l_sky), 0.0)) * ao;
      col = rock_base * diff;
      if (!is_peak) {
        let stele_line = smoothstep(0.08, 0.02, abs(p.y - floor(p.y * 0.8 + 0.5) / 0.8)) * step(p.y, 9.5) * step(1.6, p.y);
        let stele_center = smoothstep(0.16, 0.04, abs(fract(atan2(p.z, p.x) * 8.0 / TAU) - 0.5));
        col += vec3f(0.20, 1.05, 0.98) * stele_line * stele_center * 0.58 * p_qi_glow();
      }
    }

    let fog_t = 1.0 - exp(-max(dist - 22.0, 0.0) * 0.0058);
    let fog_col = eval_xianxia_sky_and_clouds(ro, rd, 340.0, cs);
    col = mix(col, fog_col, clamp(fog_t, 0.0, 0.90));
  }

  col = max(col, vec3f(0.0));
  return vec4f(aces_tonemap(col * 1.04), 1.0);
}
