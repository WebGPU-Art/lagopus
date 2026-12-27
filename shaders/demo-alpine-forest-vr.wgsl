// Lagopus High-Precision Stereoscopic VR180 / Spatial Forest & Eroded Alpine Terrain Shader
// Demo: `:alpine-forest-vr` ("万顷林海光追穿行 VR")
//
// Algorithmic reference:
//   NVIDIA HPG 2026 — "Real-time Path Tracing of Massive Dynamic Foliage" (`nvpro-samples/vk_forest_ray_tracing`,
//   van Antwerpen, Biddulph, Gautron, Kubisch, Schmid, Stich, DOI: 10.1145/3820021):
//   1. Adaptive Multi-Band Eroded Terrain (`TerrainVk` / `terrainBandFade` + `LAZ` cliff-to-rock slope split)
//   2. Motion-Aware 2D Wind & Bone Sway (`ommlod_skeleton`: w_inf = w/(w+2), trunk cantilever + branch flutter)
//   3. Bake-vs-Flatten Hybrid Geometry:
//        - `Flatten` Opaque Woody Skeleton: deeply furrowed trunks + explicit 3D tapered primary woody boughs & birch forks
//        - `Bake` True Procedural OMM (Opacity Micromap) Micro-Card Tracer: 2-level hierarchical DDA intersecting
//          sub-centimeter herringbone pine-needle shoots & serrated 3-leaf birch/aspen sprigs with analytic edge-AA
//          and true transparent air-gap pass-through (revealing interior branches, shaded leaves & sky behind!)
//   4. 3-State Forest Hierarchy: Near `INDIVIDUAL OMM` (0..108m) -> Mid `GEOMETRY` (96..176m) -> Far `HEIGHTMAP` (135..2250m)
//   5. `Veil` Canopy-Shadowed Volumetric God-Rays + Two-Sided Chlorophyll Subsurface Transmittance & Creek Reflection

#import optics::frame
#import optics::params
#import optics::math
#import optics::sdf

struct Particle {
  pos: vec4f,
  vel: vec4f,
};

@group(1) @binding(0) var<storage, read> particles_in: array<Particle>;
@group(1) @binding(1) var<storage, read_write> particles_out: array<Particle>;
@group(2) @binding(0) var scene_sampler: sampler;
@group(2) @binding(1) var scene_tex: texture_2d<f32>;

// Material IDs
const MAT_SKY: f32        = 0.0;
const MAT_TERRAIN: f32    = 1.0;
const MAT_WATER: f32      = 2.0;
const MAT_BARK_FIR: f32   = 3.0;
const MAT_NEEDLE_FIR: f32 = 4.0;
const MAT_BARK_BIRCH: f32 = 5.0;
const MAT_LEAF_BIRCH: f32 = 6.0;
const MAT_ROCK_MOSS: f32  = 7.0;
const MAT_FERN: f32       = 8.0;
const MAT_TWIG: f32       = 9.0;

const WATER_LEVEL: f32 = 0.18;
const TREE_CELL: f32   = 8.8;   // Each staggered layer holds 1 full tree strictly inside its 8.8m cell
const HALF_CELL: f32   = 4.4;   // Two staggered layers -> 6.22m diagonal average tree spacing!

// ============================================================================
// 1. Winding Valley River, Analytical Noise & Multi-Band Eroded Terrain
// ============================================================================
fn smoother01(x: f32) -> f32 {
  let u = clamp(x, 0.0, 1.0);
  return u * u * u * (u * (u * 6.0 - 15.0) + 10.0);
}

fn river_center_x(z: f32) -> f32 {
  return 18.5 * sin(z * 0.013) + 7.2 * cos(z * 0.029);
}

fn hash33(p: vec3f) -> vec3f {
  var q = fract(p * vec3f(0.1031, 0.1030, 0.0973));
  q += dot(q, q.yxz + 33.33);
  return fract((q.xxy + q.yxx) * q.zyx);
}

// Analytical 2D value noise with exact analytic gradient `(val, dval/dx, dval/dz)`
fn noise2d_grad(p: vec2f) -> vec3f {
  let i = floor(p);
  let f = fract(p);
  let u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  let du = 30.0 * f * f * (f * (f - 2.0) + 1.0);

  let a = hash21(i + vec2f(0.0, 0.0));
  let b = hash21(i + vec2f(1.0, 0.0));
  let c = hash21(i + vec2f(0.0, 1.0));
  let d = hash21(i + vec2f(1.0, 1.0));

  let k0 = a;
  let k1 = b - a;
  let k2 = c - a;
  let k3 = a - b - c + d;

  let val = k0 + k1 * u.x + k2 * u.y + k3 * u.x * u.y;
  let gx = du.x * (k1 + k3 * u.y);
  let gz = du.y * (k2 + k3 * u.x);
  return vec3f(val * 2.0 - 1.0, gx * 2.0, gz * 2.0);
}

fn noise3d_fast(p: vec3f) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  let n000 = hash31(i + vec3f(0.0, 0.0, 0.0));
  let n100 = hash31(i + vec3f(1.0, 0.0, 0.0));
  let n010 = hash31(i + vec3f(0.0, 1.0, 0.0));
  let n110 = hash31(i + vec3f(1.0, 1.0, 0.0));
  let n001 = hash31(i + vec3f(0.0, 0.0, 1.0));
  let n101 = hash31(i + vec3f(1.0, 0.0, 1.0));
  let n011 = hash31(i + vec3f(0.0, 1.0, 1.0));
  let n111 = hash31(i + vec3f(1.0, 1.0, 1.0));
  let nx00 = mix(n000, n100, u.x);
  let nx10 = mix(n010, n110, u.x);
  let nx01 = mix(n001, n101, u.x);
  let nx11 = mix(n011, n111, u.x);
  let nxy0 = mix(nx00, nx10, u.y);
  let nxy1 = mix(nx01, nx11, u.y);
  return mix(nxy0, nxy1, u.z) * 2.0 - 1.0;
}

// Paper Section 5.2: `terrainBandFade` — attenuates displacement bands before Nyquist limit
fn terrain_band_fade(ray_dist: f32, wavelength_m: f32) -> f32 {
  return 1.0 - smoothstep(wavelength_m * 165.0, wavelength_m * 480.0, ray_dist);
}

fn eval_terrain_upper_bound(xz: vec2f, ray_dist: f32) -> f32 {
  let adx = abs(xz.x - river_center_x(xz.y));
  let shore_berm = 0.34 * exp(-pow((adx - 5.2) / 2.2, 2.0));
  let forest_bench = 1.24 * smoothstep(3.0, 10.5, adx) + 0.055 * pow(max(adx - 11.0, 0.0), 1.38);
  let mountain_wall = 0.0018 * pow(max(adx - 68.0, 0.0), 2.08);
  let valley_amp_mask = mix(0.035, 1.0, smoothstep(5.0, 62.0, adx));
  return shore_berm + forest_bench + mountain_wall + 42.2 * valley_amp_mask + 0.25 + select(0.0, 18.0, ray_dist > 132.0);
}

// Paper Section 4.2 & 4.3: `GROUP_STATE_HEIGHTMAP` Far-Field Conifer Canopy Stamp (104m .. 2250m)
// Seamlessly overlaps near OMM micro-card trees (0..136m) so there is zero gap or transition band!
fn eval_far_canopy_stamp(xz: vec2f, base_h: f32, grad_mag: f32, ray_dist: f32) -> f32 {
  let stamp_in = smoothstep(104.0, 142.0, ray_dist) * (1.0 - smoothstep(1050.0, 2250.0, ray_dist));
  if (stamp_in <= 0.001) {
    return 0.0;
  }
  let d_riv = abs(xz.x - river_center_x(xz.y));
  let river_mask = smoothstep(4.8, 9.5, d_riv);
  let timberline = 1.0 - smoothstep(152.0, 210.0, base_h);
  let cliff_mask = 1.0 - smoothstep(1.35, 2.35, grad_mag);
  let forest_cov = stamp_in * river_mask * timberline * cliff_mask * clamp(p_foliage_density(), 0.5, 1.5);
  if (forest_cov <= 0.002) {
    return 0.0;
  }

  let uv1 = xz / TREE_CELL;
  let id1 = floor(uv1);
  let f1 = fract(uv1) - 0.5 - (vec2f(hash21(id1), hash21(id1 + vec2f(13.7, 29.1))) - 0.5) * 0.24;
  let r1 = length(f1);
  let h1 = (13.0 + 11.5 * hash21(id1 + vec2f(5.3, 9.7))) * max(1.0 - r1 * 2.15, 0.0);

  let uv2 = (xz + vec2f(HALF_CELL, HALF_CELL)) / TREE_CELL;
  let id2 = floor(uv2);
  let f2 = fract(uv2) - 0.5 - (vec2f(hash21(id2 + vec2f(41.0, 7.0)), hash21(id2 + vec2f(3.0, 53.0))) - 0.5) * 0.24;
  let r2 = length(f2);
  let h2 = (11.5 + 10.0 * hash21(id2 + vec2f(19.1, 31.7))) * max(1.0 - r2 * 2.22, 0.0);

  return max(h1, h2) * forest_cov * 0.78;
}

fn eval_terrain_height(xz: vec2f, ray_dist: f32, include_stamp: bool) -> f32 {
  let rx = river_center_x(xz.y);
  let dx = xz.x - rx;
  let adx = abs(dx);

  let river_trough = -1.48 * exp(-(dx * dx) / 13.5);
  let shore_berm = 0.34 * exp(-pow((adx - 5.2) / 2.2, 2.0));
  let forest_bench = 1.24 * smoothstep(3.0, 10.5, adx) + 0.055 * pow(max(adx - 11.0, 0.0), 1.38);
  let mountain_wall = 0.0018 * pow(max(adx - 68.0, 0.0), 2.08);

  var q = xz * 0.0065;
  var amp = 26.0;
  var wl = 154.0;
  var g_acc = vec2f(0.0);
  var fbm_h = 0.0;

  for (var oct = 0; oct < 6; oct++) {
    let fade = select(1.0, terrain_band_fade(ray_dist, wl), oct >= 3);
    if (fade <= 0.002) {
      break;
    }
    let ng = noise2d_grad(q);
    g_acc += ng.yz * (amp * 0.032);
    let erosion_w = 1.0 / (1.0 + 1.45 * dot(g_acc, g_acc));
    let ridge_n = 1.0 - abs(ng.x);
    let shaped = mix(ng.x * 0.5 + 0.15, ridge_n * ridge_n, 0.52);
    fbm_h += amp * shaped * erosion_w * fade;

    q = vec2f(q.x * 1.597 - q.y * 1.203, q.x * 1.203 + q.y * 1.597);
    amp *= 0.485;
    wl *= 0.5;
  }

  let valley_amp_mask = mix(0.035, 1.0, smoothstep(5.0, 62.0, adx));
  let micro_bank = select(
    0.0,
    0.20 * noise2d_grad(xz * 0.58).x * terrain_band_fade(ray_dist, 1.7) * smoothstep(2.6, 6.8, adx),
    ray_dist < 75.0
  );

  var h = river_trough + shore_berm + forest_bench + mountain_wall + fbm_h * valley_amp_mask + micro_bank;

  if (include_stamp && ray_dist > 104.0) {
    let slope_est = length(g_acc) * valley_amp_mask + 0.014 * max(adx - 32.0, 0.0);
    h += eval_far_canopy_stamp(xz, h, slope_est, ray_dist);
  }
  return h;
}

fn eval_terrain_base_fast(xz: vec2f) -> f32 {
  let rx = river_center_x(xz.y);
  let dx = xz.x - rx;
  let adx = abs(dx);
  let river_trough = -1.48 * exp(-(dx * dx) / 13.5);
  let shore_berm = 0.34 * exp(-pow((adx - 5.2) / 2.2, 2.0));
  let forest_bench = 1.24 * smoothstep(3.0, 10.5, adx) + 0.055 * pow(max(adx - 11.0, 0.0), 1.38);
  let mountain_wall = 0.0018 * pow(max(adx - 68.0, 0.0), 2.08);

  var q = xz * 0.0065;
  var amp = 26.0;
  var g_acc = vec2f(0.0);
  var fbm_h = 0.0;
  for (var oct = 0; oct < 4; oct++) {
    let ng = noise2d_grad(q);
    g_acc += ng.yz * (amp * 0.032);
    let erosion_w = 1.0 / (1.0 + 1.45 * dot(g_acc, g_acc));
    let ridge_n = 1.0 - abs(ng.x);
    fbm_h += amp * mix(ng.x * 0.5 + 0.15, ridge_n * ridge_n, 0.52) * erosion_w;
    q = vec2f(q.x * 1.597 - q.y * 1.203, q.x * 1.203 + q.y * 1.597);
    amp *= 0.485;
  }
  let valley_amp_mask = mix(0.035, 1.0, smoothstep(5.0, 62.0, adx));
  return river_trough + shore_berm + forest_bench + mountain_wall + fbm_h * valley_amp_mask;
}

fn eval_terrain_veil_fast(xz: vec2f) -> f32 {
  let rx = river_center_x(xz.y);
  let dx = xz.x - rx;
  let adx = abs(dx);
  let river_trough = -1.48 * exp(-(dx * dx) / 13.5);
  let forest_bench = 1.24 * smoothstep(3.0, 10.5, adx) + 0.055 * pow(max(adx - 11.0, 0.0), 1.38);
  let mountain_wall = 0.0018 * pow(max(adx - 68.0, 0.0), 2.08);
  let n0 = noise2d_grad(xz * 0.0065).x;
  let n1 = noise2d_grad(xz * 0.013 + vec2f(3.1, 7.4)).x;
  let valley_amp_mask = mix(0.035, 1.0, smoothstep(5.0, 62.0, adx));
  return river_trough + forest_bench + mountain_wall + (16.5 * (1.0 - abs(n0)) + 7.5 * (0.5 + 0.5 * n1)) * valley_amp_mask;
}

fn flight_path_x(z: f32, mode_id: i32) -> f32 {
  let rx = river_center_x(z);
  if (mode_id == 1) {
    return rx + 1.8 * sin(z * 0.040);
  }
  if (mode_id == 2) {
    return rx + 15.5 + 4.8 * sin(z * 0.023);
  }
  return rx + 7.6 * sin(z * 0.018) + 6.4;
}

struct CameraPose {
  pos: vec3f,
  fwd: vec3f,
  right: vec3f,
  up: vec3f,
  ipd_scale: f32,
};

fn compute_forest_flight_camera(t: f32, is_spherical_vr: bool) -> CameraPose {
  let mode_id = i32(round(clamp(p_flight_mode(), 0.0, 2.0)));

  let speed_mps = select(select(5.6, 4.8, mode_id == 1), 5.4, mode_id == 2);
  let z_now = -t * speed_mps;
  let z_ahead = z_now - 9.5;

  let x_now = flight_path_x(z_now, mode_id);
  let x_ahead = flight_path_x(z_ahead, mode_id);

  let ground_now = max(eval_terrain_base_fast(vec2f(x_now, z_now)), WATER_LEVEL);
  let ground_ahead = max(eval_terrain_base_fast(vec2f(x_ahead, z_ahead)), WATER_LEVEL);

  var agl_now = 3.6;
  var agl_ahead = 3.6;

  if (mode_id == 0) {
    let t_cycle = t % 42.0;
    let climb_u = smoother01((t_cycle - 6.2) / 8.8);
    let settle_u = smoother01((t_cycle - 33.0) / 8.0);
    let climb_h = mix(mix(3.5, 35.0, climb_u), 3.5, settle_u);
    agl_now = max(3.0, climb_h + 0.38 * sin(t * 0.52));

    let t_ah = (t + 1.5) % 42.0;
    let cu_ah = smoother01((t_ah - 6.2) / 8.8);
    let su_ah = smoother01((t_ah - 33.0) / 8.0);
    let climb_ah = mix(mix(3.5, 35.0, cu_ah), 3.5, su_ah);
    agl_ahead = max(3.0, climb_ah + 0.38 * sin((t + 1.5) * 0.52));
  } else if (mode_id == 1) {
    agl_now = 2.45 + 0.50 * sin(t * 0.40);
    agl_ahead = 2.45 + 0.50 * sin((t + 1.5) * 0.40);
  } else {
    agl_now = 11.2 + 2.8 * sin(t * 0.26);
    agl_ahead = 11.2 + 2.8 * sin((t + 1.5) * 0.26);
  }

  let pos = vec3f(x_now, ground_now + agl_now, z_now);
  let target_3d = vec3f(x_ahead, ground_ahead + agl_ahead, z_ahead);

  let horiz_fwd = normalize(vec3f(target_3d.x - pos.x, 0.0, target_3d.z - pos.z));
  var pitch = 0.0;
  if (!is_spherical_vr) {
    let dy = target_3d.y - pos.y;
    let dxz = length(target_3d.xz - pos.xz);
    pitch = clamp(atan2(dy, max(dxz, 0.1)) * 0.55 - 0.05, -0.24, 0.22);
  }

  let cp = cos(pitch);
  let sp = sin(pitch);
  let fwd = normalize(horiz_fwd * cp + vec3f(0.0, sp, 0.0));
  let right = normalize(cross(fwd, vec3f(0.0, 1.0, 0.0)));
  let up = normalize(cross(right, fwd));

  let ipd_s = 0.064 / max(frame.vr180_ipd, 1.0);
  return CameraPose(pos, fwd, right, up, ipd_s);
}

// ============================================================================
// 2. Deterministic Staggered-Layer Tree Descriptor & 2D Wind Sway Field
// ============================================================================
struct TreeDesc {
  valid: bool,
  xz: vec2f,
  base_y: f32,
  height: f32,
  max_r: f32,
  is_broadleaf: bool,
  is_golden: bool,
  h0: f32,
  h1: f32,
  h2: f32,
};

// Evaluates deterministic tree metadata for `(cell_id, layer)` — 100% strictly contained in its 8.8m cell!
// Layer 0: origin (0,0), Layer 1: origin (-4.4, -4.4) -> staggered 6.22m dense alpine forest!
fn get_cell_tree_desc(cell_id: vec2f, layer: i32, mode_id: i32, need_base_y: bool) -> TreeDesc {
  let layer_seed = select(vec2f(0.0, 0.0), vec2f(137.3, 291.7), layer == 1);
  let layer_off = select(vec2f(0.0, 0.0), vec2f(HALF_CELL, HALF_CELL), layer == 1);

  let h0 = hash21(cell_id + layer_seed);
  let h1 = hash21(cell_id + layer_seed + vec2f(19.7, 43.3));
  let h2 = hash21(cell_id + layer_seed + vec2f(71.1, 11.9));

  let dens_thresh = clamp(p_foliage_density() * 0.88, 0.35, 0.98);
  if (h2 > dens_thresh) {
    return TreeDesc(false, vec2f(0.0), 0.0, 0.0, 0.0, false, false, h0, h1, h2);
  }

  // Jitter strictly within ±0.095 * TREE_CELL (±0.83m) so max_r <= 3.55m stays 100% inside the 8.8m cell!
  let tree_xz = (cell_id + vec2f(0.5) + (vec2f(h0, h1) - 0.5) * 0.19) * TREE_CELL - layer_off;

  // Cleanly omit trees inside the creek bed or right inside the stereo flight tunnel (zero cell-escape!)
  let rx = river_center_x(tree_xz.y);
  if (abs(tree_xz.x - rx) < 5.05) {
    return TreeDesc(false, tree_xz, 0.0, 0.0, 0.0, false, false, h0, h1, h2);
  }
  let fx = flight_path_x(tree_xz.y, mode_id);
  if (abs(tree_xz.x - fx) < 4.95) {
    return TreeDesc(false, tree_xz, 0.0, 0.0, 0.0, false, false, h0, h1, h2);
  }

  let is_broadleaf = h1 > 0.66;
  let is_golden = (h2 > 0.48) || (mode_id == 2 && h1 > 0.72);
  let tree_h = select(
    mix(16.5, 28.5, h0), // Towering Douglas Fir / Redwood
    mix(11.5, 17.5, h0), // Graceful Silver Birch / Alpine Maple-Aspen
    is_broadleaf
  );
  // Strict containment radius: 0.83m jitter + 3.52m max_r = 4.35m < 4.40m half-cell!
  let max_r = min(select(tree_h * 0.145 + 0.55, tree_h * 0.21 + 0.45, is_broadleaf), 3.52);

  var base_y = 0.0;
  if (need_base_y) {
    base_y = eval_terrain_base_fast(tree_xz);
    if (base_y > 192.0 || base_y < WATER_LEVEL + 0.08) {
      return TreeDesc(false, tree_xz, base_y, tree_h, max_r, is_broadleaf, is_golden, h0, h1, h2);
    }
  }
  return TreeDesc(true, tree_xz, base_y, tree_h, max_r, is_broadleaf, is_golden, h0, h1, h2);
}

fn eval_wind_displacement(world_xz: vec2f, y_local: f32, tree_h: f32, seed: f32, t: f32, motion_lod: f32) -> vec2f {
  let w = max(p_wind_speed(), 0.0);
  let w_inf = w / (w + 2.0);
  let wind_dir = normalize(vec2f(0.82, -0.57));
  let gust_phase = dot(world_xz, wind_dir * 0.075) - t * (1.35 + w * 0.85) + seed * TAU;
  let gust = 0.55 + 0.45 * sin(gust_phase) * cos(gust_phase * 0.47 + 1.1);

  let u_h = clamp(y_local / max(tree_h, 4.0), 0.0, 1.15);
  let theta_trunk = (0.048 + 0.12 * gust) * w_inf * motion_lod;
  let cross_dir = vec2f(-wind_dir.y, wind_dir.x);
  let sway_cross = 0.03 * sin(t * 1.15 + seed * 11.3) * w_inf * motion_lod;

  return (wind_dir * theta_trunk + cross_dir * sway_cross) * (tree_h * u_h * u_h * 0.34);
}

struct HitInfo {
  d: f32,
  mat: f32,
  aux: f32,
};

// ============================================================================
// 3. Explicit 3D Woody Skeleton (`Flatten` Trunks + Primary Woody Boughs) & Mid-Range Proxy SDF
// ============================================================================
fn eval_tree_wood_and_proxy(
  p: vec3f,
  td: TreeDesc,
  ray_dist: f32,
  t: f32,
  lod_detail: f32,
  motion_lod: f32,
  include_proxy_foliage: bool
) -> HitInfo {
  if (!td.valid) {
    return HitInfo(HALF_CELL, MAT_TERRAIN, 1.0);
  }
  let raw_dxz = length(p.xz - td.xz);
  let horiz_bound = raw_dxz - (td.max_r + 0.35);
  if (horiz_bound > 0.95) {
    return HitInfo(horiz_bound * 0.86, MAT_TERRAIN, 1.0);
  }

  let base_y = eval_terrain_base_fast(td.xz);
  if (base_y > 192.0 || base_y < WATER_LEVEL + 0.08) {
    return HitInfo(HALF_CELL, MAT_TERRAIN, 1.0);
  }

  let y_loc = p.y - base_y;
  let cyl_bound = max(horiz_bound, max(-y_loc - 0.8, y_loc - td.height - 1.2));
  if (cyl_bound > 0.95) {
    return HitInfo(cyl_bound * 0.86, MAT_TERRAIN, 1.0);
  }

  let wind_off = eval_wind_displacement(td.xz, max(y_loc, 0.0), td.height, td.h0, t, motion_lod);
  let q_xz = p.xz - td.xz - wind_off;
  let r_xz = length(q_xz);
  let ang = atan2(q_xz.y, q_xz.x);
  let u_h = clamp(y_loc / td.height, 0.0, 1.08);

  var best = HitInfo(HALF_CELL, MAT_TERRAIN, 1.0);

  if (!td.is_broadleaf) {
    // 1. Deeply furrowed Douglas Fir / Redwood trunk + 5-buttress flared roots
    let root_flare = exp(-max(y_loc, 0.0) * 1.45) * (0.18 + 0.14 * pow(0.5 + 0.5 * cos(ang * 5.0 + td.h0 * TAU), 2.0));
    let bark_furrow = lod_detail * 0.022 * sin(ang * 16.0 + y_loc * 1.8) * (1.0 - u_h * 0.65);
    let trunk_r = mix(0.34 + 0.16 * td.h0, 0.032, pow(min(u_h, 1.0), 0.78)) + root_flare + bark_furrow;
    let d_trunk = max(r_xz - trunk_r, max(-y_loc - 0.5, y_loc - td.height * 0.97));
    let trunk_ao = mix(0.45, 0.92, clamp(1.0 - u_h * 0.65, 0.0, 1.0));
    best = HitInfo(d_trunk * 0.88, MAT_BARK_FIR, trunk_ao);

    // 2. EXPLICIT 3D TAPERED WOODY PRIMARY BOUGHS (inner 64% structural skeleton visible through airy needle gaps!)
    let crown_y0 = td.height * 0.15;
    if (ray_dist < 78.0 && y_loc > crown_y0 - 0.8 && y_loc < td.height * 0.88) {
      let vc = clamp((y_loc - crown_y0) / (td.height * 0.85), 0.0, 1.0);
      let bough_len = td.max_r * 0.64 * pow(max(1.0 - vc * 0.96, 0.02), 0.76);
      let y_droop = y_loc + 0.28 * r_xz + 0.038 * r_xz * r_xz;
      let whorl_h = 1.24;
      let tier_idx = floor(y_droop / whorl_h);
      let tier_ly = (fract(y_droop / whorl_h) - 0.5) * whorl_h;

      // Snap angle to nearest of 6 radial woody boughs per tier (staggered by golden angle)
      let sector_off = tier_idx * 2.39996 + td.h1 * TAU;
      let sec_a = (ang - sector_off) / (TAU / 6.0);
      let sec_f = (fract(sec_a + 0.5) - 0.5) * (TAU / 6.0);
      let lat_dist = abs(sec_f) * r_xz;
      let limb_r = mix(0.056, 0.012, clamp(r_xz / max(bough_len, 0.25), 0.0, 1.0));
      let d_limb = max(length(vec2f(lat_dist, tier_ly)) - limb_r, r_xz - bough_len);
      if (d_limb * 0.82 < best.d) {
        best = HitInfo(d_limb * 0.82, MAT_BARK_FIR, 0.55);
      }
    }

    // 3. Mid-range `GROUP_STATE_GEOMETRY` Proxy Conifer Foliage (smoothly fades in beyond 88..112m!)
    if (include_proxy_foliage && y_loc > crown_y0 - 1.2 && y_loc < td.height + 0.8) {
      let vc = clamp((y_loc - crown_y0) / (td.height * 0.85), 0.0, 1.02);
      let max_r = td.max_r * pow(max(1.0 - vc * 0.96, 0.01), 0.78) * (0.86 + 0.16 * sin(vc * 17.0 + td.h2 * TAU));
      let y_droop = y_loc + 0.32 * r_xz + 0.042 * r_xz * r_xz;
      let whorl_h = 1.24;
      let tier_idx = floor(y_droop / whorl_h);
      let tier_ly = (fract(y_droop / whorl_h) - 0.5) * whorl_h;
      let bough_reach = max_r * (0.64 + 0.36 * cos(ang * 6.0 + tier_idx * 2.39996 + td.h1 * TAU));
      let bough_thick = mix(0.32, 0.11, clamp(r_xz / max(bough_reach, 0.25), 0.0, 1.0));
      var d_bough = max(abs(tier_ly) - bough_thick, r_xz - bough_reach);
      d_bough = max(d_bough, crown_y0 - 0.5 - y_loc);
      d_bough = max(d_bough, y_loc - td.height - 0.45);
      let d_leader = max(r_xz - mix(0.20, 0.02, clamp((y_loc - td.height * 0.88) / (td.height * 0.15), 0.0, 1.0)), abs(y_loc - td.height * 0.96) - td.height * 0.09);
      let d_fol = min(d_bough, d_leader) * 0.65;
      let rad_ao = clamp(0.24 + 0.76 * (r_xz / max(max_r, 0.35)), 0.20, 1.0);
      if (d_fol < best.d) {
        best = HitInfo(d_fol, MAT_NEEDLE_FIR, rad_ao);
      }
    }
  } else {
    // 1. Silver Birch / Alpine Aspen white trunk + 3 ascending forked woody limbs!
    let lean = vec2f(sin(y_loc * 0.25 + td.h0 * TAU), cos(y_loc * 0.21 + td.h1 * TAU)) * (0.22 * u_h);
    let b_xz = q_xz - lean;
    let br = length(b_xz);
    let trunk_r = mix(0.19 + 0.07 * td.h0, 0.024, pow(min(u_h, 1.0), 0.74));
    var d_trunk = max(br - trunk_r, max(-y_loc - 0.4, y_loc - td.height * 0.88));

    if (ray_dist < 78.0 && y_loc > td.height * 0.28 && y_loc < td.height * 0.82) {
      for (var li = 0; li < 3; li++) {
        let fli = f32(li);
        let fy = y_loc - td.height * (0.30 + fli * 0.11);
        if (fy > -0.15) {
          let lang = td.h0 * TAU + fli * 2.0944;
          let ldir = vec2f(cos(lang), sin(lang));
          let lp = b_xz - ldir * (max(fy, 0.0) * 0.28);
          let lr = mix(0.062, 0.014, clamp(fy / (td.height * 0.30), 0.0, 1.0));
          let d_l = max(length(lp) - lr, max(-fy, fy - td.height * 0.30));
          d_trunk = min(d_trunk, d_l);
        }
      }
    }
    best = HitInfo(d_trunk * 0.86, MAT_BARK_BIRCH, td.h0);

    // Mid-range feathery multi-tier proxy crown beyond 88m (zero smooth spheres!)
    let crown_y0 = td.height * 0.24;
    if (include_proxy_foliage && y_loc > crown_y0 - 0.8 && y_loc < td.height + 0.7) {
      let vc = clamp((y_loc - crown_y0) / (td.height * 0.78), 0.0, 1.02);
      let env_p = sin(clamp(vc * 0.82 + 0.14, 0.08, 0.98) * PI) * (0.86 + 0.16 * sin(vc * 13.0 + td.h2 * TAU));
      let max_r = td.max_r * max(env_p, 0.08);
      let y_arch = y_loc - 0.10 * br + 0.055 * br * br;
      let whorl_h = 1.08;
      let tier_idx = floor(y_arch / whorl_h);
      let tier_ly = (fract(y_arch / whorl_h) - 0.5) * whorl_h;
      let b_ang = atan2(b_xz.y, b_xz.x);
      let b_reach = max_r * (0.60 + 0.40 * cos(b_ang * 5.0 + tier_idx * 2.39996 + td.h2 * TAU));
      var d_fol = max(abs(tier_ly) - mix(0.28, 0.10, clamp(br / max(b_reach, 0.2), 0.0, 1.0)), br - b_reach);
      d_fol = max(d_fol, crown_y0 - 0.45 - y_loc);
      d_fol = max(d_fol, y_loc - td.height - 0.45);
      d_fol *= 0.62;
      let leaf_ao = clamp(0.28 + 0.72 * (br / max(max_r, 0.3)) * (0.55 + 0.45 * vc), 0.22, 1.0);
      if (d_fol < best.d) {
        best = HitInfo(d_fol, MAT_LEAF_BIRCH, leaf_ao + select(0.0, 2.0, td.is_golden));
      }
    }
  }

  // 4. Forest-Floor Mossy Boulders & Ferns (strictly on dry ground within 46m)
  if (ray_dist < 46.0 && y_loc < 1.55 && y_loc > -0.45 && base_y > WATER_LEVEL + 0.24) {
    let rock_off = vec2f(cos(td.h2 * TAU), sin(td.h2 * TAU)) * (1.45 + td.h0 * 0.95);
    let prop_xz = td.xz + rock_off;
    if (abs(prop_xz.x - river_center_x(prop_xz.y)) > 4.9) {
      let rp = vec3f(p.x - prop_xz.x, y_loc - 0.12, p.z - prop_xz.y);
      if (td.h0 > 0.50) {
        let r_bould = 0.48 + 0.48 * td.h1;
        var d_rock = length(rp * vec3f(1.0, 1.38, 0.88)) - r_bould;
        if (d_rock < 0.32) {
          d_rock += 0.065 * sin(rp.x * 4.5) * cos(rp.z * 4.2) * lod_detail;
        }
        if (d_rock * 0.78 < best.d) {
          best = HitInfo(d_rock * 0.78, MAT_ROCK_MOSS, td.h1);
        }
      } else {
        let fr = length(rp.xz);
        let fang = atan2(rp.z, rp.x);
        let frond_lobe = 0.52 + 0.48 * cos(fang * 10.0 + td.h1 * TAU);
        let arch_y = 0.50 * sin(clamp(fr / 1.02, 0.0, 1.0) * 2.35) * frond_lobe;
        // Serrated fern pinnae micro-carving!
        let pinnae = 0.03 * sin(fr * 36.0) * lod_detail;
        let d_fern = max(abs(rp.y - arch_y) - (0.048 + pinnae), fr - 0.96 * frond_lobe) * 0.65;
        if (d_fern < best.d) {
          best = HitInfo(d_fern, MAT_FERN, clamp(fr, 0.2, 1.0));
        }
      }
    }
  }

  return best;
}

// Evaluates woody skeletons (`Layer 0` + `Layer 1`) within 96m ONLY!
// Beyond 96m, 2D DDA OMM foliage (to 136m) + terrain HEIGHTMAP forest stamp (104..2250m) take over cleanly
// with ZERO cell-wall step crawl so distant alpine mountains NEVER run out of raymarch steps!
fn map_forest_solid(p: vec3f, ray_dist: f32, t: f32, mode_id: i32, base_ground_h: f32) -> HitInfo {
  let range_excess = ray_dist - 96.0;
  let height_excess = (p.y - base_ground_h) - 31.0;
  let shell_d = max(range_excess, height_excess);
  if (shell_d > 1.8) {
    return HitInfo(shell_d * 0.85 + 0.5, MAT_TERRAIN, 1.0);
  }

  let lod_detail = 1.0 - smoothstep(24.0, 68.0, ray_dist);
  let motion_lod = 1.0 - smoothstep(45.0, 96.0, ray_dist);

  // Layer 0 cell
  let cid0 = floor(p.xz / TREE_CELL);
  let f0 = fract(p.xz / TREE_CELL);
  let wall0 = min(min(f0.x, 1.0 - f0.x), min(f0.y, 1.0 - f0.y)) * TREE_CELL;
  let td0 = get_cell_tree_desc(cid0, 0, mode_id, false);
  var best = eval_tree_wood_and_proxy(p, td0, ray_dist, t, lod_detail, motion_lod, false);
  best.d = min(best.d, wall0 + 1.65);

  // Layer 1 cell (offset by HALF_CELL = 4.4m)
  let p1_xz = p.xz + vec2f(HALF_CELL, HALF_CELL);
  let cid1 = floor(p1_xz / TREE_CELL);
  let f1 = fract(p1_xz / TREE_CELL);
  let wall1 = min(min(f1.x, 1.0 - f1.x), min(f1.y, 1.0 - f1.y)) * TREE_CELL;
  let td1 = get_cell_tree_desc(cid1, 1, mode_id, false);
  var h1 = eval_tree_wood_and_proxy(p, td1, ray_dist, t, lod_detail, motion_lod, false);
  h1.d = min(h1.d, wall1 + 1.65);

  if (h1.d < best.d) {
    best = h1;
  }
  return best;
}

// Unified watertight solid scene SDF (Terrain + Water + Near Woody Tree Skeletons < 96m)
fn map_scene_solid(p: vec3f, ray_dist: f32, t: f32, mode_id: i32, include_water: bool) -> HitInfo {
  let h_upper = eval_terrain_upper_bound(p.xz, ray_dist);
  let air_bound = (p.y - (h_upper + 32.0)) * 0.45;
  if (air_bound > 2.2) {
    return HitInfo(air_bound, MAT_SKY, 0.0);
  }

  let h_terr = eval_terrain_height(p.xz, ray_dist, true);
  let terr_factor = select(0.54, 0.46, ray_dist > 110.0);
  var best = HitInfo((p.y - h_terr) * terr_factor, MAT_TERRAIN, h_terr);

  if (include_water) {
    let d_water = p.y - WATER_LEVEL;
    if (d_water < best.d) {
      best = HitInfo(d_water, MAT_WATER, h_terr);
    }
  }

  if (ray_dist < 98.0) {
    let trees = map_forest_solid(p, ray_dist, t, mode_id, h_terr);
    if (trees.d < best.d) {
      best = trees;
    }
  }
  return best;
}

fn calc_surface_normal(p: vec3f, hit_mat: f32, ray_dist: f32, t: f32, mode_id: i32) -> vec3f {
  if (hit_mat == MAT_TERRAIN) {
    let eps_t = clamp(0.02 + ray_dist * 0.0012, 0.02, 0.65);
    let h_c = eval_terrain_height(p.xz, ray_dist, true);
    let h_x = eval_terrain_height(p.xz + vec2f(eps_t, 0.0), ray_dist, true);
    let h_z = eval_terrain_height(p.xz + vec2f(0.0, eps_t), ray_dist, true);
    return normalize(vec3f(-(h_x - h_c) / eps_t, 1.0, -(h_z - h_c) / eps_t));
  }
  let eps = clamp(0.0025 + ray_dist * 0.00045, 0.0025, 0.22);
  let e = vec2f(eps, -eps);
  let b_h = p.y - 16.0;
  return normalize(
    e.xyy * map_forest_solid(p + e.xyy, ray_dist, t, mode_id, b_h).d +
    e.yyx * map_forest_solid(p + e.yyx, ray_dist, t, mode_id, b_h).d +
    e.yxy * map_forest_solid(p + e.yxy, ray_dist, t, mode_id, b_h).d +
    e.xxx * map_forest_solid(p + e.xxx, ray_dist, t, mode_id, b_h).d
  );
}

// ============================================================================
// 4. Canopy Shadow, Sky & Solid Shading Helpers
// ============================================================================
fn eval_fast_canopy_cone_vis(p_air: vec3f, mode_id: i32) -> f32 {
  let base_y = eval_terrain_veil_fast(p_air.xz);
  if (p_air.y < base_y) {
    return 0.0;
  }
  let y_loc = p_air.y - base_y;
  if (y_loc > 30.0) {
    return 1.0;
  }
  var vis = 1.0;
  for (var layer = 0; layer < 2; layer++) {
    let loff = select(vec2f(0.0), vec2f(HALF_CELL), layer == 1);
    let cid = floor((p_air.xz + loff) / TREE_CELL);
    let td = get_cell_tree_desc(cid, layer, mode_id, false);
    if (td.valid && y_loc > td.height * 0.16 && y_loc < td.height) {
      let vc = clamp((y_loc - td.height * 0.16) / (td.height * 0.84), 0.0, 1.0);
      let cone_r = td.max_r * select(1.0 - vc * 0.88, sin(clamp(vc * 0.82 + 0.14, 0.1, 0.96) * PI), td.is_broadleaf);
      let dr = length(p_air.xz - td.xz) - cone_r;
      vis = min(vis, smoothstep(-0.45, 0.45, dr));
    }
  }
  return vis;
}

fn eval_veil_canopy_transmittance(p_air: vec3f, sun_dir: vec3f, mode_id: i32) -> f32 {
  let v1 = eval_fast_canopy_cone_vis(p_air + sun_dir * 3.6, mode_id);
  if (v1 <= 0.04) {
    return 0.0;
  }
  let v2 = eval_fast_canopy_cone_vis(p_air + sun_dir * 10.2, mode_id);
  return v1 * (0.32 + 0.68 * v2);
}

fn calc_dappled_sun_shadow(p: vec3f, sun_dir: vec3f, ray_dist: f32, t: f32, mode_id: i32) -> f32 {
  if (ray_dist > 94.0) {
    return 1.0;
  }
  let far_fade = smoothstep(56.0, 94.0, ray_dist);
  // Combine crisp solid-trunk shadow with fast volumetric canopy crown dappled transmittance!
  var vis = eval_fast_canopy_cone_vis(p + sun_dir * 2.2, mode_id);
  vis = mix(0.28, 1.0, vis);
  let v2 = eval_fast_canopy_cone_vis(p + sun_dir * 6.8, mode_id);
  vis *= mix(0.42, 1.0, v2);

  var st = 0.25;
  for (var i = 0; i < 6; i++) {
    let sp = p + sun_dir * st;
    let h = map_scene_solid(sp, ray_dist + st, t, mode_id, false);
    if (h.d < 0.016) {
      vis *= 0.08;
      break;
    }
    vis = min(vis, clamp(6.5 * h.d / st, 0.12, 1.0));
    st += clamp(h.d * 1.5, 0.45, 5.5);
    if (st > 24.0) {
      break;
    }
  }
  return mix(clamp(vis, 0.0, 1.0), 1.0, far_fade);
}

fn get_sun_direction(mode_id: i32) -> vec3f {
  if (mode_id == 2) {
    return normalize(vec3f(0.32, 0.21, -0.924));
  }
  if (mode_id == 1) {
    return normalize(vec3f(0.46, 0.50, -0.734));
  }
  return normalize(vec3f(0.42, 0.45, -0.788));
}

fn eval_alpine_sky(rd: vec3f, sun_dir: vec3f, mode_id: i32, t: f32) -> vec3f {
  let sun_cos = clamp(dot(rd, sun_dir), -1.0, 1.0);
  let y_up = clamp(rd.y, -0.15, 1.0);

  var zenith = vec3f(0.075, 0.20, 0.46);
  var horizon = vec3f(0.48, 0.66, 0.78);
  var sun_tint = vec3f(1.0, 0.88, 0.66);

  if (mode_id == 2) {
    zenith = vec3f(0.08, 0.13, 0.30);
    horizon = vec3f(0.76, 0.44, 0.24);
    sun_tint = vec3f(1.0, 0.68, 0.32);
  }

  var sky = mix(horizon, zenith, pow(clamp(y_up, 0.0, 1.0), 0.58));

  if (rd.y > 0.03) {
    let c_uv = rd.xz / (rd.y + 0.14) * 0.42 + vec2f(t * 0.004, -t * 0.002);
    let c1 = noise2d_grad(c_uv * 2.2).x * 0.5 + 0.5;
    let c2 = noise2d_grad(c_uv * 5.3 + vec2f(7.1, 3.4)).x * 0.5 + 0.5;
    let cirrus = smoothstep(0.46, 0.84, c1 * 0.68 + c2 * 0.32) * smoothstep(0.03, 0.26, rd.y);
    let cloud_lit = mix(vec3f(0.72, 0.80, 0.90), sun_tint * 1.15, pow(max(sun_cos, 0.0), 2.0));
    sky = mix(sky, cloud_lit, cirrus * 0.42);
  }

  let mie_halo = mie_phase(sun_cos, 0.78) * 0.55;
  let sun_disc = smoothstep(0.9988, 0.9997, sun_cos) * 5.5;
  sky += sun_tint * (mie_halo + sun_disc);
  return sky;
}

fn apply_aerial_fog(col: vec3f, dist: f32, rd: vec3f, sun_dir: vec3f, sun_col: vec3f, mode_id: i32) -> vec3f {
  let sun_cos = clamp(dot(rd, sun_dir), -1.0, 1.0);
  let haze_col = mix(
    select(vec3f(0.32, 0.48, 0.66), vec3f(0.54, 0.32, 0.22), mode_id == 2),
    sun_col * 0.72,
    pow(max(sun_cos, 0.0), 4.0) * 0.55
  );
  let fog_amount = 1.0 - exp(-pow(dist * 0.00105, 1.22));
  return mix(col, haze_col, clamp(fog_amount, 0.0, 0.90));
}

// ============================================================================
// 5. TRUE PROCEDURAL OMM (OPACITY MICROMAP) LEAF & NEEDLE MICRO-CARD RAYTRACER!
//    - 2D Outer `TREE_CELL` Dual-Layer Front-to-Back DDA
//    - 3D Inner `0.36m` Micro-Voxel Amanatides-Woo DDA
//    - Exact Ray-Plane Intersection against:
//        * Herringbone 5mm Pine-Needle Shoots + Central Woody Twiglets (Douglas Fir)
//        * 3-Leaf Serrated Pointed Birch / Aspen Sprigs + Midrib Vein Folds (Broadleaf)
//    - Analytic Sub-Pixel Edge Anti-Aliasing with Transparent Air-Gap Pass-Through!
// ============================================================================

// Exact 2D signed distance to a pointed, subtly serrated ovate birch/aspen leaf centered at origin
// `p.x` = width axis (`[-w, +w]`), `p.y` = length axis from petiole base (`0`) to pointed tip (`len`)
fn sd_serrated_leaf(p: vec2f, len: f32, half_w: f32) -> f32 {
  let t = clamp(p.y / len, 0.0, 1.0);
  // Natural ovate profile: rounded lower third, tapering gracefully to a sharp acuminate tip
  let profile = sin(pow(t, 0.78) * PI) * half_w;
  // Crisp botanical serrated leaf teeth along upper 75% of margin!
  let teeth = 0.0032 * sin(t * 28.0) * smoothstep(0.15, 0.35, t) * (1.0 - t);
  let dx = abs(p.x) - (profile + teeth);
  let dy = max(-p.y, p.y - len);
  return max(dx, dy);
}

// Evaluates a single thin planar OMM foliage card `(u, v)` in meters!
// Uses RAZOR-SHARP 0.68-pixel edge cutout (`edge_aa = aa_w * 0.34`) so individual needles & serrated leaves stay crisp at 8K!
// Returns `vec4f(coverage [0..1], material_id, vein_or_needle_tilt [-1..1], tip_tone [0..1])`
fn eval_omm_card_mask(
  uv: vec2f,
  is_broadleaf: bool,
  seed: vec3f,
  aa_w: f32
) -> vec4f {
  let edge_aa = max(aa_w * 0.34, 0.0007);

  if (!is_broadleaf) {
    // ========================================================================
    // Douglas Fir / Redwood Herringbone Pine-Needle Shoot (`~35cm` twiglet)
    // ========================================================================
    let u = uv.x;
    let v = uv.y;
    if (abs(u) > 0.178 || abs(v) > 0.160) {
      return vec4f(0.0);
    }

    // 1. Crisp reddish-brown central woody twiglet spine
    let twig_w = mix(0.0080, 0.0032, clamp((u + 0.16) / 0.32, 0.0, 1.0));
    let sd_twig = max(abs(v) - twig_w, abs(u) - 0.168);
    let cov_twig = smoothstep(edge_aa, -edge_aa, sd_twig);

    // 2. Razor-sharp individual radiating herringbone pine needles angled ±50 deg forward!
    let s_lat = abs(v);
    let side_sign = select(-1.0, 1.0, v >= 0.0);
    let u_shoot = clamp((u + 0.16) / 0.32, 0.0, 1.0);
    let s_pitch = u - s_lat * 0.64;
    let needle_spacing = 0.0138; // Cleanly separated 1.38 cm needle spacing for high-contrast silhouette!
    let nid = floor(s_pitch / needle_spacing);
    let nf = (fract(s_pitch / needle_spacing) - 0.5) * needle_spacing;
    let nh = hash21(vec2f(nid + seed.x * 37.0, side_sign * 11.3 + seed.y * 53.0));

    let shoot_env = sin(clamp(u_shoot * 0.90 + 0.07, 0.06, 0.98) * PI);
    let n_len = (0.092 + 0.056 * nh) * (0.50 + 0.62 * shoot_env);
    let n_half_w = max(0.0042 * (1.0 - 0.42 * clamp(s_lat / max(n_len, 0.02), 0.0, 1.0)), aa_w * 0.45);
    let sd_needle = max(abs(nf) - n_half_w, max(s_lat - n_len, -u - 0.172));

    // Secondary crossed sub-sprig fork at ±38 deg
    let u2 = u * 0.79 - v * 0.61;
    let v2 = u * 0.61 + v * 0.79;
    let s_lat2 = abs(v2);
    let sp2 = u2 - s_lat2 * 0.64;
    let nf2 = (fract(sp2 / needle_spacing) - 0.5) * needle_spacing;
    let n_len2 = (0.080 + 0.048 * seed.z) * smoothstep(0.17, 0.02, abs(u2));
    let sd_needle2 = max(abs(nf2) - n_half_w, max(s_lat2 - n_len2, abs(u2) - 0.155));

    let sd_best_n = min(sd_needle, sd_needle2);
    let cov_needle = smoothstep(edge_aa, -edge_aa, sd_best_n);

    if (cov_twig > cov_needle && cov_twig > 0.05) {
      return vec4f(cov_twig, MAT_TWIG, 0.0, u_shoot);
    }
    if (cov_needle > 0.05) {
      // Strong per-needle brightness & tip contrast so individual needles pop crisply!
      let tip_tone = clamp(s_lat / max(n_len, 0.03) * 0.55 + u_shoot * 0.25 + nh * 0.35, 0.0, 1.0);
      return vec4f(cov_needle, MAT_NEEDLE_FIR, side_sign * 0.55 + (nh - 0.5) * 0.65, tip_tone);
    }
    return vec4f(0.0);
  } else {
    // ========================================================================
    // Silver Birch / Alpine Aspen 3-Leaf Serrated Sprig (`~34cm` high-clarity cluster!)
    // ========================================================================
    if (abs(uv.x) > 0.178 || abs(uv.y) > 0.178) {
      return vec4f(0.0);
    }
    let sd_stem = max(abs(uv.x) - 0.0046, max(uv.y + 0.155, -uv.y - 0.02));
    let cov_stem = smoothstep(edge_aa, -edge_aa, sd_stem);

    // 3 distinct, larger, razor-sharp serrated ovate leaves with crisp leaf veins!
    let p0 = uv - vec2f(0.0, -0.012);
    let l0 = sd_serrated_leaf(p0, 0.145 + 0.024 * seed.x, 0.062 + 0.012 * seed.y);

    let c1 = 0.695;
    let s1 = 0.719;
    let q1 = uv - vec2f(-0.014, -0.072);
    let p1 = vec2f(q1.x * c1 + q1.y * s1, -q1.x * s1 + q1.y * c1);
    let l1 = sd_serrated_leaf(p1, 0.125 + 0.022 * seed.y, 0.055 + 0.010 * seed.z);

    let q2 = uv - vec2f(0.014, -0.062);
    let p2 = vec2f(q2.x * c1 - q2.y * s1, q2.x * s1 + q2.y * c1);
    let l2 = sd_serrated_leaf(p2, 0.122 + 0.022 * seed.z, 0.054 + 0.010 * seed.x);

    let dilate = aa_w * 0.18;
    var sd_l = l0 - dilate;
    var leaf_p = p0;
    var leaf_id = 0.0;
    if (l1 - dilate < sd_l) {
      sd_l = l1 - dilate;
      leaf_p = p1;
      leaf_id = 0.37;
    }
    if (l2 - dilate < sd_l) {
      sd_l = l2 - dilate;
      leaf_p = p2;
      leaf_id = 0.73;
    }

    let cov_leaf = smoothstep(edge_aa, -edge_aa, sd_l);
    if (cov_stem > cov_leaf && cov_stem > 0.06) {
      return vec4f(cov_stem, MAT_TWIG, 0.0, 0.2);
    }
    if (cov_leaf > 0.05) {
      // Crisp central midrib vein + diagonal lateral leaf veins + dark leaf-margin edge definition!
      let midrib_line = exp(-abs(leaf_p.x) * 190.0);
      let lateral_veins = pow(max(0.0, cos((leaf_p.y - abs(leaf_p.x) * 1.15) * 115.0)), 6.0) * 0.55;
      let edge_rim = smoothstep(-0.012, -0.001, sd_l); // subtle crisp edge outline separating overlapping leaves!
      let midrib_tilt = sign(leaf_p.x) * (0.45 + 0.22 * sin((leaf_p.y - abs(leaf_p.x) * 1.15) * 115.0));
      let per_leaf_var = fract(seed.x * 1.7 + leaf_id + seed.y * 0.8);
      let tone = clamp(0.18 + 0.52 * per_leaf_var + 0.22 * (leaf_p.y / 0.14) + 0.18 * (midrib_line + lateral_veins) - 0.18 * edge_rim, 0.04, 1.0);
      return vec4f(cov_leaf, MAT_LEAF_BIRCH, midrib_tilt, tone);
    }
    return vec4f(0.0);
  }
}

// High-contrast crisp shading for an analytical OMM needle/leaf/twig micro-card hit!
fn shade_omm_card_hit(
  p_world: vec3f,
  rd: vec3f,
  card_n: vec3f,
  mat_id: f32,
  ao: f32,
  tip_tone: f32,
  is_golden: bool,
  sun_dir: vec3f,
  sun_col: vec3f,
  sky_amb: vec3f,
  mode_id: i32
) -> vec3f {
  var n = select(card_n, -card_n, dot(card_n, rd) > 0.0);
  let v = -rd;
  let ndl = max(dot(n, sun_dir), 0.0);
  let ndl_back = max(dot(-n, sun_dir), 0.0);

  let sun_occ = eval_fast_canopy_cone_vis(p_world + sun_dir * 1.65, mode_id);
  // Crisp sunlit-vs-shaded contrast between outer sunlit leaves and shaded inner canopy!
  let sun_vis = mix(0.14, 1.0, sun_occ) * mix(0.32, 1.0, ao);

  var albedo = vec3f(0.03, 0.09, 0.03);
  var sss_col = vec3f(0.0);
  var rough = 0.44;

  if (mat_id == MAT_TWIG) {
    albedo = vec3f(0.105, 0.064, 0.036);
    rough = 0.84;
  } else if (mat_id == MAT_NEEDLE_FIR) {
    let young = smoothstep(0.35, 0.96, tip_tone * 0.65 + ao * 0.35);
    albedo = mix(vec3f(0.012, 0.056, 0.022), vec3f(0.098, 0.215, 0.050), young);
    sss_col = vec3f(0.24, 0.46, 0.06) * (0.30 + 0.70 * young);
    rough = 0.38;
  } else {
    albedo = select(
      mix(vec3f(0.022, 0.105, 0.022), vec3f(0.175, 0.345, 0.065), tip_tone),
      mix(vec3f(0.15, 0.085, 0.018), vec3f(0.54, 0.34, 0.050), tip_tone),
      is_golden
    );
    sss_col = select(vec3f(0.30, 0.58, 0.08), vec3f(0.70, 0.40, 0.055), is_golden);
    rough = 0.34;
  }

  let h_vec = normalize(sun_dir + v);
  let spec_pow = mix(58.0, 10.0, rough);
  let spec = pow(max(dot(n, h_vec), 0.0), spec_pow) * mix(0.26, 0.03, rough);
  let direct = (albedo * (ndl * 0.94 + 0.06) + vec3f(spec)) * sun_col * sun_vis;

  let back_sun = pow(clamp(dot(rd, sun_dir) * 0.65 + 0.35, 0.0, 1.0), 2.1);
  let sss = sss_col * sun_col * (0.38 * ndl_back + 0.62 * back_sun) * (0.24 + 0.76 * sun_vis) * ao;

  let sky_hemi = (0.40 + 0.60 * clamp(n.y, 0.0, 1.0)) * sky_amb * 1.18;
  let forest_bounce = (0.35 + 0.65 * clamp(-n.y * 0.5 + 0.5, 0.0, 1.0)) * select(vec3f(0.058, 0.102, 0.046), vec3f(0.085, 0.065, 0.040), mode_id == 2);
  let indirect = albedo * (sky_hemi + forest_bounce) * mix(0.24, 1.0, ao);

  return direct + sss + indirect;
}

// Analytical ray-cylinder intersection in XZ + Y bounds: returns `vec2f(t_enter, t_exit)`
fn intersect_tree_cylinder(ro: vec3f, rd: vec3f, center_xz: vec2f, rad: f32, y_min: f32, y_max: f32, t_min_c: f32, t_max_c: f32) -> vec2f {
  let oc = ro.xz - center_xz;
  let a = dot(rd.xz, rd.xz);
  var t0 = t_min_c;
  var t1 = t_max_c;
  if (a > 1e-7) {
    let b = dot(oc, rd.xz);
    let c = dot(oc, oc) - rad * rad;
    let disc = b * b - a * c;
    if (disc <= 0.0) {
      return vec2f(1.0, 0.0);
    }
    let sd = sqrt(disc);
    t0 = max(t0, (-b - sd) / a);
    t1 = min(t1, (-b + sd) / a);
  } else if (dot(oc, oc) > rad * rad) {
    return vec2f(1.0, 0.0);
  }
  if (abs(rd.y) > 1e-6) {
    let ty0 = (y_min - ro.y) / rd.y;
    let ty1 = (y_max - ro.y) / rd.y;
    t0 = max(t0, min(ty0, ty1));
    t1 = min(t1, max(ty0, ty1));
  } else if (ro.y < y_min || ro.y > y_max) {
    return vec2f(1.0, 0.0);
  }
  return vec2f(t0, t1);
}

// Inner 3D Micro-Voxel Amanatides-Woo DDA: intersects crisp OMM pine-needle shoots & serrated birch sprigs!
fn trace_single_tree_omm_cards(
  ro: vec3f,
  rd: vec3f,
  td: TreeDesc,
  t_max_limit: f32,
  t_time: f32,
  sun_dir: vec3f,
  sun_col: vec3f,
  sky_amb: vec3f,
  mode_id: i32,
  acc_col: ptr<function, vec3f>,
  trans: ptr<function, f32>
) {
  let y_bot = td.base_y + td.height * select(0.14, 0.22, td.is_broadleaf);
  let y_top = td.base_y + td.height + 0.5;
  let span = intersect_tree_cylinder(ro, rd, td.xz, td.max_r + 0.35, y_bot, y_top, 0.25, t_max_limit);
  if (span.x >= span.y) {
    return;
  }

  let t_mid = 0.5 * (span.x + span.y);
  let omm_fade = 1.0 - smoothstep(106.0, 136.0, t_mid);
  if (omm_fade <= 0.02) {
    return;
  }

  let motion_lod = 1.0 - smoothstep(45.0, 105.0, t_mid);
  let y_mid_loc = clamp((ro.y + rd.y * t_mid) - td.base_y, 0.0, td.height);
  let wind_off = eval_wind_displacement(td.xz, y_mid_loc, td.height, td.h0, t_time, motion_lod);
  let tree_origin = vec3f(td.xz.x + wind_off.x, td.base_y, td.xz.y + wind_off.y);

  // Transform ray start into tree-local micro-voxel grid (`0.34m` fir shoots, `0.32m` birch sprigs!)
  let vox_s = select(0.34, 0.32, td.is_broadleaf);
  let inv_v = 1.0 / vox_s;
  let ro_loc = (ro - tree_origin) * inv_v;
  let rd_s = rd * inv_v;
  let t_start = span.x;
  let t_end = span.y;

  let p0 = ro_loc + rd_s * (t_start + 0.002);
  var vox = floor(p0);
  let step_v = sign(rd_s);
  let safe_rd = select(rd_s, vec3f(1e-6), abs(rd_s) < vec3f(1e-6));
  let t_delta = abs(1.0 / safe_rd);
  var t_next = ((vox + max(step_v, vec3f(0.0))) - p0) / safe_rd + vec3f(t_start + 0.002);

  var t_cur = t_start;
  let crown_y0 = td.height * select(0.15, 0.24, td.is_broadleaf);
  let crown_span = td.height - crown_y0;

  for (var vi = 0; vi < 26; vi++) {
    let t_exit_v = min(min(t_next.x, t_next.y), min(t_next.z, t_end));
    if (t_cur >= t_end || *trans < 0.03) {
      break;
    }

    // Check if this micro-voxel center lies inside the tree's organic branch whorl / sub-crown shell!
    let vc_loc = (vox + vec3f(0.5)) * vox_s;
    let r_xz = length(vc_loc.xz);
    let y_loc = vc_loc.y;
    var in_foliage_shell = false;
    var rad_ao = 0.7;

    if (y_loc >= crown_y0 - 0.3 && y_loc <= td.height + 0.35 && r_xz <= td.max_r + 0.2) {
      let vc = clamp((y_loc - crown_y0) / max(crown_span, 1.0), 0.0, 1.02);
      if (!td.is_broadleaf) {
        // Lush tiered drooping fir boughs with crisp needle tips extending past woody limbs + airy gaps between whorls!
        let max_r = td.max_r * pow(max(1.0 - vc * 0.96, 0.01), 0.75) * (0.88 + 0.16 * sin(vc * 17.0 + td.h2 * TAU));
        let ang = atan2(vc_loc.z, vc_loc.x);
        let y_droop = y_loc + 0.28 * r_xz + 0.038 * r_xz * r_xz;
        let whorl_h = 1.24;
        let tier_idx = floor(y_droop / whorl_h);
        let tier_ly = (fract(y_droop / whorl_h) - 0.5) * whorl_h;
        let bough_reach = max_r * (0.66 + 0.36 * cos(ang * 6.0 + tier_idx * 2.39996 + td.h1 * TAU));
        let whorl_band = mix(0.48, 0.28, clamp(r_xz / max(bough_reach, 0.25), 0.0, 1.0));
        if (r_xz <= bough_reach + 0.22 && abs(tier_ly) <= whorl_band && r_xz >= 0.14) {
          in_foliage_shell = true;
          rad_ao = clamp(0.20 + 0.80 * (r_xz / max(max_r, 0.30)), 0.18, 1.0);
        }
      } else {
        // Airy multi-lobe birch/aspen crown with hollow interior space around the white forked limbs!
        let env_p = sin(clamp(vc * 0.82 + 0.14, 0.08, 0.98) * PI);
        let max_r = td.max_r * max(env_p, 0.10);
        let ang = atan2(vc_loc.z, vc_loc.x);
        let lobe_mod = 0.72 + 0.28 * sin(ang * 4.0 + vc * 7.5 + td.h0 * TAU) * cos(vc * 9.0 + td.h2 * TAU);
        let outer_r = max_r * lobe_mod;
        let inner_r = outer_r * 0.26; // Hollow airy inner crown reveals white birch forks!
        if (r_xz <= outer_r && r_xz >= inner_r) {
          in_foliage_shell = true;
          rad_ao = clamp(0.24 + 0.76 * ((r_xz - inner_r) / max(outer_r - inner_r, 0.25)) * (0.5 + 0.5 * vc), 0.20, 1.0);
        }
      }
    }

    if (in_foliage_shell) {
      let rnd = hash33(vox + vec3f(td.h0 * 97.0, td.h1 * 53.0, td.h2 * 71.0));
      let fill_prob = select(0.96, 0.88, td.is_broadleaf);
      if (rnd.x < fill_prob) {
        // 3 crossed angled pine-needle fans for lush Douglas firs; 2 airy broadleaf sprigs for silver birch!
        let n_cards = select(3, 2, td.is_broadleaf);
        let radial_dir = normalize(vec3f(vc_loc.x, -0.22 * select(1.0, -0.3, td.is_broadleaf), vc_loc.z) + vec3f(1e-4, 0.0, 0.0));
        let flutter_ang = 0.16 * sin(t_time * 3.1 + rnd.y * TAU + r_xz * 1.8) * motion_lod;
        let pixel_w = max(0.0016, t_cur * 0.00086);

        for (var c_idx = 0; c_idx < n_cards; c_idx++) {
          let fc = f32(c_idx);
          let yaw_j = (rnd.y - 0.5) * 1.35 + fc * 1.05 + flutter_ang;
          let pitch_j = (rnd.z - 0.5) * 0.65 + select(0.18 + (fc - 1.0) * 0.72, 0.55 * (1.0 - fc * 1.6), td.is_broadleaf);

          // Build local card frame `(card_u, card_v, card_n)`
          let base_t = normalize(vec3f(
            radial_dir.x * cos(yaw_j) - radial_dir.z * sin(yaw_j),
            radial_dir.y,
            radial_dir.x * sin(yaw_j) + radial_dir.z * cos(yaw_j)
          ));
          let side_t = normalize(cross(vec3f(0.0, 1.0, 0.0), base_t));
          let up_t = cross(base_t, side_t);
          let card_n = normalize(up_t * cos(pitch_j) + side_t * sin(pitch_j));
          let card_v = normalize(cross(card_n, base_t));
          let card_u = base_t;

          let denom = dot(rd, card_n);
          if (abs(denom) > 0.08) {
            let jitter_off = (rnd - 0.5) * (vox_s * 0.24) + select(vec3f(0.0), vec3f(0.04, -0.03, 0.04), c_idx == 1);
            let card_center = tree_origin + vc_loc + jitter_off;
            let t_hit = dot(card_center - ro, card_n) / denom;
            if (t_hit >= t_cur && t_hit <= t_exit_v) {
              let h_off = (ro + rd * t_hit) - card_center;
              let uv = vec2f(dot(h_off, card_u), dot(h_off, card_v));
              let mask = eval_omm_card_mask(uv, td.is_broadleaf, rnd + vec3f(fc * 0.37), pixel_w);
              let cov = mask.x * omm_fade;
              if (cov > 0.04) {
                let p_hit = ro + rd * t_hit;
                // Perturb card normal slightly by chevron needle angle or leaf midrib V-fold!
                let n_shaded = normalize(card_n + card_v * mask.z * 0.38);
                var c_leaf = shade_omm_card_hit(
                  p_hit, rd, n_shaded, mask.y, rad_ao, mask.w, td.is_golden,
                  sun_dir, sun_col, sky_amb, mode_id
                );
                c_leaf = apply_aerial_fog(c_leaf, t_hit, rd, sun_dir, sun_col, mode_id);
                *acc_col += (*trans) * cov * c_leaf;
                *trans *= (1.0 - cov);
                if (*trans < 0.03) {
                  break;
                }
              }
            }
          }
        }
      }
    }

    // Advance 3D DDA to next micro-voxel
    t_cur = t_exit_v;
    if (t_next.x <= t_next.y && t_next.x <= t_next.z) {
      vox.x += step_v.x;
      t_next.x += t_delta.x;
    } else if (t_next.y <= t_next.z) {
      vox.y += step_v.y;
      t_next.y += t_delta.y;
    } else {
      vox.z += step_v.z;
      t_next.z += t_delta.z;
    }
  }
}

// Outer Dual-Layer 2D `TREE_CELL` Front-to-Back DDA: walks every tree cell crossed by `(ro, rd)` up to 136m!
fn trace_omm_foliage_layers(
  ro: vec3f,
  rd: vec3f,
  solid_dist: f32,
  t_time: f32,
  sun_dir: vec3f,
  sun_col: vec3f,
  sky_amb: vec3f,
  mode_id: i32
) -> vec4f {
  let t_max = min(solid_dist, 136.0);
  if (t_max <= 0.30 || (ro.y > 140.0 && rd.y > 0.15)) {
    return vec4f(0.0, 0.0, 0.0, 1.0);
  }

  let inv_c = 1.0 / TREE_CELL;
  let rd_xz = rd.xz * inv_c;
  let safe_rd = select(rd_xz, vec2f(1e-6), abs(rd_xz) < vec2f(1e-6));
  let step_2d = sign(rd_xz);
  let t_delta = abs(1.0 / safe_rd);

  // Layer 0 DDA state
  let p0 = (ro.xz + rd.xz * 0.25) * inv_c;
  var c0 = floor(p0);
  var tn0 = ((c0 + max(step_2d, vec2f(0.0))) - p0) / safe_rd + vec2f(0.25);
  var tc0 = 0.25;

  // Layer 1 DDA state (shifted by +HALF_CELL)
  let p1 = (ro.xz + vec2f(HALF_CELL) + rd.xz * 0.25) * inv_c;
  var c1 = floor(p1);
  var tn1 = ((c1 + max(step_2d, vec2f(0.0))) - p1) / safe_rd + vec2f(0.25);
  var tc1 = 0.25;

  var acc_col = vec3f(0.0);
  var trans = 1.0;

  // Unified front-to-back merge of Layer 0 & Layer 1 (up to 34 cell visits covers 136m cleanly!)
  for (var iter = 0; iter < 34; iter++) {
    if (trans < 0.03 || min(tc0, tc1) >= t_max) {
      break;
    }
    if (tc0 <= tc1) {
      let td = get_cell_tree_desc(c0, 0, mode_id, true);
      if (td.valid) {
        trace_single_tree_omm_cards(ro, rd, td, t_max, t_time, sun_dir, sun_col, sky_amb, mode_id, &acc_col, &trans);
      }
      if (tn0.x < tn0.y) {
        tc0 = tn0.x;
        c0.x += step_2d.x;
        tn0.x += t_delta.x;
      } else {
        tc0 = tn0.y;
        c0.y += step_2d.y;
        tn0.y += t_delta.y;
      }
    } else {
      let td = get_cell_tree_desc(c1, 1, mode_id, true);
      if (td.valid) {
        trace_single_tree_omm_cards(ro, rd, td, t_max, t_time, sun_dir, sun_col, sky_amb, mode_id, &acc_col, &trans);
      }
      if (tn1.x < tn1.y) {
        tc1 = tn1.x;
        c1.x += step_2d.x;
        tn1.x += t_delta.x;
      } else {
        tc1 = tn1.y;
        c1.y += step_2d.y;
        tn1.y += t_delta.y;
      }
    }
  }

  return vec4f(acc_col, trans);
}

// ============================================================================
// 6. Stage 1..3 Particles (Analytical World-Anchored Motes in optics_frag)
// ============================================================================
@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_out)) { return; }
  particles_out[idx] = Particle(vec4f(0.0), vec4f(0.0));
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  particles_out[idx] = particles_in[idx];
}

struct ParticleVertOut {
  @builtin(position) position: vec4f,
  @location(0) local_uv: vec2f,
  @location(1) color: vec3f,
  @location(2) dist_fade: f32,
};

@vertex
fn particle_vert(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> ParticleVertOut {
  return ParticleVertOut(vec4f(2.0, 2.0, 2.0, 1.0), vec2f(0.0), vec3f(0.0), 0.0);
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  if (in.dist_fade <= 0.001) {
    discard;
  }
  return vec4f(in.color, 1.0);
}

// ============================================================================
// 7. Solid Surface Shading, Stream Reflections & Volumetric Motes
// ============================================================================
fn shade_forest_surface(
  p: vec3f,
  rd: vec3f,
  n_geom: vec3f,
  hit: HitInfo,
  ray_dist: f32,
  sun_dir: vec3f,
  sun_col: vec3f,
  sky_amb: vec3f,
  mode_id: i32,
  t: f32,
  do_shadow: bool
) -> vec3f {
  let v = -rd;
  var n = n_geom;
  let micro_fade = 1.0 - smoothstep(14.0, 48.0, ray_dist);

  var albedo = vec3f(0.08, 0.14, 0.06);
  var rough = 0.72;
  var sss_col = vec3f(0.0);
  var ao = clamp(hit.aux, 0.20, 1.0);

  if (hit.mat == MAT_TERRAIN) {
    let h_val = hit.aux;
    ao = 0.84;
    let d_riv = abs(p.x - river_center_x(p.z));

    let tex_n = noise2d_grad(p.xz * 0.42).x * 0.5 + 0.5;
    let tex_fine = noise2d_grad(p.xz * 2.1).x * 0.5 + 0.5;
    var turf_blade = 0.5;
    if (micro_fade > 0.01 && n_geom.y > 0.64) {
      let g1 = noise2d_grad(p.xz * 14.0);
      let g2 = noise2d_grad(p.xz * 36.0 + vec2f(4.3, 9.1));
      n = normalize(n + vec3f(g1.y * 0.09 + g2.y * 0.05, 0.0, g1.z * 0.09 + g2.z * 0.05) * micro_fade);
      turf_blade = clamp(0.5 + 0.32 * g1.x + 0.22 * g2.x, 0.0, 1.0);
    }
    let moss_col = mix(vec3f(0.032, 0.105, 0.030), vec3f(0.115, 0.175, 0.048), tex_n * 0.45 + tex_fine * 0.25 + turf_blade * 0.30);
    let duff_col = mix(vec3f(0.092, 0.062, 0.034), vec3f(0.135, 0.088, 0.048), turf_blade);
    var ground_c = mix(duff_col, moss_col, smoothstep(0.66, 0.88, n_geom.y));

    let pebble = noise2d_grad(p.xz * 4.2);
    let shore_w = 1.0 - smoothstep(3.8, 6.4, d_riv);
    if (shore_w > 0.01 && micro_fade > 0.01) {
      n = normalize(n + vec3f(pebble.y, 0.0, pebble.z) * (0.09 * shore_w * micro_fade));
    }
    let wet_rock = mix(vec3f(0.068, 0.076, 0.082), vec3f(0.145, 0.135, 0.115), pebble.x * 0.5 + 0.5);
    ground_c = mix(ground_c, wet_rock, shore_w * 0.86);
    rough = mix(0.84, 0.44, shore_w * smoothstep(WATER_LEVEL + 0.42, WATER_LEVEL, p.y));

    let cliff_w = 1.0 - smoothstep(0.46, 0.68, n_geom.y);
    if (cliff_w > 0.01) {
      let rock_f1 = noise3d_fast(p * vec3f(0.09, 0.055, 0.09));
      let rock_f2 = noise3d_fast(p * vec3f(0.34, 0.22, 0.34));
      let frac = clamp(0.5 + 0.35 * rock_f1 + 0.22 * rock_f2, 0.0, 1.0);
      let granite = mix(vec3f(0.105, 0.11, 0.12), vec3f(0.215, 0.205, 0.19), frac);
      n = normalize(n + vec3f(rock_f2, rock_f1 * 0.4, -rock_f2) * (0.14 * cliff_w));
      ground_c = mix(ground_c, granite, cliff_w);
    }

    // Apply far-field `HEIGHTMAP` stamped forest coloration AFTER `cliff_w` so steep conifer spire sides
    // stay rich emerald-spruce green instead of turning into gray granite spikes!
    let far_canopy_w = smoothstep(104.0, 142.0, ray_dist)
                     * smoothstep(4.8, 9.5, d_riv)
                     * (1.0 - smoothstep(148.0, 198.0, p.y));
    if (far_canopy_w > 0.01) {
      let crown_hash = hash21(floor(p.xz / TREE_CELL));
      let larch_mix = smoothstep(0.76, 0.92, crown_hash) * select(0.32, 0.72, mode_id == 2);
      let spire_sun = smoothstep(0.22, 0.85, n_geom.y);
      var far_tree_c = mix(vec3f(0.014, 0.058, 0.024), vec3f(0.058, 0.142, 0.042), spire_sun * 0.65 + tex_n * 0.35);
      let far_larch_c = mix(vec3f(0.12, 0.10, 0.028), vec3f(0.30, 0.21, 0.048), spire_sun);
      far_tree_c = mix(far_tree_c, far_larch_c, larch_mix);
      ground_c = mix(ground_c, far_tree_c, far_canopy_w * 0.95);
      ao = mix(ao, 0.38 + 0.62 * spire_sun, far_canopy_w);
    }

    // Strict world-space-pinned snowline (`p.y`, invariant to camera altitude or ray_dist!)
    let snow_w = smoothstep(192.0, 238.0, p.y) * smoothstep(0.48, 0.74, n_geom.y);
    ground_c = mix(ground_c, vec3f(0.76, 0.82, 0.90), snow_w);
    albedo = ground_c;
  } else if (hit.mat == MAT_BARK_FIR) {
    // Crisp high-frequency vertical Douglas fir / redwood bark plates & crevices!
    let bk1 = noise3d_fast(p * vec3f(12.0, 2.2, 12.0));
    let bk2 = noise3d_fast(p * vec3f(32.0, 6.0, 32.0));
    if (micro_fade > 0.01) {
      n = normalize(n + vec3f(bk1 + bk2 * 0.55, bk2 * 0.20, -bk1 + bk2 * 0.45) * (0.26 * micro_fade));
    }
    let bark_grain = clamp(0.5 + 0.38 * bk1 + 0.22 * bk2, 0.0, 1.0);
    let redwood_bias = select(0.0, 0.45, mode_id == 2);
    albedo = mix(
      vec3f(0.082 + redwood_bias * 0.06, 0.048, 0.030),
      vec3f(0.185 + redwood_bias * 0.07, 0.108, 0.064),
      bark_grain
    );
    let trunk_moss = smoothstep(3.0, 0.35, p.y - eval_terrain_base_fast(p.xz)) * smoothstep(-0.1, 0.6, n.z);
    albedo = mix(albedo, vec3f(0.052, 0.138, 0.040), trunk_moss * 0.55);
    rough = 0.86;
  } else if (hit.mat == MAT_BARK_BIRCH) {
    let seed = hit.aux;
    let band_g = noise2d_grad(vec2f(p.y * 8.2 + seed * 19.0, (p.x + p.z) * 1.8));
    if (micro_fade > 0.01) {
      n = normalize(n + vec3f(band_g.z * 0.10, band_g.y * 0.18, -band_g.z * 0.10) * micro_fade);
    }
    let lenticel = smoothstep(0.42, 0.64, band_g.x);
    let base_dark = 1.0 - smoothstep(0.3, 1.35, p.y - eval_terrain_base_fast(p.xz));
    albedo = mix(vec3f(0.72, 0.71, 0.67), vec3f(0.065, 0.065, 0.075), max(lenticel * 0.88, base_dark * 0.82));
    rough = 0.66;
    ao = 0.86;
  } else if (hit.mat == MAT_NEEDLE_FIR) {
    // Mid-range proxy conifer (`> 88m`) matched seamlessly to near OMM needle palette!
    let shoot_tip = smoothstep(0.48, 0.96, ao);
    albedo = mix(vec3f(0.018, 0.068, 0.028), vec3f(0.082, 0.185, 0.048), shoot_tip);
    sss_col = vec3f(0.20, 0.38, 0.06) * (0.35 + 0.65 * shoot_tip);
    rough = 0.54;
  } else if (hit.mat == MAT_LEAF_BIRCH) {
    let is_golden = hit.aux >= 2.0 || mode_id == 2;
    ao = fract(hit.aux);
    if (ao < 0.05) { ao = 0.85; }
    albedo = select(
      mix(vec3f(0.036, 0.125, 0.032), vec3f(0.145, 0.285, 0.062), ao),
      mix(vec3f(0.17, 0.10, 0.022), vec3f(0.44, 0.27, 0.048), ao),
      is_golden
    );
    sss_col = select(vec3f(0.26, 0.50, 0.075), vec3f(0.60, 0.36, 0.055), is_golden);
    rough = 0.48;
  } else if (hit.mat == MAT_ROCK_MOSS) {
    let moss_cap = smoothstep(0.46, 0.74, n.y);
    albedo = mix(vec3f(0.11, 0.115, 0.125), vec3f(0.052, 0.145, 0.042), moss_cap);
    rough = mix(0.62, 0.88, moss_cap);
    ao = 0.80;
  } else if (hit.mat == MAT_FERN) {
    if (micro_fade > 0.01) {
      let pinna = sin((p.x + p.z) * 48.0) * cos((p.x - p.z) * 44.0);
      n = normalize(n + vec3f(pinna * 0.22, 0.0, -pinna * 0.22) * micro_fade);
    }
    albedo = mix(vec3f(0.042, 0.145, 0.038), vec3f(0.135, 0.29, 0.065), ao);
    sss_col = vec3f(0.25, 0.46, 0.08);
    rough = 0.52;
  }

  let ndl = max(dot(n, sun_dir), 0.0);
  let sun_vis = select(0.75, calc_dappled_sun_shadow(p + n_geom * 0.045, sun_dir, ray_dist, t, mode_id), do_shadow);

  let h_vec = normalize(sun_dir + v);
  let spec_pow = mix(36.0, 7.0, rough);
  let spec = pow(max(dot(n, h_vec), 0.0), spec_pow) * mix(0.15, 0.025, rough);
  let direct = (albedo * ndl + vec3f(spec)) * sun_col * sun_vis;

  let back_sun = pow(clamp(dot(rd, sun_dir) * 0.65 + 0.35, 0.0, 1.0), 2.4);
  let sss = sss_col * sun_col * back_sun * (0.22 + 0.78 * sun_vis) * ao;

  let sky_hemi = (0.48 + 0.58 * clamp(n.y, 0.0, 1.0)) * sky_amb * 1.28;
  let forest_bounce = (0.45 + 0.55 * clamp(-n.y * 0.5 + 0.5, 0.0, 1.0)) * select(vec3f(0.068, 0.110, 0.056), vec3f(0.095, 0.072, 0.046), mode_id == 2);
  let indirect = albedo * (sky_hemi + forest_bounce) * mix(0.45, 1.0, ao);

  return direct + sss + indirect;
}

fn trace_stream_reflection(ro: vec3f, rd: vec3f, sun_dir: vec3f, sun_col: vec3f, sky_amb: vec3f, mode_id: i32, t: f32) -> vec3f {
  var dist = 0.22;
  for (var i = 0; i < 24; i++) {
    let p = ro + rd * dist;
    let h = map_scene_solid(p, dist + 18.0, t, mode_id, false);
    if (h.d < 0.045) {
      let n = calc_surface_normal(p, h.mat, dist + 18.0, t, mode_id);
      return shade_forest_surface(p, rd, n, h, dist + 18.0, sun_dir, sun_col, sky_amb, mode_id, t, false);
    }
    dist += max(h.d * 1.2, 0.16);
    if (dist > 80.0) {
      break;
    }
  }
  // Quick approximate green canopy reflection tint when reflecting low upward angles beside forested banks!
  let sky_r = eval_alpine_sky(rd, sun_dir, mode_id, t);
  let canopy_vis = eval_fast_canopy_cone_vis(ro + rd * 8.5, mode_id);
  let refl_canopy = mix(vec3f(0.025, 0.075, 0.032), vec3f(0.06, 0.13, 0.045), clamp(rd.y * 2.0, 0.0, 1.0)) * (sun_col * 0.35 + sky_amb);
  return mix(refl_canopy, sky_r, smoothstep(0.15, 0.85, canopy_vis));
}

fn eval_world_forest_motes(ro: vec3f, rd: vec3f, max_dist: f32, sun_dir: vec3f, sun_col: vec3f, t: f32) -> vec3f {
  if (rd.y > 0.30) {
    return vec3f(0.0);
  }
  let sky_zenith_fade = 1.0 - smoothstep(0.12, 0.30, rd.y);
  let cell_s = 3.8;
  var acc = vec3f(0.0);
  var s = 1.5;
  for (var k = 0; k < 12; k++) {
    if (s >= min(max_dist, 24.0)) {
      break;
    }
    let p = ro + rd * s;
    let cid = floor(p / cell_s);
    let h0 = hash31(cid);
    if (h0 > 0.50) {
      let h1 = hash31(cid + vec3f(13.1, 7.7, 23.3));
      let h2 = hash31(cid + vec3f(31.7, 19.3, 5.1));
      let drift = vec3f(
        sin(t * 0.85 + h0 * TAU) * 0.45,
        -fract(t * 0.09 + h1) * 0.9 + 0.45,
        cos(t * 0.72 + h2 * TAU) * 0.45
      );
      let mote_pos = (cid + vec3f(0.5) + (vec3f(h0, h1, h2) - 0.5) * 0.52) * cell_s + drift;
      let to_m = mote_pos - ro;
      let t_proj = dot(to_m, rd);
      if (t_proj > 1.3 && t_proj < max_dist) {
        let d2 = dot(to_m - rd * t_proj, to_m - rd * t_proj);
        let rad = 0.014 + 0.015 * h1;
        if (d2 < rad * rad * 6.0) {
          let glow = exp(-d2 / (rad * rad)) * smoothstep(24.0, 4.0, t_proj) * smoothstep(1.3, 2.6, t_proj);
          let mote_tint = mix(vec3f(0.95, 0.88, 0.48), vec3f(0.62, 0.92, 0.42), h2);
          acc += mote_tint * sun_col * glow * 0.36 * sky_zenith_fade;
        }
      }
    }
    s += 1.65;
  }
  return acc;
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
  let t = frame.time * p_speed();
  let mode_id = i32(round(clamp(p_flight_mode(), 0.0, 2.0)));

  let abs_vr = abs(frame.vr180_mode);
  let is_spherical_vr = (abs_vr > 0.5) && (abs_vr < 2.5);
  let cam = compute_forest_flight_camera(t, is_spherical_vr);

  let local_x = dot(ray.dir, frame.rightward);
  let local_y = dot(ray.dir, frame.upward);
  let local_z = dot(ray.dir, frame.forward);
  let rd = normalize(local_x * cam.right + local_y * cam.up + local_z * cam.fwd);

  let eye_center = frame.camera_position - ray.eye_offset * frame.forward;
  let eye_delta = ray.origin - eye_center;
  let eye_lx = dot(eye_delta, frame.rightward);
  let eye_ly = dot(eye_delta, frame.upward);
  let eye_lz = dot(eye_delta, frame.forward);
  let ro = cam.pos + (eye_lx * cam.right + eye_ly * cam.up + eye_lz * cam.fwd) * cam.ipd_scale;

  let sun_dir = get_sun_direction(mode_id);
  let sun_col = select(
    vec3f(1.55, 1.38, 1.12),
    vec3f(1.85, 1.16, 0.62),
    mode_id == 2
  );
  let sky_amb = select(
    vec3f(0.18, 0.28, 0.42),
    vec3f(0.24, 0.19, 0.26),
    mode_id == 2
  );

  // 1. Primary Solid Geometry Raymarch (Terrain, Water, Near Woody Skeletons < 96m) with overshoot bisection!
  var dist = 0.14;
  var prev_dist = 0.14;
  var hit_found = false;
  var hit = HitInfo(0.0, MAT_SKY, 0.0);
  let max_dist = 2200.0;

  for (var step_i = 0; step_i < 168; step_i++) {
    let p = ro + rd * dist;
    hit = map_scene_solid(p, dist, t, mode_id, true);
    let surf_eps = 0.0013 + dist * 0.00058;
    if (hit.d < surf_eps) {
      // Exact bisection refinement if step crossed into steep mountain terrain (eliminates any horizon hole/sliver!)
      if (hit.d < -surf_eps * 2.0 && hit.mat == MAT_TERRAIN) {
        var lo = prev_dist;
        var hi = dist;
        for (var bi = 0; bi < 5; bi++) {
          let mid = 0.5 * (lo + hi);
          let pm = ro + rd * mid;
          let hm = eval_terrain_height(pm.xz, mid, true);
          if (pm.y < hm) {
            hi = mid;
          } else {
            lo = mid;
          }
        }
        dist = 0.5 * (lo + hi);
        let p_ref = ro + rd * dist;
        hit = HitInfo(0.0, MAT_TERRAIN, eval_terrain_height(p_ref.xz, dist, true));
      }
      hit_found = true;
      break;
    }
    if (p.y > 325.0 && rd.y > 0.05) {
      break;
    }
    prev_dist = dist;
    dist += max(hit.d * 0.94, surf_eps * 0.65);
    if (dist > max_dist) {
      break;
    }
  }

  let eff_dist = select(max_dist, dist, hit_found);

  // 2. TRUE PROCEDURAL OMM LEAF & PINE-NEEDLE MICRO-CARD DDA TRACER (0.25m .. min(solid_dist, 108m))!
  let omm_res = trace_omm_foliage_layers(ro, rd, eff_dist, t, sun_dir, sun_col, sky_amb, mode_id);
  let foliage_col = omm_res.rgb;
  let foliage_trans = omm_res.a;

  // 3. Shade background solid / sky ONLY when not 100% occluded by opaque foreground needles/leaves!
  var bg_col = vec3f(0.0);
  if (foliage_trans > 0.03) {
    if (hit_found) {
      let p_hit = ro + rd * dist;
      if (hit.mat == MAT_WATER) {
        let w_speed = 0.6 + p_wind_speed();
        let rip1 = noise2d_grad(p_hit.xz * vec2f(3.2, 2.4) + vec2f(0.0, t * 1.45 * w_speed));
        let rip2 = noise2d_grad(p_hit.xz * vec2f(7.5, 6.1) - vec2f(t * 0.8, -t * 1.9 * w_speed));
        let ripple_fade = 1.0 - smoothstep(14.0, 70.0, dist);
        let n_water = normalize(vec3f(
          (rip1.y * 0.030 + rip2.y * 0.015) * ripple_fade,
          1.0,
          (rip1.z * 0.030 + rip2.z * 0.015) * ripple_fade
        ));

        let water_depth = max(WATER_LEVEL - hit.aux, 0.02);
        let bed_p = vec3f(p_hit.x + n_water.x * water_depth * 0.35, hit.aux, p_hit.z + n_water.z * water_depth * 0.35);
        let peb = noise2d_grad(bed_p.xz * 4.5).x * 0.5 + 0.5;
        let bed_albedo = mix(vec3f(0.08, 0.075, 0.06), vec3f(0.20, 0.17, 0.13), peb);
        let caustic = pow(clamp(0.5 + 0.5 * rip1.x, 0.0, 1.0), 3.0) * exp(-water_depth * 1.4);
        let bed_sun = calc_dappled_sun_shadow(p_hit + vec3f(0.0, 0.05, 0.0), sun_dir, dist, t, mode_id);
        let absorb = exp(-vec3f(0.85, 0.30, 0.36) * water_depth * 1.65);
        var refr_col = bed_albedo * (sky_amb * 0.7 + sun_col * (0.45 + 0.75 * caustic) * bed_sun) * absorb;
        refr_col = mix(vec3f(0.018, 0.078, 0.070), refr_col, exp(-water_depth * 0.55));

        let foam = smoothstep(0.09, 0.01, water_depth) * smoothstep(0.52, 0.82, peb) * smoothstep(0.25, 0.72, rip1.x * 0.5 + 0.5);
        refr_col = mix(refr_col, vec3f(0.58, 0.66, 0.70) * (0.4 + 0.6 * bed_sun), foam * 0.34);

        let refl_rd = reflect(rd, n_water);
        let refl_col = trace_stream_reflection(p_hit + vec3f(0.0, 0.05, 0.0), refl_rd, sun_dir, sun_col, sky_amb, mode_id, t);
        let fres = fresnel_schlick(max(dot(-rd, n_water), 0.0), 0.028);
        let sun_glint = pow(max(dot(refl_rd, sun_dir), 0.0), 140.0) * 3.0 * bed_sun;
        bg_col = mix(refr_col, refl_col, fres) + sun_col * sun_glint;
      } else {
        let n_surf = calc_surface_normal(p_hit, hit.mat, dist, t, mode_id);
        bg_col = shade_forest_surface(p_hit, rd, n_surf, hit, dist, sun_dir, sun_col, sky_amb, mode_id, t, true);
      }
      bg_col = apply_aerial_fog(bg_col, dist, rd, sun_dir, sun_col, mode_id);
    } else {
      bg_col = eval_alpine_sky(rd, sun_dir, mode_id, t);
    }
  }

  var col = foliage_col + foliage_trans * bg_col;

  // 4. `Veil` Canopy-Shadowed Volumetric God-Rays (velvety 9-sample jittered + smooth zenith fade)
  let veil_strength = p_veil_mist();
  let veil_zenith_fade = smoothstep(0.58, 0.20, rd.y);
  if (veil_strength > 0.01 && veil_zenith_fade > 0.002) {
    let veil_max = min(eff_dist, 68.0);
    let n_samples = 9;
    let step_v = veil_max / f32(n_samples);
    let jitter = ign_dither(in.position.xy, frame.frame_index + frame.subframe_index * 7.0);
    let phase = mie_phase(clamp(dot(rd, sun_dir), -1.0, 1.0), 0.70);
    let shaft_tint = select(vec3f(1.0, 0.88, 0.62), vec3f(1.0, 0.64, 0.30), mode_id == 2);

    var veil_acc = vec3f(0.0);
    for (var vi = 0; vi < 9; vi++) {
      let sv = (f32(vi) + jitter) * step_v;
      if (sv > 0.4 && sv < veil_max) {
        let pv = ro + rd * sv;
        let valley_mist = exp(-max(pv.y - WATER_LEVEL, 0.0) * 0.052);
        if (valley_mist > 0.04) {
          let canopy_vis = eval_veil_canopy_transmittance(pv, sun_dir, mode_id);
          let scatter_w = valley_mist * canopy_vis * exp(-sv * 0.018) * step_v;
          veil_acc += shaft_tint * (0.12 + 2.15 * phase) * scatter_w * 0.0135;
        }
      }
    }
    col += veil_acc * veil_strength * veil_zenith_fade;
  }

  // 5. Depth-occluded 3D drifting sunlit pollen & birch leaf motes
  col += eval_world_forest_motes(ro, rd, eff_dist, sun_dir, sun_col, t);

  return vec4f(aces_tonemap(max(col, vec3f(0.0)) * 1.06), 1.0);
}
