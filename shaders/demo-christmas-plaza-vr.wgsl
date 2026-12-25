// Demo: 100-Meter Mall Christmas Tree — Immersive 4-Act Plaza-to-Summit Climb (VR180 / VR360 / Spatial / 4K HDR)
// Category: ORIG-180 (Architectural Monumental VR Spatial Experience)
// Scale: 1 world unit = 1.0 meter. Full 4-act cinematic camera journey over 24 seconds (cycles smoothly):
//   - Act I   (0.0s ..  5.5s): Grand Plaza Panorama — gazing across the wet granite plaza, pedestrians & skyline at the 100m tree
//   - Act II  (5.5s .. 11.0s): Approaching Through the Plaza — gliding past glowing plaza rings, globe lamps & 1.75m pedestrians
//   - Act III (11.0s .. 15.8s): Intimate Base Close-Up — circling the marble-and-gold plinth, stacked ribboned gift boxes & lower boughs
//   - Act IV  (15.8s .. 24.0s): Spiraling Climb Up the 100m Tree — ascending right alongside frosted pine needles, fluted baubles,
//                               swaying golden bells, striped candy canes, dendritic crystal snowflakes, catenary pearl swags &
//                               cascading icicle light tubes up to the 8-pointed Bethlehem Star & golden halo ring at y = 96..100m!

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
  let x = (hash11(fi * 1.37) - 0.5) * 680.0;
  let y = (hash11(fi * 2.71) - 0.35) * 460.0;
  let z = 340.0 - hash11(fi * 3.83) * 1450.0;
  particles_out[idx] = Particle(
    vec4f(x, y, z, hash11(fi * 5.41)),
    vec4f(
      (hash11(fi * 6.13) - 0.5) * 16.0,
      -(12.0 + hash11(fi * 7.19) * 24.0),
      (hash11(fi * 8.27) - 0.5) * 15.0,
      0.80 + hash11(fi * 9.07) * 1.50
    )
  );
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * max(p_speed(), 0.25);
  var p = pt.pos.xyz;
  let swirl = sin(frame.time * 0.85 + pt.pos.w * TAU + p.y * 0.015) * 13.0;
  p.x += (pt.vel.x + swirl) * dt;
  p.y += pt.vel.y * dt;
  p.z += pt.vel.z * dt;
  if (p.y < -230.0) {
    let fi = f32(idx) + fract(frame.time) * 53.0;
    p = vec3f(
      (hash11(fi * 1.53) - 0.5) * 680.0,
      235.0 + hash11(fi * 2.39) * 45.0,
      340.0 - hash11(fi * 3.71) * 1450.0
    );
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
  // Keep storage binding statically active for WebGPU auto-layout while disabling Stage-3 screen-space quads;
  // snowfall is rendered as true 3D world-anchored, depth-occluded snow inside `optics_frag` (`eval_world_snow`).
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
  let a = exp(-r2 * 4.5) * 0.42;
  return vec4f(in.color * a, a);
}

// ============================================================================
// Material IDs:
//   1.0 = High-precision 3D pine boughs, side-twigs & frosted needles
//   2.0 = Champagne-gold / crimson pleated satin ribbons, pearl swags, bells & caps
//   3.0 = Fluted / diamond-quilted mirror baubles (aux in [0..1]) & striped candy canes (aux >= 2.0)
//   4.0 = Emissive Bethlehem star topper, dendritic crystal snowflakes, cascading icicle tubes & fairy LEDs
//   5.0 = Octagonal dark-emperador marble plinth & velvet gift boxes with 3D bow knots
//   6.0 = Wet polished granite plaza floor with concentric golden light inlays
//   7.0 = Low-precision strolling pedestrians (~1.75m tall)
//   8.0 = Low-precision perimeter mall storefronts & city skyline
//   9.0 = Warm-gold illuminated inner trunk & structural light lattice core
// ============================================================================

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

// C^2 quintic smootherstep for zero-jerk VR camera choreography
fn smoother01(x: f32) -> f32 {
  let u = clamp(x, 0.0, 1.0);
  return u * u * u * (u * (u * 6.0 - 15.0) + 10.0);
}

// Exact outer cone envelope radius of the 100m mall Christmas tree at height y in [5.2 .. 93.0]
fn tree_cone_radius(y: f32) -> f32 {
  let h = clamp((y - 5.2) / 87.6, 0.0, 1.0);
  // Regal luxury shopping-mall silhouette: broad 23m base with graceful architectural taper
  return (1.0 - h) * (23.0 - 2.8 * h * (1.0 - h)) + 0.45;
}

// Exact Lipschitz-1 Euclidean 3D Pyramidal-Faceted 8-Pointed Star SDF (true 3D diamond knife-edges, zero extruded brick walls!)
fn sd_eight_point_star_3d(xy: vec2f, z: f32, r_card: f32, r_diag: f32, r_valley: f32, max_bevel: f32) -> f32 {
  let p = abs(xy);
  let q = vec2f(min(p.x, p.y), max(p.x, p.y)); // folded into [0 .. PI/4] octant (q.y >= q.x >= 0)
  let a = vec2f(0.0, r_card);
  let b = vec2f(r_valley * 0.38268343, r_valley * 0.92387953);
  let c = vec2f(r_diag * 0.70710678, r_diag * 0.70710678);

  let e1 = b - a;
  let w1 = q - a;
  let h1 = clamp(dot(w1, e1) / dot(e1, e1), 0.0, 1.0);
  let d1 = length(w1 - e1 * h1);
  let s1 = e1.x * w1.y - e1.y * w1.x;

  let e2 = c - b;
  let w2 = q - b;
  let h2 = clamp(dot(w2, e2) / dot(e2, e2), 0.0, 1.0);
  let d2 = length(w2 - e2 * h2);
  let s2 = e2.x * w2.y - e2.y * w2.x;

  let d2d = min(d1, d2) * select(-1.0, 1.0, (s1 > 0.0) && (s2 > 0.0));
  // True 3D pyramidal bevel: thickness tapers linearly to zero at every star edge & tip (|grad| = 0.78 * sqrt(1 + 0.78^2) = 0.989 <= 1!)
  let d_bevel = (d2d + abs(z) * 0.78) * 0.78;
  return max(max(d2d, d_bevel), abs(z) - max_bevel);
}

// High-precision 8-Pointed Bethlehem Star + Orbiting Golden Gimbal Halo Ring + Crystal Octagram Core (y = 92.2..100.8m)
fn map_bethlehem_star(p_in: vec3f, t: f32) -> HitInfo {
  let center = vec3f(0.0, 96.6, 0.0);
  let q = p_in - center;
  let r_bound = length(q) - 5.4;
  if (r_bound > 1.8) {
    return HitInfo(r_bound + 0.35, 4.0, 1.0);
  }

  let rxz = rot2_cp(q.xz, t * 0.24);
  let p = vec3f(rxz.x, q.y, rxz.y);

  // Ornate stepped golden finial spire collar (y = 92.0 .. 95.2m) — Lipschitz-safe scaled radial profile
  let h_sp = clamp((p.y + 4.6) / 3.4, 0.0, 1.0);
  let spire_r = mix(0.76, 0.24, h_sp) + 0.085 * sin(h_sp * 18.85);
  let d_spire = max((length(p.xz) - spire_r) * 0.78, abs(p.y + 2.9) - 1.75);

  // Exact Euclidean 8-pointed sharp geometric Bethlehem starburst in XY + orthogonal ZY
  let star_xy = sd_eight_point_star_3d(p.xy, p.z, 4.35, 2.68, 0.96, 0.64);
  let star_zy = sd_eight_point_star_3d(p.zy, p.x, 3.95, 2.42, 0.90, 0.58);
  let d_star = min(star_xy, star_zy);

  // Refined faceted octahedral diamond jewel heart glowing cleanly at the center of the star
  let oct_core = (abs(p.x) + abs(p.y) + abs(p.z)) * 0.57735 - 0.76;

  // Slowly precessing golden celestial gimbal halo rings encircling the star
  let tilt_p = vec3f(p.x, p.y * 0.866 - p.z * 0.5, p.y * 0.5 + p.z * 0.866);
  let d_halo_ring = length(vec2f(length(tilt_p.xy) - 3.45, tilt_p.z)) - 0.095;
  let tilt_p2 = vec3f(p.x * 0.866 + p.z * 0.5, p.y, -p.x * 0.5 + p.z * 0.866);
  let d_halo_ring2 = length(vec2f(length(tilt_p2.zy) - 3.10, tilt_p2.x)) - 0.075;
  let d_rings = min(d_halo_ring, d_halo_ring2);

  var res = HitInfo(d_star, 2.0, 0.38);
  if (oct_core < res.d) {
    res = HitInfo(oct_core, 4.0, 0.88);
  }
  if (d_rings < res.d) {
    res = HitInfo(d_rings, 2.0, 0.0);
  }
  if (d_spire < res.d) {
    res = HitInfo(d_spire, 2.0, 0.0);
  }
  return res;
}

// Sculpted 3D Golden Bell SDF (flared rim + hollow interior + hanging spherical clapper!)
fn sd_christmas_bell(p: vec3f, scale: f32) -> f32 {
  let q = p / scale;
  let y = clamp(q.y, -0.55, 0.55);
  // Classic flared bell silhouette: narrow dome at top (+0.5), sweeping flare at bottom rim (-0.5)
  let flare_r = 0.26 + 0.22 * smoothstep(0.45, -0.45, y) + 0.14 * pow(clamp((-y - 0.1) / 0.45, 0.0, 1.0), 2.2);
  let outer = max(length(q.xz) - flare_r, abs(q.y) - 0.52);
  let hollow = max(length(q.xz) - (flare_r - 0.08), -(q.y + 0.56));
  let shell = max(outer, -hollow);
  let crown_ring = length(vec2f(length(q.xy - vec2f(0.0, 0.58)) - 0.11, q.z)) - 0.035;
  let clapper = length(q - vec3f(0.0, -0.48, 0.0)) - 0.11;
  return min(min(shell, crown_ring), clapper) * scale;
}

// Classic J-Hook Candy Cane SDF (vertical stem + 180-deg top hook)
fn sd_candy_cane(p: vec3f, scale: f32) -> vec2f {
  let q = p / scale;
  // Straight vertical stem: x = -0.22, y in [-0.72 .. 0.28]
  let stem_y = clamp(q.y, -0.72, 0.28);
  let d_stem = length(q - vec3f(-0.22, stem_y, 0.0));
  let s_stem = (stem_y + 0.72);

  // Semicircular top hook centered at (0.0, 0.28, 0.0) of radius 0.22 for q.y >= 0.28 or q.x > 0
  let hp = q - vec3f(0.0, 0.28, 0.0);
  let ang = atan2(hp.y, -hp.x); // 0 at (-0.22, 0.28) -> PI at (+0.22, 0.28)
  let clamped_a = clamp(ang, -0.35, PI);
  let hook_pt = vec3f(-cos(clamped_a) * 0.22, sin(clamped_a) * 0.22, 0.0);
  let d_hook = length(hp - hook_pt);
  let s_hook = 1.0 + (clamped_a + 0.35) * 0.22;

  let use_hook = (q.y > 0.28) || (q.x > -0.02 && q.y > 0.05);
  let d = (select(d_stem, d_hook, use_hook) - 0.085) * scale;
  let arc_s = select(s_stem, s_hook, use_hook) + atan2(q.z, q.x + 0.22) * 0.06;
  return vec2f(d, arc_s);
}

// Dendritic 6-Arm Crystal Snowflake SDF (hexagonal arms + double chevron V-branches!)
fn sd_dendritic_snowflake(local_p: vec3f, radius: f32) -> f32 {
  let xy = local_p.xy;
  let r = length(xy);
  if (r > radius + 0.45) {
    return r - radius;
  }
  // 30-deg sector fold with true 3D rounded cylindrical ice crystal branches (not extruded flat blocks!)
  let ang = atan2(xy.y, xy.x);
  let sec = TAU / 6.0;
  let a = abs(fract(ang / sec + 0.5) - 0.5) * sec; // [0 .. PI/6]
  let u = r * cos(a);
  let v = r * sin(a);
  let z = local_p.z;

  // Main hexagonal crystal rod arm (tapered rounded 3D prism)
  let u_clamped = clamp(u, 0.0, radius);
  let arm_rad = mix(0.068, 0.028, u_clamped / radius) * radius;
  let d_spine = length(vec3f(u - u_clamped, v, z)) - arm_rad;

  // First & second 60-degree dendritic side-branch rods!
  let b1_origin = radius * 0.38;
  let t1 = clamp((u - b1_origin) * 0.5 + v * 0.866025, 0.0, radius * 0.36);
  let d_barb1 = length(vec3f(u - (b1_origin + t1 * 0.5), v - t1 * 0.866025, z)) - 0.036 * radius;

  let b2_origin = radius * 0.66;
  let t2 = clamp((u - b2_origin) * 0.5 + v * 0.866025, 0.0, radius * 0.24);
  let d_barb2 = length(vec3f(u - (b2_origin + t2 * 0.5), v - t2 * 0.866025, z)) - 0.030 * radius;

  // Faceted hexagonal jewel plate at center
  let hex_2d = u * 0.866025 + v * 0.5 - radius * 0.22;
  let d_hex = max(hex_2d, abs(z) - 0.065 * radius);

  return min(min(d_spine, d_hex), min(d_barb1, d_barb2));
}

// Crisp 3D Faceted 5-Pointed Christmas Star SDF (classic upright pentagram star with beveled 3D diamond ridges!)
fn sd_five_point_star(local_p: vec3f, radius: f32) -> f32 {
  let xy = local_p.xy;
  let r = length(xy);
  if (r > radius + 0.35) {
    return r - radius;
  }
  let ang = atan2(xy.x, xy.y); // 0 = straight up (+Y)
  let sec5 = TAU / 5.0;
  let a = abs(fract(ang / sec5 + 0.5) - 0.5) * sec5; // [0 .. PI/5]
  let inner_r = radius * 0.40;
  let p2 = vec2f(r * sin(a), r * cos(a));
  let tip = vec2f(0.0, radius);
  let valley = vec2f(sin(sec5 * 0.5) * inner_r, cos(sec5 * 0.5) * inner_r);
  let edge = valley - tip;
  let w = p2 - tip;
  let h = clamp(dot(w, edge) / dot(edge, edge), 0.0, 1.0);
  let dist_edge = length(w - edge * h);
  let cross_s = edge.x * w.y - edge.y * w.x;
  let d2d = dist_edge * select(-1.0, 1.0, cross_s > 0.0);
  let ray_ridge = 1.0 - 0.52 * (a / (sec5 * 0.5)) * smoothstep(0.06 * radius, 0.36 * radius, r);
  let half_z = max(
    0.032 * radius,
    radius * 0.24 * (1.0 - 0.60 * clamp(r / max(radius, 0.01), 0.0, 1.0)) * ray_ridge
  );
  return max(d2d, abs(local_p.z) - half_z);
}

// Crisp 3D Hanging Bow-Tied Gift Box SDF (box + overhanging lid + raised crossed satin ribbon straps + 3D bow loops!)
// Returns vec2f(distance, is_ribbon: 0.0 = colorful gift wrap, 1.0 = contrasting satin ribbon & bow)
fn sd_hanging_gift_box(lp: vec3f, hw: f32) -> vec2f {
  let hh = hw * 0.92;
  let body = sd_box(lp, vec3f(hw, hh, hw)) - 0.025 * hw;
  let lid = sd_box(lp - vec3f(0.0, hh * 0.78, 0.0), vec3f(hw * 1.07, hh * 0.22, hw * 1.07)) - 0.02 * hw;
  let d_box = min(body, lid);

  let band_w = hw * 0.21;
  let strap_x = sd_box(lp, vec3f(band_w, hh * 1.04, hw * 1.08)) - 0.012 * hw;
  let strap_z = sd_box(lp, vec3f(hw * 1.08, hh * 1.04, band_w)) - 0.012 * hw;

  let bow_p = lp - vec3f(0.0, hh * 1.15, 0.0);
  let loop1 = length(vec2f(length(vec2f(abs(bow_p.x) - hw * 0.34, bow_p.y)) - hw * 0.24, bow_p.z)) - hw * 0.085;
  let loop2 = length(vec2f(length(vec2f(abs(bow_p.z) - hw * 0.32, bow_p.y)) - hw * 0.22, bow_p.x)) - hw * 0.080;
  let d_rib = min(min(strap_x, strap_z), min(loop1, loop2));

  if (d_rib < d_box) {
    return vec2f(d_rib, 1.0);
  }
  return vec2f(d_box, 0.0);
}

// Clean, realistic, plush 3D overhanging spruce bough SDF (smooth natural foliage silhouette, zero buzzy high-freq noise!)
fn eval_pine_tier(p: vec3f, r_xz: f32, ang: f32, tid: f32, tier_h: f32) -> vec2f {
  if (tid < 0.0 || tid > 24.0) {
    return vec2f(1e5, 1.0);
  }
  let y_root = 6.2 + tid * tier_h;
  let tier_base_r = tree_cone_radius(y_root - 1.2);
  let n_arms = max(10.0, floor(tier_base_r * 1.45));
  let arm_sec = TAU / n_arms;
  let ang_shift = ang + tid * 0.618034 * TAU;
  let arm_id = floor(ang_shift / arm_sec + 0.5);
  let local_a = ang_shift - arm_id * arm_sec;

  let detail_gain = clamp(p_detail(), 0.0, 2.0);
  let arm_cos = cos(local_a * n_arms * 0.5);
  let side_lobe = 0.34 * detail_gain * cos(r_xz * 3.8 - abs(local_a) * n_arms * 2.8) * arm_cos;
  let tip_r = tier_base_r + 0.48 + 1.50 * arm_cos * arm_cos + side_lobe;

  let inner_r = max(0.25, tier_base_r * 0.28);
  let r_clamped = clamp(r_xz, inner_r, tip_r);
  let u_rad = clamp((r_clamped - inner_r) / max(tip_r - inner_r, 0.5), 0.0, 1.0);

  let spine_y = y_root - u_rad * (tier_h * 0.72) - u_rad * u_rad * (tier_h * 0.24);
  let shoot_amp = 0.10 * detail_gain;
  let shoot_lobe = (1.0 - shoot_amp) + shoot_amp * cos(r_xz * 4.5 - abs(local_a) * n_arms * 3.0);
  let bough_thick = mix(tier_h * 0.68, 0.34, pow(u_rad, 0.72)) * (0.68 + 0.32 * arm_cos) * shoot_lobe;

  let dy = p.y - spine_y;
  let dr = r_xz - r_clamped;
  let d = (length(vec2f(max(dr, 0.0), dy)) - bough_thick) * 0.76;
  let aux = clamp(1.0 - u_rad * 0.65 - arm_cos * 0.35, 0.0, 1.0);
  return vec2f(d, aux);
}
// High-precision 100-meter mall Christmas tree SDF
fn map_christmas_tree(p: vec3f, t: f32) -> HitInfo {
  var best = HitInfo(1e5, 0.0, 0.0);
  let r_xz = length(p.xz);

  // Fast cylindrical bounding shell around the 100m tree (radius 28m, height 102.5m)
  let tree_env = max(r_xz - 28.0, max(-p.y, p.y - 102.5));
  if (tree_env > 3.8) {
    return HitInfo(tree_env, 0.0, 0.0);
  }

  // 1. Monumental 8-Pointed Bethlehem Star Topper + Gimbal Halo Rings (continuous spherical bound — zero plane cull!)
  let star_hit = map_bethlehem_star(p, t);
  if (star_hit.d < best.d) {
    best = star_hit;
  }

  // 2. Grand Octagonal Marble & Gold Plinth + Stacked Bow-Tied Luxury Gift Boxes + Mini Lantern Posts (y = 0 .. 8.5 m)
  // Lowest LED trim octagon circumradius is 25.17 / cos(PI/8) = 27.244m; bound from 27.35m so outer corners are strictly conservative!
  let plinth_bound = max(r_xz - 27.35, p.y - 6.8);
  if (plinth_bound > 1.5) {
    if (plinth_bound < best.d) {
      best = HitInfo(plinth_bound, 5.0, 0.0);
    }
  } else {
    let ang_p = atan2(p.z, p.x);
    let oct_sec = TAU / 8.0;
    let oct_ang = abs(fract(ang_p / oct_sec + 0.5) - 0.5) * oct_sec;
    let oct_r = r_xz * cos(oct_ang);

    let step1 = max(oct_r - 25.0, abs(p.y - 0.65) - 0.65);
    let step2 = max(oct_r - 23.2, abs(p.y - 2.10) - 0.85);
    let step3 = max(oct_r - 21.3, abs(p.y - 4.10) - 1.20);
    // Decorative fluted golden balustrade rim around step 2
    let bal_ang = abs(fract(ang_p / (TAU / 48.0) + 0.5) - 0.5) * (TAU / 48.0);
    let bal_post = max(length(vec2f(r_xz - 23.05, r_xz * bal_ang)) - 0.09, abs(p.y - 3.35) - 0.42);
    let bal_rail = max(abs(oct_r - 23.05) - 0.13, abs(p.y - 3.80) - 0.08);

    let d_plinth = min(step1, min(step2, step3));
    if (d_plinth < best.d) {
      best = HitInfo(d_plinth, 5.0, 0.0);
    }
    let d_bal = min(bal_post, bal_rail);
    if (d_bal < best.d) {
      best = HitInfo(d_bal, 2.0, 0.0);
    }

    // Recessed warm champagne LED cove moldings on all 3 marble steps
    let trim_y = min(abs(p.y - 1.28), min(abs(p.y - 2.92), abs(p.y - 5.25)));
    let trim_r = min(abs(oct_r - 25.04), min(abs(oct_r - 23.24), abs(oct_r - 21.34)));
    let d_trim = max(trim_y - 0.10, trim_r - 0.13);
    if (d_trim < best.d) {
      best = HitInfo(d_trim, 4.0, 0.25);
    }

    // 20 Festive Luxury Gift Boxes (evaluate neighboring sectors so boxes never slice across sector seams!)
    let gift_shell = max(max(19.2 - r_xz, r_xz - 26.2), p.y - 5.5);
    if (gift_shell > 0.6) {
      if (gift_shell + 0.35 < best.d) {
        best = HitInfo(gift_shell + 0.35, 5.0, 0.0);
      }
    } else {
      let n_gifts = 20.0;
      let g_sec = TAU / n_gifts;
      let g_id0 = floor(ang_p / g_sec + 0.5);
      for (var g_off: i32 = -1; g_off <= 1; g_off = g_off + 1) {
        let g_id = g_id0 + f32(g_off);
        let g_ang = g_id * g_sec;
        let gp = rot2_cp(p.xz, -g_ang);
        let h1 = hash11(g_id * 13.7 + 4.1);
        let h2 = hash11(g_id * 7.3 + 1.9);
        let step_y = select(1.30, 2.95, h1 > 0.52);
        let box_r = select(23.8 + h2 * 0.7, 21.9 + h2 * 0.6, h1 > 0.52);
        let box_h = 0.85 + h2 * 0.75;
        let box_w = 0.92 + h1 * 0.58;
        let local_g = vec3f(gp.x - box_r, p.y - (step_y + box_h), gp.y);
        let body = sd_box(local_g, vec3f(box_w, box_h, box_w * 0.88)) - 0.045;
        let lid = sd_box(local_g - vec3f(0.0, box_h - 0.14, 0.0), vec3f(box_w + 0.06, 0.16, box_w * 0.88 + 0.06)) - 0.03;
        let d_gift = min(body, lid);
        let bow_p = local_g - vec3f(0.0, box_h + 0.22, 0.0);
        let loop_l = length(vec2f(length(vec2f(abs(bow_p.x) - 0.26, bow_p.y)) - 0.20, bow_p.z)) - 0.065;
        let loop_z = length(vec2f(length(vec2f(abs(bow_p.z) - 0.24, bow_p.y)) - 0.18, bow_p.x)) - 0.060;
        let d_bow = min(loop_l, loop_z);

        if (d_gift < best.d) {
          let on_strap = (abs(local_g.x) < 0.17) || (abs(local_g.z) < 0.17);
          best = HitInfo(d_gift, select(5.0, 2.0, on_strap), 0.15 + h2 * 0.82);
        }
        if (d_bow < best.d) {
          best = HitInfo(d_bow, 2.0, select(0.0, 1.0, h1 > 0.6));
        }
      }
    }
  }

  // 3. High-Precision 24-Tier Sculpted 3D Pine Boughs, Inner Light Core & Luxury Ornaments (y = 5.0 .. 93.6 m)
  if (p.y >= 4.4 && p.y <= 94.0) {
    let base_r = tree_cone_radius(p.y);
    let radial_dist = r_xz - base_r;

    // Warm illuminated inner structural core & golden light trunk (seen through branch gaps during close-up climb!)
    let core_r = max(0.32, base_r * 0.36);
    if (r_xz < core_r + 1.5) {
      let ang_c = atan2(p.z, p.x);
      let core_strands = abs(sin(ang_c * 8.0 + p.y * 0.35)) * 0.18;
      let d_core = max(r_xz - (core_r - core_strands), max(5.2 - p.y, p.y - 92.5));
      if (d_core < best.d) {
        best = HitInfo(d_core, 9.0, fract(p.y * 0.5));
      }
    }

    // Fast outer skip when ray is well outside the ornament & bough envelope
    if (radial_dist > 5.4) {
      let approx_shell = max(radial_dist - 2.9, max(4.8 - p.y, p.y - 93.4));
      if (approx_shell < best.d) {
        best = HitInfo(approx_shell, 1.0, 0.0);
      }
    } else {
      let tier_h = 3.55; // 25 overlapping true-3D overhanging spruce bough tiers across 88m!
      let y_rel = p.y - 5.2;
      let tier_f = (p.y - 6.2) / tier_h;
      let tier_id = floor(tier_f);
      let tier_u = fract(max(y_rel, 0.0) / tier_h);
      let ang = atan2(p.z, p.x);

      // Evaluate 3 neighboring overlapping bough tiers (tid, tid+1, tid+2) for seamless overhanging 3D branches!
      let t0 = eval_pine_tier(p, r_xz, ang, tier_id, tier_h);
      let t1 = eval_pine_tier(p, r_xz, ang, tier_id + 1.0, tier_h);
      let t2 = eval_pine_tier(p, r_xz, ang, tier_id + 2.0, tier_h);
      var pine_res = t0;
      if (t1.x < pine_res.x) { pine_res = t1; }
      if (t2.x < pine_res.x) { pine_res = t2; }
      let d_pine = max(pine_res.x, max(4.8 - p.y, p.y - 93.2));
      if (d_pine < best.d) {
        best = HitInfo(d_pine, 1.0, pine_res.y);
      }

      // 4. Pleated Satin Gold & Crimson Velvet Helical Garlands + Catenary Golden Pearl-Bead Festoons
      let turns = 7.0;
      let h_norm = clamp(y_rel / 87.6, 0.0, 1.0);
      let swag_wave = sin(ang * 8.0 + tier_id * 0.5);
      let sp1 = fract(h_norm * turns + ang / TAU);
      let sp2 = fract(h_norm * turns + ang / TAU + 0.5);
      let sd1 = (sp1 - 0.5) * (87.6 / turns) + swag_wave * 0.32;
      let sd2 = (sp2 - 0.5) * (87.6 / turns) - swag_wave * 0.28;
      let rib_r = base_r + 1.28 + 0.28 * cos(ang * 8.0);

      // Wide pleated flat-ribbon cross-section with raised braided 24K gold piping along top & bottom edges!
      let pleat1 = 0.032 * sin(sd1 * 22.0);
      let d_rib1 = sd_box(vec3f(r_xz - rib_r + pleat1, sd1, 0.0), vec3f(0.105, 0.44, 1.0));
      let pleat2 = 0.028 * sin(sd2 * 22.0);
      let d_rib2 = sd_box(vec3f(r_xz - (rib_r - 0.16) + pleat2, sd2, 0.0), vec3f(0.095, 0.36, 1.0));
      let d_piping2 = length(vec2f(r_xz - (rib_r - 0.055) + pleat2, abs(sd2) - 0.355)) - 0.034;
      let d_ribbon = max(min(min(d_rib1, d_rib2), d_piping2), max(6.4 - p.y, p.y - 91.2));
      if (d_ribbon < best.d) {
        let is_crimson_body = (d_rib2 < d_rib1) && (d_rib2 <= d_piping2);
        best = HitInfo(d_ribbon, 2.0, select(0.0, 1.0, is_crimson_body));
      }

      // Draped Catenary Discrete 24K Gold Pearl-Bead Chains swagged between bough tips (watertight 2-tier x 3-bead check + shell bound!)
      let pearl_shell = max(abs(r_xz - (base_r + 1.68)) - 1.9, max(6.6 - p.y, p.y - 91.0));
      if (pearl_shell > 0.35) {
        if (pearl_shell + 0.25 < best.d) {
          best.d = pearl_shell + 0.25;
        }
      } else {
        let pt_base = floor(y_rel / tier_h);
        let n_beads = 12.0;
        for (var pt_off: i32 = 0; pt_off <= 1; pt_off = pt_off + 1) {
          let pearl_tier = clamp(pt_base + f32(pt_off), 0.0, 23.0);
          let tier_mid_r = tree_cone_radius(5.2 + (pearl_tier + 0.5) * tier_h);
          let swag_n = max(7.0, floor(tier_mid_r * 0.90));
          let swag_phase = ang * swag_n / TAU + pearl_tier * 0.5;
          let swag_id = floor(swag_phase);
          let swag_u = fract(swag_phase);
          let bead_k0 = floor(swag_u * n_beads);
          for (var bk: i32 = -1; bk <= 1; bk = bk + 1) {
            let bead_u = clamp((bead_k0 + f32(bk) + 0.5) / n_beads, 0.04, 0.96);
            let bead_ang = ((swag_id + bead_u - pearl_tier * 0.5) * TAU) / swag_n;
            let cat_drop = (1.0 - 4.0 * (bead_u - 0.5) * (bead_u - 0.5)) * 0.92;
            let anchor_y = 5.2 + (pearl_tier + 0.58) * tier_h - cat_drop;
            let bead_r = tree_cone_radius(anchor_y) + 1.66 + 0.14 * (1.0 - cat_drop);
            let bead_pos = vec3f(cos(bead_ang) * bead_r, anchor_y, sin(bead_ang) * bead_r);
            let d_pearl = length(p - bead_pos) - 0.125;
            if (d_pearl < best.d) {
              best = HitInfo(d_pearl, 2.0, 0.25);
            }
          }
        }
      }

      // 5. Diverse, Crisp, Joyful Multi-Color Hanging Ornaments (watertight 2x2 cell evaluation + generous vertical clearance!):
      //    30% Bow-Tied Colorful Gift Boxes | 26% 3D 5-Pointed Golden/Amber Stars | 14% Striped Candy Canes |
      //    12% Sculpted Holiday Bells | 10% Crystal Snowflakes | 8% Smooth Satin Jewel Ornaments
      let orn_shell = max(abs(r_xz - (base_r + 1.50)) - 3.6, max(4.6 - p.y, p.y - 93.6));
      if (orn_shell > 0.45) {
        if (orn_shell + 0.35 < best.d) {
          best.d = orn_shell + 0.35;
        }
      } else {
        let row_f = (p.y - 5.8) / tier_h;
        let max_orn_row = floor((92.4 - 5.8) / tier_h);
        let b_row0 = floor(row_f);
        let row_step = select(-1.0, 1.0, fract(row_f) > 0.42);
        for (var r_idx: i32 = 0; r_idx <= 1; r_idx = r_idx + 1) {
          let b_row = b_row0 + f32(r_idx) * row_step;
          if (b_row >= 0.0 && b_row <= max_orn_row) {
            let b_y_center = 5.8 + (b_row + 0.34) * tier_h;
            let row_r = tree_cone_radius(b_y_center) + 1.56;
            let n_orns = max(7.0, floor(row_r * 1.25));
            let sec_o = TAU / n_orns;
            let ang_off = ang + b_row * 0.41;
            let b_col0 = floor(ang_off / sec_o + 0.5);
            let col_step = select(-1.0, 1.0, ang_off - b_col0 * sec_o > 0.0);
            for (var c_idx: i32 = 0; c_idx <= 1; c_idx = c_idx + 1) {
              let b_col_raw = b_col0 + f32(c_idx) * col_step;
              let b_col = b_col_raw - floor(b_col_raw / n_orns) * n_orns;
              let b_ang = b_col_raw * sec_o - b_row * 0.41;
              let b_seed = hash11(b_row * 37.3 + b_col * 19.7 + 3.1);
              let type_seed = hash11(b_row * 71.9 + b_col * 29.3 + 7.7);

              let orn_pos = vec3f(
                cos(b_ang) * (row_r + (b_seed - 0.5) * 0.44),
                b_y_center + (hash11(b_seed * 23.1) - 0.5) * 0.78,
                sin(b_ang) * (row_r + (b_seed - 0.5) * 0.44)
              );
              if (orn_pos.y > 92.4) { continue; }
              let bp = p - orn_pos;
              let rad_dir = vec3f(cos(b_ang), 0.0, sin(b_ang));
              let tan_dir = vec3f(-rad_dir.z, 0.0, rad_dir.x);
              let lp = vec3f(dot(bp, tan_dir), bp.y, dot(bp, rad_dir));

              if (type_seed < 0.30) {
                let tilt_a = (b_seed - 0.5) * 0.36 + sin(t * 1.1 + b_seed * TAU) * 0.05;
                let yaw_a = (hash11(b_seed * 53.7) - 0.5) * 0.85;
                let r_xz_g = rot2_cp(vec2f(lp.x, lp.z), yaw_a);
                let r_xy_g = rot2_cp(vec2f(r_xz_g.x, lp.y), tilt_a);
                let gift_p = vec3f(r_xy_g.x, r_xy_g.y, r_xz_g.y);
                let g_hw = mix(0.46, 0.72, b_seed) * p_ornaments();
                let g_res = sd_hanging_gift_box(gift_p, g_hw);
                if (g_res.x < best.d) {
                  if (g_res.y > 0.5) {
                    best = HitInfo(g_res.x, 2.0, select(0.0, 0.75, b_seed > 0.65));
                  } else {
                    best = HitInfo(g_res.x, 5.0, 0.12 + b_seed * 0.86);
                  }
                }
              } else if (type_seed < 0.56) {
                let sway_s = sin(t * 1.3 + b_seed * TAU) * 0.10;
                let star_xy = rot2_cp(lp.xy, sway_s);
                let star_xz = rot2_cp(vec2f(star_xy.x, lp.z), (b_seed - 0.5) * 0.35);
                let star_p = vec3f(star_xz.x, star_xy.y, star_xz.y);
                let s_rad = mix(0.68, 1.08, b_seed) * p_ornaments();
                let d_star5 = sd_five_point_star(star_p, s_rad);
                if (d_star5 < best.d) {
                  best = HitInfo(d_star5, select(2.0, 4.0, b_seed > 0.42), select(0.38, 0.96, b_seed > 0.42));
                }
              } else if (type_seed < 0.70) {
                let tilt_xy = rot2_cp(lp.xy, (b_seed - 0.5) * 0.45);
                let cane_res = sd_candy_cane(vec3f(tilt_xy.x, tilt_xy.y, lp.z), 1.08 * p_ornaments());
                if (cane_res.x < best.d) {
                  let base_aux = select(2.0, 3.0, b_seed > 0.55);
                  best = HitInfo(cane_res.x, 3.0, base_aux + fract(cane_res.y * 2.2));
                }
              } else if (type_seed < 0.82) {
                let sway = sin(t * 1.6 + b_seed * TAU) * 0.10;
                let sw_xy = rot2_cp(lp.xy, sway);
                let bell_p = vec3f(sw_xy.x, sw_xy.y, lp.z);
                let d_bell = sd_christmas_bell(bell_p, 0.96 * p_ornaments());
                if (d_bell < best.d) {
                  best = HitInfo(d_bell, 2.0, select(0.12, 0.75, b_seed > 0.62));
                }
              } else if (type_seed < 0.92) {
                let spin_xy = rot2_cp(lp.xy, sin(t * 0.8 + b_seed * TAU) * 0.12);
                let d_flake = sd_dendritic_snowflake(vec3f(spin_xy.x, spin_xy.y, lp.z), 1.22 * p_ornaments());
                if (d_flake < best.d) {
                  best = HitInfo(d_flake, 4.0, 0.84);
                }
              } else {
                let b_rad = mix(0.56, 0.88, b_seed) * p_ornaments();
                let d_bauble = length(lp) - b_rad;
                let d_cap = max(length(lp.xz) - b_rad * 0.24, abs(lp.y - b_rad * 0.96) - b_rad * 0.15);
                if (d_bauble < best.d) {
                  best = HitInfo(d_bauble, 3.0, b_seed);
                }
                if (d_cap < best.d) {
                  best = HitInfo(d_cap, 2.0, 0.0);
                }
              }
            }
          }
        }
      }

      // 6. Hanging Cascading Crystal Icicle Light Tubes + Dense Twinkling Fairy-Light Bulbs (with smooth shell bound!)
      let light_shell = max(abs(r_xz - (base_r + 1.62)) - 2.2, max(5.2 - p.y, p.y - 92.4));
      if (light_shell > 0.35) {
        if (light_shell + 0.25 < best.d) {
          best.d = light_shell + 0.25;
        }
      } else {
        let l_f = (p.y - 5.2) / 1.825;
        let l_row0 = floor(l_f);
        let l_rstep = select(-1.0, 1.0, fract(l_f) > 0.5);
        for (var lr_i: i32 = 0; lr_i <= 1; lr_i = lr_i + 1) {
          let l_row = clamp(l_row0 + f32(lr_i) * l_rstep, 0.0, 47.0);
          let l_y = 5.2 + (l_row + 0.5) * 1.825;
          let l_r = tree_cone_radius(l_y) + 1.50;
          let n_lights = max(14.0, floor(l_r * 3.4));
          let l_sec = TAU / n_lights;
          let l_col_raw = floor(ang / l_sec + 0.5);
          let l_col = l_col_raw - floor(l_col_raw / n_lights) * n_lights;
          let l_ang = l_col_raw * l_sec;
          let bulb_seed = hash11(l_row * 47.3 + l_col * 13.1);
          let l_pos = vec3f(
            cos(l_ang) * (l_r + (bulb_seed - 0.5) * 0.28),
            l_y + sin(l_col * 1.7 + l_row) * 0.24,
            sin(l_ang) * (l_r + (bulb_seed - 0.5) * 0.28)
          );
          let bp_l = p - l_pos;
          let d_bulb = length(vec3f(bp_l.x, bp_l.y * 0.82, bp_l.z)) - 0.074;
          let d_sock = max(length(bp_l.xz) - 0.042, abs(bp_l.y - 0.078) - 0.032);
          if (d_bulb < best.d) {
            best = HitInfo(d_bulb, 4.0, 0.35 + bulb_seed * 0.38);
          }
          if (d_sock < best.d) {
            best = HitInfo(d_sock, 2.0, 0.0);
          }
        }

        // Hanging tapered crystal icicle light drops every ~3rd light slot on major tier rims
        let ic_base_tier = clamp(ceil((p.y - 5.65) / tier_h), 0.0, 24.0);
        for (var ic_off: i32 = 0; ic_off <= 1; ic_off = ic_off + 1) {
          let ic_tid = clamp(ic_base_tier - f32(ic_off), 0.0, 24.0);
          let ic_top_y = 5.2 + ic_tid * tier_h + 0.45;
          let ic_r = tree_cone_radius(ic_top_y) + 1.72;
          let ic_n = max(5.0, floor(max(14.0, floor((ic_r - 0.22) * 3.4)) / 3.0));
          let ic_sec = TAU / ic_n;
          let ic_col_raw = floor(ang / ic_sec + 0.5);
          let ic_col = ic_col_raw - floor(ic_col_raw / ic_n) * ic_n;
          let ic_ang = ic_col_raw * ic_sec;
          let ic_seed = hash11(ic_tid * 59.1 + ic_col * 23.7);
          if (ic_seed > 0.38) {
            let ic_len = 0.75 + ic_seed * 0.85;
            let ic_xz = vec2f(cos(ic_ang) * ic_r, sin(ic_ang) * ic_r);
            let ic_dy = ic_top_y - p.y;
            let ic_clamped = clamp(ic_dy, 0.0, ic_len);
            let ic_taper = mix(0.085, 0.018, ic_clamped / ic_len);
            let d_icicle = length(vec3f(p.x - ic_xz.x, p.y - (ic_top_y - ic_clamped), p.z - ic_xz.y)) - ic_taper;
            if (d_icicle < best.d) {
              best = HitInfo(d_icicle, 4.0, 1.2 + fract(ic_clamped * 1.4 - t * 1.5));
            }
          }
        }
      }
    }
  }

  return best;
}

// Low-precision stylized pedestrians strolling around the open plaza (r = 26.5m .. 138m, height ~1.72m)
// Evaluates the 2x2 nearest grid quadrant so cell-seam crossings are 100% watertight while empty-space steps stay >= 3.45m (reaching the VR360 skyline well within march budget!)
fn map_pedestrians(p: vec3f, t: f32) -> HitInfo {
  let r_xz = length(p.xz);
  let ped_shell = max(max(p.y - 1.95, -0.1 - p.y), max(26.5 - r_xz, r_xz - 138.0));
  if (ped_shell > 0.8) {
    return HitInfo(ped_shell + 0.35, 7.0, 0.0);
  }

  let cell = 5.4;
  let u = p.xz / cell;
  let cid0 = floor(u);
  let cell_uv = u - cid0;
  let sx = select(-1.0, 1.0, cell_uv.x >= 0.5);
  let sz = select(-1.0, 1.0, cell_uv.y >= 0.5);
  let quad_wall_dist = min(0.5 + abs(cell_uv.x - 0.5), 0.5 + abs(cell_uv.y - 0.5)) * cell;
  var best = HitInfo(quad_wall_dist + 0.75, 7.0, 0.0);

  for (var dz: i32 = 0; dz <= 1; dz = dz + 1) {
    for (var dx: i32 = 0; dx <= 1; dx = dx + 1) {
      let cid = cid0 + vec2f(f32(dx) * sx, f32(dz) * sz);
      let cell_center = (cid + 0.5) * cell;
      let cell_r = length(cell_center);
      if (cell_r < 24.0 || cell_r > 141.0) { continue; }

      let h0 = hash11(cid.x * 127.1 + cid.y * 311.7);
      let near_promenade = (cell_center.y > 25.0) && (cell_center.y < 82.0) && (abs(cell_center.x) < 22.0);
      if (h0 < select(0.46, 0.18, near_promenade)) { continue; }

      let h1 = hash11(cid.x * 269.5 + cid.y * 183.3);
      let h2 = hash11(cid.x * 419.2 + cid.y * 97.1);
      let walk_phase = t * (0.55 + h1 * 0.45) + h2 * TAU;
      let local_center = vec2f(
        (h1 - 0.5) * 1.9 + sin(walk_phase * 0.42) * 0.72,
        (h2 - 0.5) * 1.9 + cos(walk_phase * 0.36) * 0.72
      );
      let person_world = cell_center + local_center;
      if (abs(person_world.x) < 2.25 && person_world.y > 24.0 && person_world.y < 82.0) {
        continue;
      }

      let local_xz = p.xz - person_world;
      let d_horiz = length(local_xz) - 0.30;
      if (d_horiz >= best.d) { continue; }

      let bob = abs(sin(walk_phase * 2.1)) * 0.045;
      let scale_h = 0.90 + h1 * 0.18;
      let torso = max(length(local_xz * vec2f(1.0, 1.35)) - (0.24 * scale_h), abs(p.y - (0.72 * scale_h + bob)) - (0.66 * scale_h));
      let head = length(vec3f(local_xz.x, p.y - (1.56 * scale_h + bob), local_xz.y)) - (0.16 * scale_h);
      let d_person = min(torso, head);
      if (d_person < best.d) {
        best = HitInfo(d_person, 7.0, h2);
      }
    }
  }
  return best;
}

fn eval_city_sector(p: vec3f, sec_id: f32, sec: f32) -> HitInfo {
  let n_blocks = 20.0;
  let wrapped_id = sec_id - floor(sec_id / n_blocks) * n_blocks;
  let b_ang = sec_id * sec;
  let bp = rot2_cp(p.xz, -b_ang);

  let bh = hash11(wrapped_id * 19.3 + 5.7);
  let bh2 = hash11(wrapped_id * 43.1 + 11.3);

  let podium_h = 18.0 + bh * 10.0;
  let d_podium_body = sd_box(vec3f(bp.x - 182.0, p.y - podium_h * 0.5, bp.y), vec3f(18.0, podium_h * 0.5, 22.0));
  let d_podium_cornice = sd_box(vec3f(bp.x - 182.0, p.y - (podium_h - 0.55), bp.y), vec3f(18.55, 0.55, 22.55));
  let d_podium = min(d_podium_body, d_podium_cornice);

  let tower_h = 38.0 + bh2 * 30.0;
  let tz = bp.y + (bh - 0.5) * 18.0;
  let tw_z = 16.0 + bh * 6.0;
  let d_tower_body = sd_box(vec3f(bp.x - 224.0, p.y - tower_h * 0.5, tz), vec3f(20.0, tower_h * 0.5, tw_z));
  let crown_h = 4.2 + bh * 2.6;
  let d_tower_crown = sd_box(
    vec3f(bp.x - 224.0, p.y - (tower_h + crown_h * 0.5), tz),
    vec3f(14.5, crown_h * 0.5, tw_z * 0.74)
  );
  let d_tower = min(d_tower_body, d_tower_crown);

  return HitInfo(min(d_podium, d_tower), 8.0, wrapped_id + bh * 0.5);
}

// Watertight 3-sector perimeter shopping mall podiums & surrounding city tower blocks (ZERO ring-shaped SDF tearing!)
fn map_city_buildings(p: vec3f) -> HitInfo {
  let r_xz = length(p.xz);
  // Exact conservative signed bound outside all city geometry (podiums start at r >= 163.4m, crowns end at y <= 75.0m)
  let bldg_bound = max(161.5 - r_xz, p.y - 76.0);
  if (bldg_bound > 2.0) {
    return HitInfo(bldg_bound + 0.6, 8.0, 0.0);
  }

  let ang = atan2(p.z, p.x);
  let n_blocks = 20.0;
  let sec = TAU / n_blocks;
  let b_id0 = floor(ang / sec + 0.5);
  var best = HitInfo(1e5, 8.0, 0.0);
  for (var s_off: i32 = -1; s_off <= 1; s_off = s_off + 1) {
    let cand = eval_city_sector(p, b_id0 + f32(s_off), sec);
    if (cand.d < best.d) {
      best = cand;
    }
  }
  return best;
}

// Combined scene SDF (100% Lipschitz-continuous across every region boundary!)
fn map_scene(p: vec3f, t: f32) -> HitInfo {
  var best = HitInfo(p.y, 6.0, 0.0);

  let tree = map_christmas_tree(p, t);
  if (tree.d < best.d) { best = tree; }

  let ped = map_pedestrians(p, t);
  if (ped.d < best.d) { best = ped; }

  let bldg = map_city_buildings(p);
  if (bldg.d < best.d) { best = bldg; }

  // Festive plaza lamp posts ringing r = 72m (with conservative shell bound!)
  let r_xz = length(p.xz);
  let lamp_shell = max(abs(r_xz - 72.0) - 0.65, p.y - 8.2);
  if (lamp_shell > 1.5) {
    if (lamp_shell + 0.4 < best.d) {
      best.d = lamp_shell + 0.4;
    }
  } else {
    let ang = atan2(p.z, p.x);
    let l_sec = TAU / 12.0;
    let l_id = floor((ang - l_sec * 0.5) / l_sec + 0.5);
    let lp = rot2_cp(p.xz, -(l_id + 0.5) * l_sec);
    let post = max(length(vec2f(lp.x - 72.0, lp.y)) - 0.16, abs(p.y - 3.6) - 3.6);
    let globe = length(vec3f(lp.x - 72.0, p.y - 7.4, lp.y)) - 0.45;
    if (post < best.d) { best = HitInfo(post, 5.0, 0.0); }
    if (globe < best.d) { best = HitInfo(globe, 4.0, 0.30); }
  }

  return best;
}

fn calc_normal(p: vec3f, t: f32, dist: f32) -> vec3f {
  // Sub-millimeter close-up (0.7mm) & razor-sharp distant (1.6cm at 220m) normal precision!
  let eps = clamp(dist * 0.000075, 0.0007, 0.016);
  let e = vec2f(eps, -eps);
  return normalize(
    e.xyy * map_scene(p + e.xyy, t).d +
    e.yyx * map_scene(p + e.yyx, t).d +
    e.yxy * map_scene(p + e.yxy, t).d +
    e.xxx * map_scene(p + e.xxx, t).d
  );
}

// Fast 3-tap SDF Ambient Occlusion for crisp ornament-on-foliage contact shadows & deep bough crevices at 8K
fn calc_ao(p: vec3f, n: vec3f, t: f32) -> f32 {
  var occ = 0.0;
  let h1 = 0.14;
  let h2 = 0.44;
  let h3 = 1.05;
  occ += (h1 - map_scene(p + n * h1, t).d) * 1.45;
  occ += (h2 - map_scene(p + n * h2, t).d) * 0.55;
  occ += (h3 - map_scene(p + n * h3, t).d) * 0.20;
  return clamp(1.0 - occ * 0.72, 0.16, 1.0);
}

// True 3D World-Space Depth-Occluded Snowfall Layer (Amanatides-Woo 3D grid DDA):
// Every snowflake is anchored to fixed 3D world coordinates around the Christmas tree `(0, 0, 0)` (zero camera attachment!),
// drifts gently downward in world `-Y`, is 100% occluded behind tree branches/ornaments (`s_hit < max_dist`),
// and is 100% stereo-consistent across Left & Right eyes in VR180, VR360, and Apple Spatial Video!
fn eval_world_snow_layer(
  ro: vec3f,
  rd: vec3f,
  max_dist: f32,
  t: f32,
  cell_size: f32,
  fall_vel: vec3f,
  max_range: f32,
  layer_seed: f32
) -> vec3f {
  let limit_d = min(max_dist, max_range);
  let start_d = 1.35; // keep >= 1.35m stereo comfort clearance from viewer's eyes in VR headsets
  if (limit_d <= start_d) {
    return vec3f(0.0);
  }

  let fall_off = fall_vel * t;
  let ro_g = (ro - fall_off) / cell_size;
  let p_start = ro_g + rd * (start_d / cell_size);

  var cell = floor(p_start);
  let step_dir = select(vec3f(-1.0), vec3f(1.0), rd >= vec3f(0.0));
  let pos_step = step(vec3f(0.0), rd);
  let inv_rd = 1.0 / max(abs(rd), vec3f(1e-5));
  var t_max_g = abs((cell + pos_step) - p_start) * inv_rd;

  var acc = vec3f(0.0);
  for (var i = 0; i < 16; i++) {
    let h0 = hash11(cell.x * 127.1 + cell.y * 311.7 + cell.z * 74.7 + layer_seed);
    if (h0 < 0.34) {
      let h1 = hash11(h0 * 43.7 + 1.9);
      let h2 = hash11(h0 * 91.3 + 5.3);
      let h3 = hash11(h0 * 157.9 + 9.1);
      // Bounded intra-cell breeze flutter in [0.16 .. 0.84]^3 so flakes never hop across cell boundaries
      let flutter = vec3f(
        sin(t * 0.95 + h1 * TAU + cell.y * 0.35),
        cos(t * 0.80 + h2 * TAU) * 0.45,
        cos(t * 0.90 + h3 * TAU + cell.x * 0.35)
      ) * 0.08;
      let local_c = vec3f(0.24 + h1 * 0.52, 0.24 + h2 * 0.52, 0.24 + h3 * 0.52) + flutter;
      let flake_world = (cell + local_c) * cell_size + fall_off;

      if (flake_world.y > 0.25 && flake_world.y < 108.0) {
        let r_w = length(flake_world.xz);
        let cone_r = tree_cone_radius(flake_world.y);
        let outside_core = (flake_world.y > 94.0) || (flake_world.y < 4.5) || (r_w > cone_r + 0.35);
        if (r_w < 138.0 && outside_core) {
          let to_flake = flake_world - ro;
          let s_hit = dot(to_flake, rd);
          if (s_hit > start_d && s_hit < limit_d) {
            let perp = to_flake - rd * s_hit;
            let d_perp = length(perp);
            // Real 1.4..2.6cm snow crystals up close, with subtle angular anti-aliasing floor at distance
            let r_flake = mix(0.014, 0.026, h3) + s_hit * 0.00034;
            if (d_perp < r_flake * 2.5) {
              let profile = exp(-(d_perp * d_perp) / max(r_flake * r_flake * 0.52, 1e-6));
              let range_fade = smoothstep(start_d, start_d + 1.1, s_hit)
                * (1.0 - smoothstep(max_range * 0.70, max_range, s_hit));
              let tree_warmth = exp(-max(r_w - cone_r, 0.0) * 0.14)
                * step(1.5, flake_world.y) * step(flake_world.y, 101.0);
              let tint = mix(
                vec3f(0.84, 0.91, 1.0),
                vec3f(1.0, 0.89, 0.66),
                tree_warmth * 0.62 * p_lights()
              );
              acc += tint * (profile * range_fade * 0.62);
            }
          }
        }
      }
    }

    let mask = vec3f(
      select(0.0, 1.0, (t_max_g.x <= t_max_g.y) && (t_max_g.x <= t_max_g.z)),
      select(0.0, 1.0, (t_max_g.y < t_max_g.x) && (t_max_g.y <= t_max_g.z)),
      select(0.0, 1.0, (t_max_g.z < t_max_g.x) && (t_max_g.z < t_max_g.y))
    );
    let next_d = start_d + min(t_max_g.x, min(t_max_g.y, t_max_g.z)) * cell_size;
    if (next_d >= limit_d) {
      break;
    }
    cell += step_dir * mask;
    t_max_g += inv_rd * mask;
  }
  return acc;
}

fn eval_world_snow(ro: vec3f, rd: vec3f, max_dist: f32, t: f32) -> vec3f {
  let s = p_snow();
  if (s <= 0.01) {
    return vec3f(0.0);
  }
  // Two nested world-anchored 3D snow grids: near-to-mid 3.0m cells (out to 36m) + plaza-wide 6.4m cells (out to 78m)
  let near_snow = eval_world_snow_layer(ro, rd, max_dist, t, 3.0, vec3f(0.26, -1.55, 0.18), 36.0, 17.3);
  let mid_snow  = eval_world_snow_layer(ro, rd, max_dist, t, 6.4, vec3f(-0.22, -1.32, 0.24), 78.0, 89.7);
  return (near_snow + mid_snow * 0.85) * s;
}

// Vibrant 8-color festive gift-wrap & ornament palette (rich joyful holiday variety!)
fn bauble_palette(seed: f32) -> vec3f {
  let u = fract(seed * 1.37);
  if (u < 0.16) { return vec3f(0.86, 0.07, 0.13); } // festive ruby crimson
  if (u < 0.30) { return vec3f(0.08, 0.40, 0.90); } // royal sapphire blue
  if (u < 0.44) { return vec3f(0.06, 0.68, 0.72); } // Tiffany turquoise teal
  if (u < 0.58) { return vec3f(0.56, 0.18, 0.82); } // amethyst violet
  if (u < 0.72) { return vec3f(0.06, 0.58, 0.28); } // emerald forest green
  if (u < 0.84) { return vec3f(0.88, 0.18, 0.50); } // berry rose-magenta
  if (u < 0.93) { return vec3f(0.94, 0.42, 0.10); } // warm holiday tangerine
  return vec3f(0.98, 0.78, 0.28);                   // 24K champagne gold
}

fn eval_winter_sky(rd: vec3f, t: f32) -> vec3f {
  let elev = clamp(rd.y, 0.0, 1.0);
  var sky = mix(vec3f(0.030, 0.044, 0.094), vec3f(0.007, 0.011, 0.034), pow(elev, 0.55));
  let horizon = exp(-abs(rd.y) * 9.0);
  sky += vec3f(0.10, 0.075, 0.055) * horizon;

  let star_uv = rd.xz / max(rd.y + 0.25, 0.25) * 88.0;
  let star_grid = floor(star_uv);
  let star_f = fract(star_uv) - vec2f(0.5);
  let sh = hash11(star_grid.x * 127.1 + star_grid.y * 311.7);
  if (sh > 0.965 && rd.y > 0.08) {
    let jitter = vec2f(hash11(sh * 41.3) - 0.5, hash11(sh * 83.7) - 0.5) * 0.55;
    let d2 = dot(star_f - jitter, star_f - jitter);
    let tw = 0.55 + 0.45 * sin(t * 2.5 + sh * 90.0);
    sky += vec3f(0.78, 0.88, 1.0) * exp(-d2 * 95.0) * smoothstep(0.965, 0.995, sh) * tw * 1.1;
  }
  return sky;
}

// Clean, realistic matte evergreen spruce foliage & soft snow-cap shading (zero binocular shimmer or sub-pixel noise!)
fn shade_pine(p: vec3f, n: vec3f, v_cyc: vec3f, aux: f32, t: f32) -> vec3f {
  let ang = atan2(p.z, p.x);
  let h_norm = clamp((p.y - 5.2) / 87.6, 0.0, 1.0);
  // Subtle macro-scale foliage color variation across boughs (low-frequency only -> 100% identical in Left & Right eyes!)
  let bough_tone = 0.88 + 0.24 * (0.5 + 0.5 * sin(ang * 24.0 + p.y * 2.4));
  let pine_deep = vec3f(0.008, 0.062, 0.026) * bough_tone;
  let pine_fresh = vec3f(0.028, 0.205, 0.086) * bough_tone;

  // Clean, smooth snow cushions resting on upper bough crests
  let snow_wave = 0.5 + 0.5 * sin(p.x * 3.5 + cos(p.z * 3.2) * 1.5);
  let snow_mask = smoothstep(0.58 + snow_wave * 0.10, 0.84, n.y) * smoothstep(0.70, 0.14, aux) * p_snow();
  let albedo = mix(
    mix(pine_fresh, pine_deep, aux),
    vec3f(0.86, 0.92, 0.99),
    clamp(snow_mask * 0.36, 0.0, 0.44)
  );

  let to_star = normalize(vec3f(0.0, 98.5, 0.0) - p);
  let diff_star = max(dot(n, to_star), 0.0);
  let sky_fill = 0.34 + 0.38 * max(n.y, 0.0);
  let soft_rim = pow(1.0 - max(dot(n, v_cyc), 0.0), 3.0);

  let inner_glow = (0.35 + 0.65 * (0.5 + 0.5 * sin(p.y * 1.6 + ang * 6.0 + t * 0.9))) * p_lights();
  let warm_bleed = vec3f(1.0, 0.66, 0.22) * (0.06 + 0.08 * (1.0 - h_norm * 0.35)) * inner_glow;

  var col = albedo * (vec3f(0.34, 0.50, 0.70) * sky_fill + vec3f(1.0, 0.88, 0.66) * (diff_star * 0.68 + 0.26 * p_lights()));
  col += warm_bleed + vec3f(0.68, 0.80, 0.90) * soft_rim * 0.06;
  return col;
}

fn shade_building(p: vec3f, n: vec3f, aux: f32) -> vec3f {
  let b_id = floor(aux + 1e-4);
  let bh = clamp((aux - b_id) * 2.0, 0.0, 1.0);
  let base_wall = mix(vec3f(0.052, 0.062, 0.088), vec3f(0.085, 0.080, 0.096), bh);
  let to_tree = normalize(vec3f(0.0, 44.0, 0.0) - p);
  let tree_lit = max(dot(n, to_tree), 0.0);
  var col = base_wall * (0.45 + 0.55 * max(n.y, 0.0)) + vec3f(0.32, 0.22, 0.10) * tree_lit * 0.48 * p_lights();

  if (abs(n.y) < 0.45) {
    // Project onto the winning building block's exact orthogonal local wall axes (zero sector-seam tearing!)
    let sec = TAU / 20.0;
    let b_ang = b_id * sec;
    let bp = rot2_cp(p.xz, -b_ang);
    let nb = rot2_cp(n.xz, -b_ang);
    let wall_x = select(bp.y, bp.x, abs(nb.y) > abs(nb.x));

    let u = fract(wall_x / 3.6);
    let v = fract(p.y / 3.6);
    let w_cell = vec2f(floor(wall_x / 3.6) + b_id * 37.0, floor(p.y / 3.6));
    let wh = hash11(w_cell.x * 73.1 + w_cell.y * 191.7 + bh * 31.0);
    // Smooth anti-aliased architectural mullions & window frames
    let in_win = smoothstep(0.15, 0.20, u) * (1.0 - smoothstep(0.80, 0.85, u))
      * smoothstep(0.19, 0.24, v) * (1.0 - smoothstep(0.76, 0.81, v));

    if (p.y < 6.5 && p.y > 0.6) {
      let shop_glass = smoothstep(0.10, 0.15, u) * (1.0 - smoothstep(0.85, 0.90, u)) * step(0.10, fract(p.y / 6.0));
      col += vec3f(1.0, 0.78, 0.46) * shop_glass * 0.82;
    } else if (wh > 0.54) {
      let win_col = mix(vec3f(1.0, 0.80, 0.48), vec3f(0.68, 0.84, 1.0), smoothstep(0.75, 0.96, wh));
      col += win_col * in_win * (0.44 + 0.36 * wh);
    }
  }
  return col;
}

struct CameraPose {
  pos: vec3f,
  fwd: vec3f,
  right: vec3f,
  up: vec3f,
  ipd_scale: f32,
};

// 4-Act Human-Speed Immersive Camera Choreography over 44-second cycle (~3.0..3.8 m/s human jogging speed!):
//   0.0 .. 14.5s: Act I–II — Walking/Jogging Through the Plaza Crowd at 1.72m Human Eye Level (r: 72m -> 28.5m, ~3.0 m/s)
//  14.5 .. 20.5s: Act III  — Intimate Base Promenade Past Giant Bow-Tied Gift Boxes (y: 1.72m -> 6.8m, ~2.2 m/s)
//  20.5 .. 41.5s: Act IV   — Steady, Gentle Ascent Up the 100m Tree Past Gifts & 5-Point Stars (y: 6.8m -> 95.4m, ~3.8 m/s, minimal rotation!)
//  41.5 .. 44.0s: Summit   — Calm Hover Before the 100m Bethlehem Star (100% plumb-vertical horizon `pitch = 0` in VR!)
fn compute_journey_camera(t_raw: f32, is_spherical_vr: bool) -> CameraPose {
  // 52s continuous loop in live browser; 0..44s is the complete 4-act plaza-to-100m-summit journey for 44s video exports!
  let loop_t = fract(max(t_raw, 0.0) / 52.0) * 52.0;
  let return_w = smoother01((loop_t - 44.5) / 7.0);
  let u = mix(min(loop_t, 44.0), 0.0, return_w);

  let w_walk    = smoother01(u / 14.8);             // 0..14.8s: jogging through the plaza crowd at 1.72m eye height
  let w_closeup = smoother01((u - 13.8) / 7.2);     // 13.8..21.0s: browsing the marble plinth & lower boughs
  let w_climb   = smoother01((u - 19.8) / 21.8);    // 19.8..41.6s: calm running-pace ascent up the 100m tree (no fast spin!)
  let w_summit  = smoother01((u - 38.5) / 4.5);     // 38.5..43.0s: settling calmly before the 100m Bethlehem Star

  // Gentle, non-dizzying azimuth drift: straight through crowd (0..14s), +16° browse at base, +43° total over 22s climb (~2°/s!)
  let az = w_closeup * 0.28 + w_climb * 0.75;

  // Height y(u): starts at true 1.72m human eye height right inside the crowd!
  let y_start = select(3.2, 1.72, is_spherical_vr);
  let y_base  = mix(y_start, 6.8, w_closeup);
  let y_climb = mix(y_base, 95.4, w_climb);

  // Radius r(u):
  // Crowd walk: 72m -> 28.8m (~3.0 m/s) -> Base browse: 27.0m -> Climb: hugs cone_radius(y) + 6.4m (VR) / 8.8m (2D),
  // opening smoothly to 11.4m (VR) / 16.5m (2D) at the 100m Bethlehem Star!
  let r_start = select(112.0, 72.0, is_spherical_vr);
  let r_near_plaza = select(34.5, 28.8, is_spherical_vr);
  let r_base_target = select(30.5, 27.0, is_spherical_vr);
  let r_plaza = mix(r_start, r_near_plaza, w_walk);
  let r_base  = mix(r_plaza, r_base_target, w_closeup);
  let cone_here = tree_cone_radius(y_climb);
  let climb_clear = select(mix(8.8, 16.5, w_summit), mix(6.4, 11.4, w_summit), is_spherical_vr);
  let r_climb = cone_here + climb_clear;
  let cam_r = mix(r_base, r_climb, smoother01((u - 18.8) / 3.6));

  let pos = vec3f(sin(az) * cam_r, y_climb, cos(az) * cam_r);

  // Look direction:
  // Always keep the tree's central vertical axis `(0, y, 0)` centered in front (only a subtle 10° lead mid-climb,
  // returning to 100% pure radial `inward_dir` at summit so looking down shows the tree dropping straight beneath the star!)
  let inward_dir = normalize(vec3f(-pos.x, 0.0, -pos.z));
  let tangent_dir = normalize(vec3f(cos(az), 0.0, -sin(az)));
  let gentle_lead = 0.18 * sin(w_climb * PI) * (1.0 - w_summit);
  let horiz_look_dir = normalize(inward_dir + tangent_dir * gentle_lead);

  // CRITICAL VR GRAVITY ALIGNMENT:
  // In VR180 / VR360 (`is_spherical_vr == true`), `pitch` MUST be strictly 0.0 (`cam.up == (0, 1, 0)`) at EVERY frame!
  // Any non-zero camera pitch tilts the virtual world's vertical Y axis away from real-world gravity when looking down!
  var pitch = 0.0;
  if (!is_spherical_vr) {
    let p_far = 0.22;
    let p_near = mix(p_far, 0.15, w_walk);
    let p_up = mix(p_near, 0.18, w_climb);
    pitch = mix(p_up, 0.0, w_summit);
  }

  let cp = cos(pitch);
  let sp = sin(pitch);
  let fwd = normalize(horiz_look_dir * cp + vec3f(0.0, sp, 0.0));
  let right = normalize(cross(fwd, vec3f(0.0, 1.0, 0.0)));
  let up = normalize(cross(right, fwd));

  // Natural life-size human stereo IPD (65mm = 0.0036 * 18.0 world IPD) throughout crowd walk & tree climb!
  let ipd_s = mix(0.0042, 0.0036, smoother01((u - 6.0) / 6.0));

  return CameraPose(pos, fwd, right, up, ipd_s);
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

  let abs_vr = abs(frame.vr180_mode);
  let is_spherical_vr = (abs_vr > 0.5) && (abs_vr < 2.5);
  let cam = compute_journey_camera(t, is_spherical_vr);

  let local_x = dot(ray.dir, frame.rightward);
  let local_y = dot(ray.dir, frame.upward);
  let local_z = dot(ray.dir, frame.forward);
  let rd = normalize(local_x * cam.right + local_y * cam.up + local_z * cam.fwd);

  let eye_delta = ray.origin - frame.camera_position;
  let eye_lx = dot(eye_delta, frame.rightward);
  let eye_ly = dot(eye_delta, frame.upward);
  let eye_lz = dot(eye_delta, frame.forward);
  let ro = cam.pos + (eye_lx * cam.right + eye_ly * cam.up + eye_lz * cam.fwd) * cam.ipd_scale;

  var dist = 0.08;
  var hit = false;
  var info = HitInfo(0.0, 0.0, 0.0);
  var star_glow = vec3f(0.0);
  var tree_halo = vec3f(0.0);

  // Volumetric 100m Bethlehem Star corona (attenuated gently when camera climbs right up to the star so facets stay crisp!)
  let to_topper = vec3f(0.0, 96.6, 0.0) - ro;
  let dist_to_star = length(to_topper);
  let corona_fade = smoothstep(8.0, 32.0, dist_to_star) * 0.72 + 0.28;
  let t_top = max(dot(to_topper, rd), 0.0);
  let closest_top = to_topper - rd * t_top;
  let d_top_ray = length(closest_top);
  star_glow += vec3f(1.0, 0.84, 0.40) * exp(-d_top_ray * 0.22) * 0.38 * corona_fade * p_lights();
  star_glow += vec3f(1.0, 0.95, 0.80) * exp(-d_top_ray * 0.75) * 0.65 * corona_fade * p_lights();

  // Subtle upward plinth floodlight Tyndall cones around base
  let to_base = vec3f(0.0, 14.0, 0.0) - ro;
  let t_base = max(dot(to_base, rd), 0.0);
  let p_cone = ro + rd * t_base;
  let base_beam = exp(-abs(length(p_cone.xz) - 22.5) * 0.16) * exp(-max(p_cone.y, 0.0) * 0.055) * step(0.0, p_cone.y);
  star_glow += vec3f(1.0, 0.76, 0.36) * base_beam * 0.14 * p_lights();

  for (var i = 0; i < 380; i++) {
    let p = ro + rd * dist;
    info = map_scene(p, t);

    // Tight pinpoint jewel corona strictly within 0.36m of emissive bulbs (never smears haze onto neighboring pine needles!)
    if (info.mat > 3.5 && info.mat < 4.5 && info.d < 0.38) {
      let shimmer = 0.76 + 0.24 * sin(t * 4.8 + info.aux * 27.0);
      let h_tint = select(vec3f(1.0, 0.80, 0.38), vec3f(0.78, 0.92, 1.0), info.aux > 0.80);
      tree_halo += h_tint * exp(-max(info.d, 0.0) * 11.5) * 0.0052 * shimmer * p_lights();
    }

    // Ultra-high-precision 8K surface hit threshold (0.5mm up close -> 1.1cm at 250m skyline!)
    let hit_eps = clamp(dist * 0.000045, 0.0005, 0.011);
    if (info.d < hit_eps) {
      hit = true;
      break;
    }
    if (dist > 360.0) { break; }
    dist += info.d * 0.56;
  }

  let sky_col = eval_winter_sky(rd, t) + particles * 0.0;
  var col = sky_col + star_glow + tree_halo;

  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t, dist);
    let ao = select(1.0, calc_ao(p, n, t), dist < 155.0 && info.mat < 5.5);
    // Cyclopean (between-eyes) view direction eliminates 100% of left/right eye metallic/specular binocular rivalry in VR!
    let v_cyc = normalize(cam.pos - p);
    let fres = pow(1.0 - max(dot(n, v_cyc), 0.0), 3.5);
    let l_star = normalize(vec3f(0.0, 98.5, 0.0) - p);
    let l_key = normalize(vec3f(0.38, 0.72, 0.58));

    if (info.mat < 1.5) {
      // 1. Clean, plush, realistic 3D spruce boughs with soft crevice AO
      col = shade_pine(p, n, v_cyc, info.aux, t) * (0.30 + 0.70 * ao);
    } else if (info.mat < 2.5) {
      // 2. Satin ribbons, pearl swags, bells, gift bows & faceted 24K gold stars (stereo-locked satin luster!)
      let is_crimson = info.aux > 0.85;
      let is_silver = (info.aux > 0.65) && (info.aux <= 0.85);
      let is_star_gold = abs(info.aux - 0.38) < 0.05;
      var base_c = vec3f(0.98, 0.78, 0.30);
      if (is_crimson) { base_c = vec3f(0.80, 0.07, 0.12); }
      else if (is_silver) { base_c = vec3f(0.90, 0.93, 0.98); }

      let refl_c = reflect(-v_cyc, n);
      let env_c = eval_winter_sky(refl_c, t) + vec3f(0.95, 0.78, 0.42) * smoothstep(-0.25, 0.65, refl_c.y) * 0.42;
      let key_dir = select(normalize(l_star * 0.6 + l_key * 0.4), l_key, is_star_gold);
      let h_vec = normalize(key_dir + v_cyc);
      // Smooth satin specular exponent (32..38 instead of 96..140) -> warm natural luster with zero binocular flicker!
      let spec = pow(max(dot(n, h_vec), 0.0), select(36.0, 22.0, is_crimson));
      let diff = (0.30 + 0.70 * max(dot(n, key_dir), 0.0)) * (0.48 + 0.52 * ao);
      let star_emissive = select(vec3f(0.0), vec3f(0.75, 0.52, 0.16) * (0.60 + 0.55 * abs(dot(n, v_cyc))), is_star_gold);
      col = base_c * diff + env_c * select(0.28, 0.10, is_crimson) * ao + vec3f(1.0, 0.94, 0.80) * (spec * 0.85 + fres * 0.30) + star_emissive;
    } else if (info.mat < 3.5) {
      // 3. Striped Peppermint / Spearmint Candy Canes (aux >= 1.9) OR Smooth Satin Multi-Color Ornaments (aux < 1.5)
      let refl_c = reflect(-v_cyc, n);
      let light_d = normalize(l_star * 0.55 + l_key * 0.45);
      let h_vec = normalize(light_d + v_cyc);
      if (info.aux >= 1.9) {
        let is_mint_green = info.aux >= 2.95;
        let phase = fract(info.aux);
        let stripe = smoothstep(-0.06, 0.06, sin(phase * TAU));
        let stripe_hue = select(vec3f(0.86, 0.06, 0.10), vec3f(0.06, 0.62, 0.28), is_mint_green);
        let cane_c = mix(vec3f(0.96, 0.97, 1.0), stripe_hue, stripe);
        let spec = pow(max(dot(n, h_vec), 0.0), 38.0);
        let diff = (0.38 + 0.62 * max(dot(n, light_d), 0.0)) * (0.50 + 0.50 * ao);
        col = cane_c * diff + vec3f(1.0, 0.97, 0.92) * (spec * 0.78 + fres * 0.24);
      } else {
        let b_col = bauble_palette(info.aux);
        let env_refl = eval_winter_sky(refl_c, t) * 1.1
          + vec3f(0.95, 0.76, 0.38) * smoothstep(-0.20, 0.65, refl_c.y) * 0.38;
        let spec = pow(max(dot(n, h_vec), 0.0), 42.0);
        let diff = (0.28 + 0.72 * max(dot(n, light_d), 0.0)) * (0.48 + 0.52 * ao);
        col = b_col * diff + env_refl * (0.22 + 0.42 * fres) * ao + vec3f(1.0, 0.97, 0.90) * spec * 0.95;
      }
    } else if (info.mat < 4.5) {
      // 4. Emissive Bethlehem Star / Hanging 5-Pointed Golden Stars / Crystal Snowflakes / Icicle Tubes / Fairy Bulbs
      let tw = 0.80 + 0.20 * sin(t * 4.2 + info.aux * 43.0 + p.y * 0.4);
      if (info.aux > 1.15) {
        let cascade = pow(1.0 - fract(info.aux - 1.2), 2.2);
        col = mix(vec3f(0.48, 0.72, 1.10), vec3f(2.05, 2.30, 2.65), cascade) * p_lights();
      } else if (info.aux > 0.94) {
        // Luminous 5-Pointed Hanging Christmas Stars & Bethlehem Star Rays!
        let facet_glint = 0.78 + 0.36 * abs(dot(n, v_cyc));
        col = vec3f(2.35, 1.76, 0.68) * facet_glint * tw;
      } else if (info.aux > 0.86) {
        col = vec3f(2.65, 2.50, 2.15) * (0.85 + 0.20 * fres);
      } else if (info.aux > 0.80) {
        let ice_core = pow(max(dot(n, v_cyc), 0.0), 2.5);
        col = (mix(vec3f(1.35, 1.80, 2.35), vec3f(2.15, 1.90, 1.30), fres) + vec3f(0.6, 0.78, 0.95) * ice_core) * tw;
      } else {
        let filament = pow(max(dot(n, v_cyc), 0.0), 3.5);
        let warm_tint = mix(vec3f(1.75, 1.16, 0.38), vec3f(1.55, 1.82, 2.15), smoothstep(0.58, 0.72, info.aux));
        col = (warm_tint * (0.58 + 0.75 * filament) + vec3f(0.95, 0.82, 0.60) * pow(filament, 2.0)) * tw * p_lights();
      }
    } else if (info.mat < 5.5) {
      // 5. Octagonal Marble Plinth & Vibrant Multi-Color Hanging / Plinth Gift Boxes!
      let is_gift = info.aux > 0.1;
      let marble_vein = 0.88 + 0.24 * sin(p.x * 1.3 + sin(p.z * 1.7) * 1.5);
      let base_m = select(vec3f(0.085, 0.092, 0.12) * marble_vein, bauble_palette(info.aux), is_gift);
      let light_d = normalize(l_star * 0.55 + l_key * 0.45);
      let diff = (0.34 + 0.66 * max(dot(n, light_d), 0.0)) * (0.48 + 0.52 * ao);
      let h_vec = normalize(light_d + v_cyc);
      let spec = pow(max(dot(n, h_vec), 0.0), select(48.0, 24.0, is_gift));
      col = base_m * diff + vec3f(1.0, 0.90, 0.72) * (spec * 0.48 + fres * 0.18) * ao;
    } else if (info.mat < 6.5) {
      // 6. Wet Polished Granite Plaza Floor with Festive Tree Reflections & Golden Rings
      let r_p = length(p.xz);
      let ang_p = atan2(p.z, p.x);
      let ring_line = smoothstep(0.04, 0.10, abs(fract(r_p / 5.5) - 0.5));
      let radial_line = smoothstep(0.02, 0.06, abs(fract(ang_p / (TAU / 32.0)) - 0.5));
      let tile_mask = ring_line * radial_line;
      let stone_albedo = mix(vec3f(0.024, 0.028, 0.040), vec3f(0.050, 0.056, 0.072), tile_mask);

      let tree_pool = exp(-r_p * 0.017) * 1.05 * p_lights();
      // Fine polished-granite micro-grain normal (eliminates artificial 7m wavy floor ripples!)
      let micro_gx = sin(p.x * 13.0 + cos(p.z * 11.0)) * 0.0028;
      let micro_gz = cos(p.z * 14.0 + sin(p.x * 12.0)) * 0.0028;
      let refl = reflect(rd, normalize(vec3f(micro_gx, 1.0, micro_gz)));
      let refl_to_tree = vec3f(0.0, 46.0, 0.0) - p;
      let refl_t = max(dot(refl_to_tree, refl), 0.0);
      let refl_closest = p + refl * refl_t;
      let refl_cone_r = tree_cone_radius(clamp(refl_closest.y, 5.2, 93.0));
      let in_tree_refl =
        smoothstep(refl_cone_r + 7.5, refl_cone_r - 3.5, length(refl_closest.xz)) *
        step(4.0, refl_closest.y) * step(refl_closest.y, 98.0);
      let refl_twinkle = 0.72 + 0.28 * sin(refl_closest.y * 2.2 + atan2(refl_closest.z, refl_closest.x) * 12.0 + t * 2.2);
      let tree_refl_col = mix(vec3f(0.09, 0.26, 0.11), vec3f(0.92, 0.62, 0.22), 0.58 * refl_twinkle) * in_tree_refl * p_lights();

      let star_refl_d = length((vec3f(0.0, 96.6, 0.0) - p) - refl * max(dot(vec3f(0.0, 96.6, 0.0) - p, refl), 0.0));
      let star_refl = vec3f(1.35, 0.98, 0.44) * exp(-star_refl_d * 0.18) * p_lights();

      let wet_fres = 0.18 + 0.66 * fres;
      col = stone_albedo * (0.45 + tree_pool * vec3f(1.0, 0.74, 0.36))
        + (tree_refl_col + star_refl + eval_winter_sky(refl, t)) * wet_fres * 0.68;

      let led_ring = exp(-abs(r_p - 34.0) * 4.5) + exp(-abs(r_p - 56.0) * 4.5) + exp(-abs(r_p - 86.0) * 4.5);
      col += vec3f(1.0, 0.76, 0.36) * led_ring * 0.45 * p_lights();
    } else if (info.mat < 7.5) {
      // 7. Strolling plaza pedestrians in colorful winter coats (navy, camel, burgundy, forest, cream)
      var coat = vec3f(0.10, 0.14, 0.24);
      if (info.aux > 0.78) { coat = vec3f(0.46, 0.32, 0.18); }
      else if (info.aux > 0.56) { coat = vec3f(0.42, 0.10, 0.14); }
      else if (info.aux > 0.34) { coat = vec3f(0.10, 0.26, 0.18); }
      else if (info.aux > 0.18) { coat = vec3f(0.48, 0.44, 0.40); }
      let diff = 0.32 + 0.68 * max(dot(n, l_star), 0.0);
      col = coat * diff + vec3f(1.0, 0.78, 0.42) * fres * 0.28 * p_lights();
    } else if (info.mat < 8.5) {
      // 8. Low-precision surrounding mall storefronts & city skyline
      col = shade_building(p, n, info.aux);
    } else {
      // 9. Rich mahogany inner tree trunk wrapped with fine spiral warm-gold fairy-light strands (never a flat orange block!)
      let ang_t = atan2(p.z, p.x);
      let bark_grain = 0.75 + 0.25 * sin(ang_t * 36.0 + sin(p.y * 4.0) * 1.5);
      let bark_col = vec3f(0.055, 0.028, 0.014) * bark_grain * (0.35 + 0.65 * max(dot(n, l_star), 0.0));
      let strand_wave = abs(fract(p.y * 0.65 + ang_t / TAU * 3.0) - 0.5);
      let strand_dots = smoothstep(0.07, 0.015, strand_wave) * (0.55 + 0.45 * sin(ang_t * 24.0 + p.y * 5.0 + t * 2.4));
      col = bark_col + vec3f(1.45, 0.96, 0.36) * strand_dots * p_lights();
    }

    // Lighter atmospheric haze so distant 8K tree needles & ornaments retain crisp contrast across the plaza!
    let fog = 1.0 - exp(-dist * 0.0014);
    let fog_col = mix(vec3f(0.024, 0.032, 0.064), vec3f(0.068, 0.052, 0.040), exp(-max(p.y, 0.0) * 0.03));
    col = mix(col, fog_col, clamp(fog, 0.0, 0.68));
    col += tree_halo + star_glow * 0.26;
  }

  // True 3D world-anchored, depth-occluded snowfall around the 100m tree & plaza (never glued to the camera!)
  let occ_dist = select(350.0, dist, hit);
  col += eval_world_snow(ro, rd, occ_dist, t);
  return vec4f(max(col, vec3f(0.0)), 1.0);
}
