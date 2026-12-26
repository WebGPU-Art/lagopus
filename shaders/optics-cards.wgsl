// Lagopus Optics — 3D Physical & Spatial-UI Info Card Primitives (`optics-cards.wgsl`)
// Single-source WGSL module for rendering crisp, mipmapped 3D cards, formula token strips,
// curved visionOS-style frosted glass HUDs, and 3D object callout leader lines.
//
// Bound automatically at `@group(2) @binding(6)` (mipmapped `Rgba8Unorm` `texture_2d_array<f32>`)
// with optional companion timeline storage buffer at `@group(3) @binding(1)`.

@group(2) @binding(6) var card_atlas_tex: texture_2d_array<f32>;

struct CardHit {
  hit: bool,
  t: f32,
  color: vec3f,
  alpha: f32,
  normal: vec3f,
  uv: vec2f,
};

const CARD_STYLE_MATTE_PAPER: u32 = 0u;
const CARD_STYLE_FROSTED_GLASS: u32 = 1u;
const CARD_STYLE_BLUEPRINT_PANEL: u32 = 2u;

fn card_empty_hit() -> CardHit {
  return CardHit(false, 1e6, vec3f(0.0), 0.0, vec3f(0.0, 0.0, 1.0), vec2f(0.0));
}

fn card_quat_rot_inv(q: vec4f, v: vec3f) -> vec3f {
  let qi = vec4f(-q.xyz, q.w);
  let t = 2.0 * cross(qi.xyz, v);
  return v + qi.w * t + cross(qi.xyz, t);
}

fn card_quat_rot_fwd(q: vec4f, v: vec3f) -> vec3f {
  let t = 2.0 * cross(q.xyz, v);
  return v + q.w * t + cross(q.xyz, t);
}

fn card_sd_round_rect2d(p: vec2f, half_ext: vec2f, r: f32) -> f32 {
  let q = abs(p) - (half_ext - vec2f(r));
  return length(max(q, vec2f(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

// Deterministic normalized UV bounds `[u0, v0, u1, v1]` for formula token pill `idx` out of `count`,
// matching `computeCardTokenUvRect` in `runtime/scene-cards.mjs` and `tools/native-renderer/src/cards.rs`.
fn card_token_uv_rect(idx: i32, count: i32, has_caption: bool) -> vec4f {
  let n = max(1.0, f32(count));
  let pad_u = 60.0 / 1408.0;
  let gap_u = min(18.0 / 1408.0, 0.22 / n);
  let avail_u = 1.0 - 2.0 * pad_u - gap_u * (n - 1.0);
  let pill_w = min(136.0 / 1408.0, avail_u / n);
  let total_w = pill_w * n + gap_u * (n - 1.0);
  let start_u = 0.5 - total_w * 0.5;
  let u0 = start_u + f32(idx) * (pill_w + gap_u);
  let v0 = select(208.0 / 896.0, 194.0 / 896.0, has_caption);
  let v1 = select(326.0 / 896.0, 302.0 / 896.0, has_caption);
  return vec4f(u0, v0, u0 + pill_w, v1);
}

// Deterministic normalized UV bounds `[u0, v0, u1, v1]` for structured row `idx` out of `count`.
fn card_row_uv_rect(idx: i32, count: i32) -> vec4f {
  let n = max(1.0, f32(count));
  let top_v = 374.0 / 896.0;
  let bot_v = 846.0 / 896.0;
  let gap_v = 14.0 / 896.0;
  let row_h = (bot_v - top_v - gap_v * (n - 1.0)) / n;
  let v0 = top_v + f32(idx) * (row_h + gap_v);
  return vec4f(36.0 / 1408.0, v0, 1.0 - 36.0 / 1408.0, v0 + row_h);
}

// Analytical ray-cone mipmap LOD selection so text stays crisp up close and completely free of
// aliasing shimmer at distance or steep VR grazing angles!
fn compute_card_mip_lod(hit_t: f32, cos_incident: f32, card_size_world: vec2f, tex_dims: vec2f) -> f32 {
  let vp_wh = active_viewport_wh();
  let min_res = max(min(vp_wh.x, vp_wh.y), 512.0);
  let pixel_cone_world = (1.35 * max(hit_t, 0.05)) / min_res;
  let grazing = clamp(abs(cos_incident), 0.18, 1.0);
  let texels_per_world = max(
    tex_dims.x / max(card_size_world.x, 1e-3),
    tex_dims.y / max(card_size_world.y, 1e-3)
  );
  let footprint_texels = (pixel_cone_world / grazing) * texels_per_world;
  let max_mip = max(0.0, f32(textureNumLevels(card_atlas_tex)) - 1.0);
  return clamp(log2(max(footprint_texels, 1.0)) - 0.35, 0.0, max_mip);
}

// Samples a card layer with 4-tap rotated-grid supersampling + analytical mip LOD + sRGB->linear decode,
// then applies optional live active-token highlight, active-row spotlight, and progress bar!
fn sample_card_surface_linear(
  uv: vec2f,
  layer_idx: i32,
  mip_lod: f32,
  active_token_idx: i32,
  token_count: i32,
  has_caption: bool,
  active_row_idx: i32,
  row_count: i32,
  progress_01: f32,
  accent_lin: vec3f
) -> vec4f {
  let tex_dims = vec2f(textureDimensions(card_atlas_tex, 0));
  let lod_scale = exp2(floor(mip_lod));
  let du = (0.34 * lod_scale) / max(tex_dims.x, 1.0);
  let dv = (0.34 * lod_scale) / max(tex_dims.y, 1.0);
  let max_layer = max(i32(textureNumLayers(card_atlas_tex)) - 1, 0);
  let safe_layer = clamp(layer_idx, 0, max_layer);

  let s0 = textureSampleLevel(card_atlas_tex, scene_sampler, clamp(uv + vec2f(-du, -dv * 0.5), vec2f(0.001), vec2f(0.999)), safe_layer, mip_lod);
  let s1 = textureSampleLevel(card_atlas_tex, scene_sampler, clamp(uv + vec2f( du * 0.5, -dv), vec2f(0.001), vec2f(0.999)), safe_layer, mip_lod);
  let s2 = textureSampleLevel(card_atlas_tex, scene_sampler, clamp(uv + vec2f(-du * 0.5,  dv), vec2f(0.001), vec2f(0.999)), safe_layer, mip_lod);
  let s3 = textureSampleLevel(card_atlas_tex, scene_sampler, clamp(uv + vec2f( du,  dv * 0.5), vec2f(0.001), vec2f(0.999)), safe_layer, mip_lod);

  let avg = (s0 + s1 + s2 + s3) * 0.25;
  // Decode sRGB card artwork into linear scene radiance with comfortable anti-glare reading gain
  var col_lin = pow(clamp(avg.rgb, vec3f(0.0), vec3f(1.0)), vec3f(2.2)) * 0.88;
  var alpha = clamp(avg.a, 0.0, 1.0);

  // Live active formula token highlight (e.g. highlighting `R'` while the Rubik's face rotates!)
  if (token_count > 0 && active_token_idx >= 0 && active_token_idx < token_count) {
    let tr = card_token_uv_rect(active_token_idx, token_count, has_caption);
    let center = vec2f((tr.x + tr.z) * 0.5, (tr.y + tr.w) * 0.5);
    let half_e = vec2f((tr.z - tr.x) * 0.5, (tr.w - tr.y) * 0.5);
    let d_tok = card_sd_round_rect2d(uv - center, half_e, 0.014);
    let inside = 1.0 - smoothstep(-0.002, 0.003, d_tok);
    let ring = (1.0 - smoothstep(0.0, 0.0055, abs(d_tok))) * 0.95;
    // Gently dim inactive tokens in the token band so the executing token pops cleanly
    let band_top = select(204.0 / 896.0, 182.0 / 896.0, has_caption);
    let band_bot = select(330.0 / 896.0, 312.0 / 896.0, has_caption);
    if (uv.y >= band_top && uv.y <= band_bot) {
      col_lin *= mix(0.74, 1.18, inside);
    }
    col_lin = mix(col_lin, accent_lin * 1.15, ring * 0.82);
  }

  // Live active step row highlight + left reading indicator bar
  if (row_count > 0 && active_row_idx >= 0 && active_row_idx < row_count) {
    let rr = card_row_uv_rect(active_row_idx, row_count);
    let r_ctr = vec2f((rr.x + rr.z) * 0.5, (rr.y + rr.w) * 0.5);
    let r_half = vec2f((rr.z - rr.x) * 0.5, (rr.w - rr.y) * 0.5);
    let d_row = card_sd_round_rect2d(uv - r_ctr, r_half, 0.015);
    let in_row = 1.0 - smoothstep(-0.002, 0.003, d_row);
    if (uv.y >= 370.0 / 896.0 && uv.y <= 850.0 / 896.0) {
      col_lin *= mix(0.84, 1.10, in_row);
    }
    let left_bar = in_row * smoothstep(rr.x - 0.002, rr.x + 0.002, uv.x) * (1.0 - smoothstep(rr.x + 0.007, rr.x + 0.011, uv.x));
    col_lin = mix(col_lin, accent_lin * 1.1, left_bar * 0.92);
  }

  // Optional bottom progress hairline (`progress_01 >= 0.0`)
  if (progress_01 >= 0.0 && uv.y >= 0.976 && uv.y <= 0.986 && uv.x >= 0.032 && uv.x <= 0.968) {
    let u_bar = (uv.x - 0.032) / 0.936;
    let bar_col = select(vec3f(0.28, 0.32, 0.38), accent_lin, u_bar <= clamp(progress_01, 0.0, 1.0));
    col_lin = mix(col_lin, bar_col, 0.88);
    alpha = max(alpha, 0.95);
  }

  return vec4f(col_lin, alpha);
}

// Analytical 3D die-cut planar card intersection (matte paper stock, frosted glass HUD, or blueprint plaque)
fn trace_planar_card(
  ro: vec3f,
  rd: vec3f,
  card_center: vec3f,
  card_quat: vec4f,
  half_size_xy: vec2f,
  thickness: f32,
  corner_radius: f32,
  layer_idx: i32,
  style: u32,
  active_token_idx: i32,
  token_count: i32,
  has_caption: bool,
  active_row_idx: i32,
  row_count: i32,
  progress_01: f32,
  accent_lin: vec3f,
  light_dir: vec3f
) -> CardHit {
  let ro_l = card_quat_rot_inv(card_quat, ro - card_center);
  let rd_l = card_quat_rot_inv(card_quat, rd);

  let hz = max(thickness, 0.002);
  let inv_d = 1.0 / select(rd_l, sign(rd_l) * 1e-6, abs(rd_l) < vec3f(1e-6));
  let t0 = (-vec3f(half_size_xy, hz) - ro_l) * inv_d;
  let t1 = ( vec3f(half_size_xy, hz) - ro_l) * inv_d;
  let tmin3 = min(t0, t1);
  let tmax3 = max(t0, t1);
  let t_near = max(max(tmin3.x, tmin3.y), tmin3.z);
  let t_far = min(min(tmax3.x, tmax3.y), tmax3.z);

  if (t_far < max(t_near, 1e-3) || t_near < 1e-3) {
    return card_empty_hit();
  }

  var t_hit = t_near;
  var hp = ro_l + rd_l * t_hit;
  let d_round0 = card_sd_round_rect2d(hp.xy, half_size_xy, corner_radius);
  if (d_round0 > 0.0) {
    // Oblique ray entered the AABB corner outside the rounded fillet: march the extruded 2D rounded side within [t_near, t_far]!
    let xy_speed = length(rd_l.xy);
    if (xy_speed < 1e-5) {
      return card_empty_hit();
    }
    var tm = t_near + d_round0 / xy_speed;
    var hit_side = false;
    for (var st = 0u; st < 10u; st++) {
      if (tm > t_far) {
        break;
      }
      let p_cand = ro_l + rd_l * tm;
      let dr = card_sd_round_rect2d(p_cand.xy, half_size_xy, corner_radius);
      if (dr <= 2e-4) {
        t_hit = tm;
        hp = p_cand;
        hit_side = true;
        break;
      }
      tm += max(dr / xy_speed, 2e-4);
    }
    if (!hit_side || abs(hp.z) > hz + 1e-3) {
      return card_empty_hit();
    }
  }

  let is_front = abs(hp.z - hz) < 1e-3 && rd_l.z < 0.0;
  let is_back = abs(hp.z + hz) < 1e-3 && rd_l.z > 0.0;
  var local_n = vec3f(0.0, 0.0, 1.0);
  if (is_back) {
    local_n = vec3f(0.0, 0.0, -1.0);
  } else if (!is_front) {
    let eps = 1e-3;
    let gx = card_sd_round_rect2d(hp.xy + vec2f(eps, 0.0), half_size_xy, corner_radius) -
             card_sd_round_rect2d(hp.xy - vec2f(eps, 0.0), half_size_xy, corner_radius);
    let gy = card_sd_round_rect2d(hp.xy + vec2f(0.0, eps), half_size_xy, corner_radius) -
             card_sd_round_rect2d(hp.xy - vec2f(0.0, eps), half_size_xy, corner_radius);
    local_n = normalize(vec3f(gx, gy, 0.0));
  }
  let wn = normalize(card_quat_rot_fwd(card_quat, local_n));

  if (!is_front) {
    // Bevel / backing board material
    let base_rim = select(vec3f(0.14, 0.17, 0.23), vec3f(0.22, 0.28, 0.38), style == CARD_STYLE_FROSTED_GLASS);
    let ndl = max(dot(wn, normalize(light_dir)), 0.0);
    let rim_col = base_rim * (0.45 + 0.75 * ndl);
    let rim_alpha = select(1.0, 0.88, style == CARD_STYLE_FROSTED_GLASS);
    return CardHit(true, t_hit, rim_col, rim_alpha, wn, vec2f(0.5));
  }

  let u = clamp(hp.x / (half_size_xy.x * 2.0) + 0.5, 0.001, 0.999);
  let v = clamp(0.5 - hp.y / (half_size_xy.y * 2.0), 0.001, 0.999);
  let uv = vec2f(u, v);

  let tex_dims = vec2f(textureDimensions(card_atlas_tex, 0));
  let mip_lod = compute_card_mip_lod(t_hit, dot(-rd, wn), half_size_xy * 2.0, tex_dims);
  let surf = sample_card_surface_linear(
    uv,
    layer_idx,
    mip_lod,
    active_token_idx,
    token_count,
    has_caption,
    active_row_idx,
    row_count,
    progress_01,
    accent_lin
  );

  let l_norm = normalize(light_dir);
  let ndl = max(dot(wn, l_norm), 0.0);
  var shaded = surf.rgb;
  var out_alpha = surf.a;

  if (style == CARD_STYLE_FROSTED_GLASS) {
    // Frosted spatial acrylic: crisp emissive/lit UI ink + subtle Fresnel glass rim
    let fresnel = pow(1.0 - clamp(dot(-rd, wn), 0.0, 1.0), 4.0);
    let h_vec = normalize(l_norm - rd);
    let spec = pow(max(dot(wn, h_vec), 0.0), 48.0) * 0.14;
    shaded = surf.rgb * (0.94 + 0.14 * ndl) + vec3f(0.55, 0.72, 0.95) * (fresnel * 0.14) + vec3f(spec);
    out_alpha = clamp(max(surf.a, 0.78 + 0.14 * fresnel), 0.0, 1.0);
  } else {
    // Low-glare matte physical card stock (zero harsh hotspot so text stays effortlessly readable in VR!)
    let lambert = 0.84 + 0.24 * ndl;
    shaded = surf.rgb * lambert;
    out_alpha = 1.0;
  }

  return CardHit(true, t_hit, shaded, out_alpha, wn, uv);
}

// Analytical ergonomic cylindrical curved VR HUD card centered around `cyl_axis_origin` (+Y axis),
// keeping edges perpendicular to viewer gaze in VR180 / VR360 / Spatial Video!
fn trace_curved_hud_card(
  ro: vec3f,
  rd: vec3f,
  cyl_origin: vec3f,
  radius: f32,
  center_yaw_rad: f32,
  arc_width_rad: f32,
  center_y: f32,
  half_height_y: f32,
  layer_idx: i32,
  style: u32,
  active_token_idx: i32,
  token_count: i32,
  has_caption: bool,
  active_row_idx: i32,
  row_count: i32,
  progress_01: f32,
  accent_lin: vec3f
) -> CardHit {
  let rel = ro - cyl_origin;
  let a = dot(rd.xz, rd.xz);
  if (a < 1e-7) {
    return card_empty_hit();
  }
  let b = dot(rel.xz, rd.xz);
  let c = dot(rel.xz, rel.xz) - radius * radius;
  let disc = b * b - a * c;
  if (disc < 0.0) {
    return card_empty_hit();
  }
  let s_disc = sqrt(disc);
  let t_cands = array<f32, 2>((-b - s_disc) / a, (-b + s_disc) / a);
  let half_arc = max(arc_width_rad * 0.5, 1e-3);
  let half_w_world = radius * half_arc;
  let corner_r = min(half_w_world, half_height_y) * 0.07;

  var found = false;
  var t_hit = 0.0;
  var hp = vec3f(0.0);
  var dy = 0.0;
  var d_yaw = 0.0;

  for (var ci = 0; ci < 2; ci++) {
    let tc = t_cands[ci];
    if (tc <= 1e-3) {
      continue;
    }
    let cand_hp = rel + rd * tc;
    let cand_dy = cand_hp.y - center_y;
    if (abs(cand_dy) > half_height_y) {
      continue;
    }
    let ang = atan2(cand_hp.x, -cand_hp.z);
    var cand_dyaw = ang - center_yaw_rad;
    cand_dyaw = atan2(sin(cand_dyaw), cos(cand_dyaw));
    if (abs(cand_dyaw) > half_arc) {
      continue;
    }
    let local_xy = vec2f(cand_dyaw * radius, cand_dy);
    if (card_sd_round_rect2d(local_xy, vec2f(half_w_world, half_height_y), corner_r) > 0.0) {
      continue;
    }
    found = true;
    t_hit = tc;
    hp = cand_hp;
    dy = cand_dy;
    d_yaw = cand_dyaw;
    break;
  }

  if (!found) {
    return card_empty_hit();
  }

  let u = clamp(d_yaw / (2.0 * half_arc) + 0.5, 0.001, 0.999);
  let v = clamp(0.5 - dy / (2.0 * half_height_y), 0.001, 0.999);
  let uv = vec2f(u, v);

  var wn = normalize(vec3f(-hp.x, 0.0, -hp.z));
  if (dot(wn, -rd) < 0.0) {
    wn = -wn;
  }

  let tex_dims = vec2f(textureDimensions(card_atlas_tex, 0));
  let mip_lod = compute_card_mip_lod(t_hit, dot(-rd, wn), vec2f(half_w_world * 2.0, half_height_y * 2.0), tex_dims);
  let surf = sample_card_surface_linear(
    uv,
    layer_idx,
    mip_lod,
    active_token_idx,
    token_count,
    has_caption,
    active_row_idx,
    row_count,
    progress_01,
    accent_lin
  );

  let fresnel = pow(1.0 - clamp(dot(-rd, wn), 0.0, 1.0), 4.0);
  var col = surf.rgb * 0.96;
  var alpha = surf.a;
  if (style == CARD_STYLE_FROSTED_GLASS) {
    col += vec3f(0.48, 0.68, 0.96) * (fresnel * 0.16);
    alpha = clamp(max(surf.a, 0.78 + 0.15 * fresnel), 0.0, 1.0);
  } else {
    alpha = 1.0;
  }
  return CardHit(true, t_hit, col, alpha, wn, uv);
}

// Smooth anti-aliased 3D callout leader line + glowing anchor bead connecting a floating card
// `anchor_on_card` to a specific 3D object feature `target_on_object` (occluded by `scene_depth_t`).
fn eval_card_leader_line(
  ro: vec3f,
  rd: vec3f,
  anchor_on_card: vec3f,
  target_on_object: vec3f,
  line_radius: f32,
  color_lin: vec3f,
  scene_depth_t: f32
) -> vec3f {
  let seg = target_on_object - anchor_on_card;
  let w0 = ro - anchor_on_card;
  let a = dot(rd, rd);
  let b = dot(rd, seg);
  let c = dot(seg, seg);
  let d = dot(rd, w0);
  let e = dot(seg, w0);
  let denom = a * c - b * b;

  var s_ray = 0.0;
  var t_seg = 0.0;
  if (denom > 1e-6) {
    t_seg = clamp((a * e - b * d) / denom, 0.0, 1.0);
    s_ray = (b * t_seg - d) / a;
  } else {
    t_seg = clamp(e / max(c, 1e-6), 0.0, 1.0);
    s_ray = -d / a;
  }

  if (s_ray <= 0.02 || s_ray > scene_depth_t + line_radius * 2.0) {
    return vec3f(0.0);
  }

  let p_ray = ro + rd * s_ray;
  let p_seg = anchor_on_card + seg * t_seg;
  let dist_line = length(p_ray - p_seg);
  let vp_wh = active_viewport_wh();
  let aa = max(line_radius * 0.45, (1.5 * s_ray) / max(min(vp_wh.x, vp_wh.y), 512.0));
  let line_mask = 1.0 - smoothstep(line_radius - aa, line_radius + aa, dist_line);

  // Target endpoint anchor bead
  let to_target = target_on_object - ro;
  let t_dot = dot(to_target, rd);
  var bead_mask = 0.0;
  if (t_dot > 0.02 && t_dot <= scene_depth_t + line_radius * 4.0) {
    let d_bead = length(ro + rd * t_dot - target_on_object);
    let bead_r = line_radius * 2.8;
    bead_mask = 1.0 - smoothstep(bead_r - aa, bead_r + aa, d_bead);
  }

  return color_lin * clamp(line_mask * 0.85 + bead_mask * 1.15, 0.0, 1.25);
}
