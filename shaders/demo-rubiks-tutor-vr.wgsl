// Lagopus Stereo 3D / VR180 & Apple Spatial Video Interactive Mathematical Lecture Shader
// Demo: `:rubiks-tutor-vr` ("三维魔方空间数学 VR 讲堂")
// Single-source WGSL shared 100% between Browser WebGPU (`runtime/optics-host.mjs`)
// and Native Rust (`tools/native-renderer`).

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
@group(2) @binding(6) var sheet_atlas_tex: texture_2d_array<f32>;

@group(3) @binding(1) var<storage, read> tutor_timeline: array<vec4f>;

// ============================================================================
// Quaternion & Smooth Interpolation Helpers
// ============================================================================
fn smootherstep01(x: f32) -> f32 {
  let t = clamp(x, 0.0, 1.0);
  return t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
}

fn quat_axis_angle(axis: vec3f, angle: f32) -> vec4f {
  let ha = angle * 0.5;
  return vec4f(axis * sin(ha), cos(ha));
}

fn quat_mul(a: vec4f, b: vec4f) -> vec4f {
  return vec4f(
    a.w * b.xyz + b.w * a.xyz + cross(a.xyz, b.xyz),
    a.w * b.w - dot(a.xyz, b.xyz)
  );
}

fn quat_rot(q: vec4f, v: vec3f) -> vec3f {
  let t = 2.0 * cross(q.xyz, v);
  return v + q.w * t + cross(q.xyz, t);
}

fn axis_unit_vec(ax: u32) -> vec3f {
  if (ax == 0u) {
    return vec3f(1.0, 0.0, 0.0);
  }
  if (ax == 1u) {
    return vec3f(0.0, 1.0, 0.0);
  }
  return vec3f(0.0, 0.0, 1.0);
}

// ============================================================================
// Stage 0 & Stage 1: O(log N) Timeline Lookup & Per-Frame 3D Piece Transform
// ============================================================================
fn write_fallback_cube_piece(idx: u32, t: f32) {
  let q_g = normalize(quat_mul(
    quat_axis_angle(vec3f(1.0, 0.0, 0.0), 0.38 + 0.08 * sin(t * 0.31)),
    quat_axis_angle(vec3f(0.0, 1.0, 0.0), -0.54 + 0.32 * sin(t * 0.37))
  ));
  // Smooth 3-card cycle (8s per card) + alternating R (+X) / U (+Y) slice rotations & gentle breathing explosion!
  let card_idx = f32(u32(floor(t / 8.0)) % 3u);
  let row_idx = u32(floor(fract(t / 8.0) * 3.0)) % 3u;
  let v_top = 0.422 + f32(row_idx) * 0.178;
  let v_bot = v_top + 0.154;
  let prog = fract(t / 24.0);

  let step_slot = u32(floor(t / 1.6)) % 4u;
  let step_u = smootherstep01(clamp(fract(t / 1.6) * 1.35, 0.0, 1.0));
  let turn_axis = select(0u, 1u, (step_slot & 1u) != 0u);
  let turn_sgn = select(-1.0, 1.0, step_slot >= 2u);
  let turn_ang = select(turn_sgn * 1.5707963 * step_u, 0.0, card_idx < 0.5);
  let breath_exp = select(0.06, 0.48 + 0.22 * sin(t * 0.8), card_idx < 0.5) + p_explode_boost() * 0.65;

  if (idx == 0u) {
    let mir_w = clamp(0.88 * p_mirror_gain(), 0.0, 1.0);
    particles_out[0] = Particle(vec4f(card_idx, 30.0, mir_w, 1.0 + card_idx), vec4f(v_top, v_bot, prog, step_u));
    return;
  }
  if (idx == 1u) {
    particles_out[1] = Particle(q_g, vec4f(f32(turn_axis), turn_ang, breath_exp, 0.0));
    return;
  }
  let p_idx = idx - 2u;
  if (p_idx < 27u) {
    let s0 = 2u + p_idx * 2u;
    let ix = i32(p_idx % 3u) - 1;
    let iy = i32((p_idx / 3u) % 3u) - 1;
    let iz = i32(p_idx / 9u) - 1;
    if (ix == 0 && iy == 0 && iz == 0) {
      // Slot 13 -> central brass 6-axis spider hub!
      let q_inv0 = vec4f(-q_g.xyz, q_g.w);
      particles_out[s0] = Particle(vec4f(vec3f(0.0), 0.52), vec4f(0.28, 0.28, 0.28, 0.98));
      particles_out[s0 + 1u] = Particle(q_inv0, vec4f(34.0, 8.0, 0.0, 0.0));
      return;
    }
    var cur_i = vec3i(ix, iy, iz);
    var q_p = vec4f(0.0, 0.0, 0.0, 1.0);
    // Preserve all completed quarter-turns of the 4-move prefix (R, U, R', U') before the current fractional turn!
    if (card_idx >= 0.5) {
      for (var m = 0u; m < step_slot; m = m + 1u) {
        let m_ax = select(0u, 1u, (m & 1u) != 0u);
        let m_sgn = select(-1.0, 1.0, m >= 2u);
        let m_in = select(cur_i.x == 1, cur_i.y == 1, m_ax == 1u);
        if (m_in) {
          let q_m = quat_axis_angle(axis_unit_vec(m_ax), m_sgn * 1.5707963);
          let rp = quat_rot(q_m, vec3f(f32(cur_i.x), f32(cur_i.y), f32(cur_i.z)));
          cur_i = vec3i(i32(round(rp.x)), i32(round(rp.y)), i32(round(rp.z)));
          q_p = normalize(quat_mul(q_m, q_p));
        }
      }
    }
    var c_loc = vec3f(f32(cur_i.x), f32(cur_i.y), f32(cur_i.z));
    let rad_sum = abs(cur_i.x) + abs(cur_i.y) + abs(cur_i.z);
    if (breath_exp > 0.001) {
      let rb = select(select(1.05, 1.30, rad_sum == 2), 1.54, rad_sum == 3);
      c_loc *= 1.0 + breath_exp * rb * 0.56;
    }
    let in_slice = select(cur_i.x == 1, cur_i.y == 1, turn_axis == 1u);
    if (in_slice && abs(turn_ang) > 1e-4) {
      let q_sl = quat_axis_angle(axis_unit_vec(turn_axis), turn_ang);
      c_loc = quat_rot(q_sl, c_loc);
      q_p = normalize(quat_mul(q_sl, q_p));
    }
    let c_w = quat_rot(q_g, c_loc);
    let q_w = normalize(quat_mul(q_g, q_p));
    let q_inv = vec4f(-q_w.xyz, q_w.w);
    let c0 = select(0u, 5u, ix == 1);
    let c1 = select(0u, 6u, ix == -1);
    let c2 = select(0u, 1u, iy == 1);
    let c3 = select(0u, 2u, iy == -1);
    let c4 = select(0u, 3u, iz == 1);
    let c5 = select(0u, 4u, iz == -1);
    let p_c012 = f32(c0 | (c1 << 5u) | (c2 << 10u));
    let p_c345 = f32(c3 | (c4 << 5u) | (c5 << 10u));
    let is_spot = in_slice || (ix == 1 && iy == 1);
    let xr = clamp(p_xray(), 0.0, 1.5);
    let alpha = select(clamp(0.95 - xr * 0.52, 0.16, 0.95), 0.96, is_spot);
    let flags = select(1.0, 33.0, ix == 1 && iy == 1 && iz == 1);
    particles_out[s0] = Particle(vec4f(c_w, 0.86), vec4f(0.47, 0.47, 0.47, alpha));
    particles_out[s0 + 1u] = Particle(q_inv, vec4f(flags, p_c012, p_c345, 0.0));
  } else if (p_idx >= 27u && p_idx < 30u) {
    // 3 steel 6-axis core shafts along X, Y, Z!
    let ax = p_idx - 27u;
    let s0 = 2u + p_idx * 2u;
    let q_inv = vec4f(-q_g.xyz, q_g.w);
    let hext = select(select(vec3f(0.86, 0.11, 0.11), vec3f(0.11, 0.86, 0.11), ax == 1u), vec3f(0.11, 0.11, 0.86), ax == 2u);
    particles_out[s0] = Particle(vec4f(vec3f(0.0), 0.95), vec4f(hext, 0.96));
    particles_out[s0 + 1u] = Particle(q_inv, vec4f(2.0, 9.0, 0.0, 0.0));
  } else if (idx >= 192u && idx < 256u) {
    let fi = f32(idx - 192u);
    let a = fi * 0.618034 * TAU + t * 0.04;
    let r = 180.0 + 110.0 * hash11(fi * 1.7);
    let y = (hash11(fi * 3.1) - 0.5) * 210.0;
    particles_out[idx] = Particle(vec4f(cos(a) * r, y, sin(a) * r - 180.0, fi / 64.0), vec4f(0.0, 0.0, 0.0, 1.4));
  }
}

fn eval_timeline_into_particles(idx: u32) {
  let n_total = arrayLength(&particles_out);
  if (idx >= n_total) {
    return;
  }
  let tl_len = arrayLength(&tutor_timeline);
  let t_query = max(0.0, frame.time + p_time_offset());
  if (tl_len < 245u) {
    if (idx < 32u || idx >= 192u) {
      write_fallback_cube_piece(idx, t_query);
    }
    return;
  }

  let hdr_global = tutor_timeline[0];
  let n_segs = u32(max(1.0, round(hdr_global.x)));
  let stride = u32(max(244.0, round(hdr_global.y)));
  let total_dur = max(1.0, hdr_global.z);

  // Binary search segment s in [0 .. n_segs - 1]
  var lo = 0u;
  var hi = n_segs - 1u;
  for (var it = 0u; it < 12u; it++) {
    if (lo >= hi) {
      break;
    }
    let mid = (lo + hi + 1u) >> 1u;
    let seg_t0 = tutor_timeline[1u + mid * stride].x;
    if (t_query < seg_t0) {
      hi = mid - 1u;
    } else {
      lo = mid;
    }
  }

  let base = 1u + lo * stride;
  let h0 = tutor_timeline[base + 0u];
  let h1 = tutor_timeline[base + 1u];
  let h2 = tutor_timeline[base + 2u];
  let h3 = tutor_timeline[base + 3u];

  let seg_u = smootherstep01((t_query - h0.x) / max(h0.y - h0.x, 0.0001));
  let packed_meta = u32(round(h0.w));
  let n_pcs = min(packed_meta & 63u, 60u);
  let mv_axis = (packed_meta >> 6u) & 3u;
  let arc_mode = (packed_meta >> 8u) & 15u;

  let yaw = mix(h1.x, h1.y, seg_u);
  let pitch = mix(h1.z, h1.w, seg_u);
  let cur_ang = mix(h2.x, h2.y, seg_u);
  let cur_exp = mix(h3.x, h3.y, seg_u) + p_explode_boost() * 0.65;

  let q_global = normalize(quat_mul(
    quat_axis_angle(vec3f(1.0, 0.0, 0.0), pitch),
    quat_axis_angle(vec3f(0.0, 1.0, 0.0), yaw)
  ));

  if (idx == 0u) {
    let mir_w = clamp(h3.z * p_mirror_gain(), 0.0, 1.0);
    let prog = clamp(t_query / total_dur, 0.0, 1.0);
    particles_out[0] = Particle(
      vec4f(h0.z, f32(n_pcs), mir_w, f32(arc_mode)),
      vec4f(h2.z, h2.w, prog, seg_u)
    );
    return;
  }
  if (idx == 1u) {
    particles_out[1] = Particle(
      q_global,
      vec4f(f32(mv_axis), cur_ang, cur_exp, h3.w)
    );
    return;
  }

  if (idx >= 2u && idx < 62u) {
    let p_i = idx - 2u;
    let s0 = 2u + p_i * 2u;
    if (p_i >= n_pcs) {
      particles_out[s0] = Particle(vec4f(0.0), vec4f(0.0));
      particles_out[s0 + 1u] = Particle(vec4f(0.0, 0.0, 0.0, 1.0), vec4f(0.0));
      return;
    }

    let p_off = base + 4u + p_i * 4u;
    let p0 = tutor_timeline[p_off + 0u];
    let p1 = tutor_timeline[p_off + 1u];
    let p2 = tutor_timeline[p_off + 2u];
    let p3 = tutor_timeline[p_off + 3u];

    let flags_u = u32(round(p1.w));
    let in_slice = (flags_u & 8u) != 0u;

    var c_pos = p0.xyz;
    let rad_mag = p3.z;
    if (cur_exp > 0.001 && rad_mag > 0.1) {
      let r_boost = select(select(1.05, 1.32, rad_mag > 1.5), 1.56, rad_mag > 2.5);
      c_pos += p0.xyz * (cur_exp * r_boost * 0.56);
    }

    var q_piece = normalize(p2);
    if (in_slice && abs(cur_ang) > 0.0001) {
      let q_sl = quat_axis_angle(axis_unit_vec(mv_axis), cur_ang);
      c_pos = quat_rot(q_sl, c_pos);
      q_piece = quat_mul(q_sl, q_piece);
    }

    let c_world = quat_rot(q_global, c_pos);
    let q_world = normalize(quat_mul(q_global, q_piece));
    let q_inv = vec4f(-q_world.xyz, q_world.w);

    let raw_alpha = p0.w;
    var eff_alpha = raw_alpha;
    if (raw_alpha < 0.78) {
      let xr = clamp(p_xray(), 0.0, 1.8);
      eff_alpha = clamp(mix(0.92, raw_alpha, xr), 0.07, 0.95);
    }

    let bound_r = length(p1.xyz) * 1.08;
    particles_out[s0] = Particle(vec4f(c_world, bound_r), vec4f(p1.xyz, eff_alpha));
    particles_out[s0 + 1u] = Particle(q_inv, vec4f(p1.w, p3.x, p3.y, p3.w));
    return;
  }

  if (idx >= 192u && idx < 256u) {
    let fi = f32(idx - 192u);
    let a = fi * 0.618034 * TAU + t_query * 0.025;
    let r = 220.0 + 110.0 * hash11(fi * 1.73);
    let y = (hash11(fi * 2.93) - 0.35) * 220.0;
    particles_out[idx] = Particle(
      vec4f(cos(a) * r, y, -260.0 - abs(sin(a)) * 180.0, fi / 64.0),
      vec4f(0.0, 0.0, 0.0, 1.2 + 0.8 * hash11(fi * 4.1))
    );
  }
}

@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  eval_timeline_into_particles(gid.x);
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  eval_timeline_into_particles(gid.x);
}

// ============================================================================
// Stage 3: Subtle Ambient Dome Star Motes (Slots 192..255 Only)
// ============================================================================
struct ParticleVertOut {
  @builtin(position) position: vec4f,
  @location(0) local_uv: vec2f,
  @location(1) color: vec3f,
  @location(2) alpha: f32,
};

@vertex
fn particle_vert(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> ParticleVertOut {
  var out: ParticleVertOut;
  if (iid < 192u || iid >= arrayLength(&particles_in)) {
    out.position = vec4f(2.0, 2.0, 2.0, 1.0);
    out.alpha = 0.0;
    return out;
  }
  let c = quad_corner(vid);
  let pt = particles_in[iid];
  let rad = pt.vel.w;
  let world_p = pt.pos.xyz + frame.rightward * (c.x * rad) + frame.upward * (c.y * rad);
  let proj = project_point(world_p);
  if (!proj.visible) {
    out.position = vec4f(2.0, 2.0, 2.0, 1.0);
    out.alpha = 0.0;
    return out;
  }
  out.position = vec4f(proj.ndc, 1.0);
  out.local_uv = c;
  out.color = mix(vec3f(0.32, 0.52, 0.88), vec3f(0.88, 0.72, 0.42), pt.pos.w);
  out.alpha = 0.08;
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0 || in.alpha <= 0.001) {
    discard;
  }
  let w = exp(-d2 * 5.0) * in.alpha;
  return vec4f(in.color * w, w);
}

// ============================================================================
// Stage 4: Fullscreen Stereoscopic Multi-Layer X-Ray Puzzle + 3D Paper Sheet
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

// Low-glare museum WCA & polyhedral color palette (linear RGB, calibrated for crisp contrast)
fn sticker_palette(cid: u32) -> vec3f {
  switch (cid) {
    case 1u:  { return vec3f(0.95, 0.74, 0.05); } // U: Vivid Amber-Yellow
    case 2u:  { return vec3f(0.93, 0.95, 0.97); } // D: Crisp Matte White
    case 3u:  { return vec3f(0.05, 0.58, 0.22); } // F: Emerald Green
    case 4u:  { return vec3f(0.09, 0.31, 0.86); } // B: Royal Blue
    case 5u:  { return vec3f(0.84, 0.08, 0.20); } // R: Crimson Red
    case 6u:  { return vec3f(0.96, 0.36, 0.04); } // L: Tangelo Orange
    case 7u:  { return vec3f(0.68, 0.73, 0.80); } // Brushed Mirror Silver
    case 8u:  { return vec3f(0.76, 0.54, 0.16); } // Core Spider Brass
    case 9u:  { return vec3f(0.32, 0.38, 0.46); } // Core Shaft Steel
    case 10u: { return vec3f(0.48, 0.18, 0.78); } // Megaminx Purple
    case 11u: { return vec3f(0.06, 0.62, 0.56); } // Megaminx / Parity Teal
    case 12u: { return vec3f(0.88, 0.28, 0.58); } // Megaminx Rose
    case 13u: { return vec3f(0.42, 0.76, 0.10); } // Megaminx Lime
    case 14u: { return vec3f(0.28, 0.64, 0.92); } // Sky Blue
    case 15u: { return vec3f(0.91, 0.89, 0.83); } // 15-Puzzle Warm Ivory
    default:  { return vec3f(0.032, 0.038, 0.052); } // Satin ABS Charcoal Body
  }
}

fn sd_round_box2d(p: vec2f, b: vec2f, r: f32) -> f32 {
  let q = abs(p) - b + vec2f(r);
  return length(max(q, vec2f(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

fn sd_segment2d(p: vec2f, a: vec2f, b: vec2f) -> f32 {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
  return length(pa - ba * h);
}

// Crisp vector 7-segment digit SDF for 15-Puzzle tiles (d in 0..9)
fn sd_digit7(p_in: vec2f, digit: u32) -> f32 {
  // 7-bit mask: bit0=top, 1=top-right, 2=bot-right, 3=bot, 4=bot-left, 5=top-left, 6=mid
  let masks = array<u32, 10>(63u, 6u, 91u, 79u, 102u, 109u, 125u, 7u, 127u, 111u);
  let m = masks[min(digit, 9u)];
  let w = 0.18;
  let h = 0.30;
  var d = 1e5;
  if ((m & 1u) != 0u)  { d = min(d, sd_segment2d(p_in, vec2f(-w,  h), vec2f( w,  h))); }
  if ((m & 2u) != 0u)  { d = min(d, sd_segment2d(p_in, vec2f( w,  h), vec2f( w, 0.0))); }
  if ((m & 4u) != 0u)  { d = min(d, sd_segment2d(p_in, vec2f( w, 0.0), vec2f( w, -h))); }
  if ((m & 8u) != 0u)  { d = min(d, sd_segment2d(p_in, vec2f(-w, -h), vec2f( w, -h))); }
  if ((m & 16u) != 0u) { d = min(d, sd_segment2d(p_in, vec2f(-w, 0.0), vec2f(-w, -h))); }
  if ((m & 32u) != 0u) { d = min(d, sd_segment2d(p_in, vec2f(-w,  h), vec2f(-w, 0.0))); }
  if ((m & 64u) != 0u) { d = min(d, sd_segment2d(p_in, vec2f(-w, 0.0), vec2f( w, 0.0))); }
  return d;
}

fn sd_tile_number(uv: vec2f, num: u32) -> f32 {
  if (num == 0u) {
    return 1e5;
  }
  if (num < 10u) {
    if (num == 1u) {
      return sd_segment2d(uv, vec2f(0.0, 0.30), vec2f(0.0, -0.30)) - 0.056;
    }
    return sd_digit7(uv, num) - 0.055;
  }
  let tens = num / 10u;
  let ones = num % 10u;
  let uv_s = vec2f(uv.x * 1.24, uv.y * 1.04);
  var d1 = 1e5;
  if (tens == 1u) {
    // Centered vertical stem for leading '1' at x = -0.34 so it never touches ones digit at x = +0.16!
    d1 = sd_segment2d(uv_s, vec2f(-0.34, 0.30), vec2f(-0.34, -0.30));
  } else {
    d1 = sd_digit7(uv_s - vec2f(-0.32, 0.0), tens);
  }
  var d2 = 1e5;
  if (ones == 1u) {
    d2 = sd_segment2d(uv_s, vec2f(0.14, 0.30), vec2f(0.14, -0.30));
  } else {
    d2 = sd_digit7(uv_s - vec2f(0.17, 0.0), ones);
  }
  return (min(d1, d2) - 0.052) / 1.15;
}

struct ConvexHit {
  hit: bool,
  t_near: f32,
  t_far: f32,
  local_n: vec3f,
  face_id: u32,
};

fn intersect_local_box(ro: vec3f, rd: vec3f, hext: vec3f) -> ConvexHit {
  let inv_d = 1.0 / select(max(abs(rd), vec3f(1e-6)), -max(abs(rd), vec3f(1e-6)), rd < vec3f(0.0));
  let t0s = (-hext - ro) * inv_d;
  let t1s = ( hext - ro) * inv_d;
  let tmin_v = min(t0s, t1s);
  let tmax_v = max(t0s, t1s);
  let t_near = max(tmin_v.x, max(tmin_v.y, tmin_v.z));
  let t_far = min(tmax_v.x, min(tmax_v.y, tmax_v.z));
  if (t_far < max(t_near, 0.001)) {
    return ConvexHit(false, 0.0, 0.0, vec3f(0.0), 0u);
  }
  var n = vec3f(0.0);
  var fid = 0u;
  let use_near = t_near > 0.001;
  let hp = ro + rd * select(t_far, t_near, use_near);
  let rel = abs(hp) / max(hext, vec3f(1e-5));
  if (rel.x >= rel.y && rel.x >= rel.z) {
    let sx = select(-1.0, 1.0, hp.x >= 0.0);
    n = vec3f(sx, 0.0, 0.0);
    fid = select(1u, 0u, sx > 0.0);
  } else if (rel.y >= rel.z) {
    let sy = select(-1.0, 1.0, hp.y >= 0.0);
    n = vec3f(0.0, sy, 0.0);
    fid = select(3u, 2u, sy > 0.0);
  } else {
    let sz = select(-1.0, 1.0, hp.z >= 0.0);
    n = vec3f(0.0, 0.0, sz);
    fid = select(5u, 4u, sz > 0.0);
  }
  // Smooth rounded bevel normal near cubie edges for soft low-glare studio highlights
  let bev = min(hext.x, min(hext.y, hext.z)) * 0.14;
  let q = max(abs(hp) - (hext - vec3f(bev)), vec3f(0.0));
  if (dot(q, q) > 1e-8) {
    n = normalize(sign(hp) * q + n * (bev * 0.35));
  }
  return ConvexHit(true, max(t_near, 0.001), t_far, n, fid);
}

fn intersect_local_tri_prism(ro: vec3f, rd: vec3f, r_in: f32, hz: f32, inverted: bool) -> ConvexHit {
  let sgn = select(1.0, -1.0, inverted);
  let n0 = vec3f(0.0, -1.0 * sgn, 0.0);
  let n1 = vec3f( 0.8660254 * sgn, 0.5 * sgn, 0.0);
  let n2 = vec3f(-0.8660254 * sgn, 0.5 * sgn, 0.0);
  let planes_n = array<vec3f, 5>(vec3f(0.0, 0.0, 1.0), vec3f(0.0, 0.0, -1.0), n0, n1, n2);
  let planes_d = array<f32, 5>(hz, hz, r_in, r_in, r_in);

  var t_enter = 0.001;
  var t_exit = 1e6;
  var best_n = vec3f(0.0, 0.0, 1.0);
  var best_f = 4u;

  for (var k = 0u; k < 5u; k++) {
    let pn = planes_n[k];
    let pd = planes_d[k];
    let denom = dot(rd, pn);
    let dist = pd - dot(ro, pn);
    if (abs(denom) < 1e-6) {
      if (dist < 0.0) {
        return ConvexHit(false, 0.0, 0.0, vec3f(0.0), 0u);
      }
    } else {
      let t = dist / denom;
      if (denom < 0.0) {
        if (t > t_enter) {
          t_enter = t;
          best_n = pn;
          best_f = select(0u, 4u, k == 0u);
        }
      } else {
        t_exit = min(t_exit, t);
      }
    }
  }
  if (t_exit < t_enter) {
    return ConvexHit(false, 0.0, 0.0, vec3f(0.0), 0u);
  }
  return ConvexHit(true, t_enter, t_exit, best_n, best_f);
}

fn intersect_local_pent_prism(ro: vec3f, rd: vec3f, r_circ: f32, hz: f32) -> ConvexHit {
  let r_ap = r_circ * 0.809017; // cos(36 deg)
  var t_enter = 0.001;
  var t_exit = 1e6;
  var best_n = vec3f(0.0, 0.0, 1.0);
  var best_f = 4u;

  // Front/Back Z planes
  for (var kz = 0u; kz < 2u; kz++) {
    let pn = vec3f(0.0, 0.0, select(-1.0, 1.0, kz == 0u));
    let denom = dot(rd, pn);
    let dist = hz - dot(ro, pn);
    if (abs(denom) < 1e-6) {
      if (dist < 0.0) { return ConvexHit(false, 0.0, 0.0, vec3f(0.0), 0u); }
    } else {
      let t = dist / denom;
      if (denom < 0.0) {
        if (t > t_enter) { t_enter = t; best_n = pn; best_f = select(5u, 4u, kz == 0u); }
      } else {
        t_exit = min(t_exit, t);
      }
    }
  }
  // 5 Pentagon side planes
  for (var kp = 0u; kp < 5u; kp++) {
    let ang = f32(kp) * 1.25663706; // 72 deg
    let pn = vec3f(sin(ang), cos(ang), 0.0);
    let denom = dot(rd, pn);
    let dist = r_ap - dot(ro, pn);
    if (abs(denom) < 1e-6) {
      if (dist < 0.0) { return ConvexHit(false, 0.0, 0.0, vec3f(0.0), 0u); }
    } else {
      let t = dist / denom;
      if (denom < 0.0) {
        if (t > t_enter) { t_enter = t; best_n = pn; best_f = 0u; }
      } else {
        t_exit = min(t_exit, t);
      }
    }
  }
  if (t_exit < t_enter) {
    return ConvexHit(false, 0.0, 0.0, vec3f(0.0), 0u);
  }
  return ConvexHit(true, t_enter, t_exit, best_n, best_f);
}

fn unpack_face_color(face_id: u32, c012: u32, c345: u32) -> u32 {
  if (face_id == 0u) { return c012 & 31u; }
  if (face_id == 1u) { return (c012 >> 5u) & 31u; }
  if (face_id == 2u) { return (c012 >> 10u) & 31u; }
  if (face_id == 3u) { return c345 & 31u; }
  if (face_id == 4u) { return (c345 >> 5u) & 31u; }
  return (c345 >> 10u) & 31u;
}

fn face_uv_2d(face_id: u32, hp: vec3f, hext: vec3f) -> vec2f {
  if (face_id == 0u) { return vec2f(-hp.z / max(hext.z, 1e-4), hp.y / max(hext.y, 1e-4)); }
  if (face_id == 1u) { return vec2f( hp.z / max(hext.z, 1e-4), hp.y / max(hext.y, 1e-4)); }
  if (face_id == 2u) { return vec2f( hp.x / max(hext.x, 1e-4), -hp.z / max(hext.z, 1e-4)); }
  if (face_id == 3u) { return vec2f( hp.x / max(hext.x, 1e-4),  hp.z / max(hext.z, 1e-4)); }
  if (face_id == 4u) { return vec2f( hp.x / max(hext.x, 1e-4),  hp.y / max(hext.y, 1e-4)); }
  return vec2f(-hp.x / max(hext.x, 1e-4), hp.y / max(hext.y, 1e-4));
}

// Low-glare museum studio PBR shading (`metallic <= 0.28, roughness >= 0.44`)
fn shade_studio_pbr(albedo: vec3f, n: vec3f, v: vec3f, metallic_in: f32, roughness_in: f32) -> vec3f {
  let metallic = clamp(metallic_in, 0.0, 0.28);
  let rough = clamp(roughness_in, 0.44, 0.96);

  let l_key = normalize(vec3f(0.42, 0.72, 0.55));
  let l_fill = normalize(vec3f(-0.62, 0.25, 0.74));
  let l_rim = normalize(vec3f(0.0, 0.58, -0.81));

  let ndl1 = max(dot(n, l_key), 0.0);
  let ndl2 = max(dot(n, l_fill), 0.0);
  let ndl3 = max(dot(n, l_rim), 0.0);

  let h1 = normalize(l_key + v);
  let spec_exp = mix(28.0, 7.0, rough);
  let spec1 = pow(max(dot(n, h1), 0.0), spec_exp) * mix(0.14, 0.32, metallic);

  let hemi = mix(vec3f(0.14, 0.16, 0.22), vec3f(0.32, 0.34, 0.38), n.y * 0.5 + 0.5);
  let diff = albedo * (hemi + 0.74 * ndl1 + 0.30 * ndl2 + 0.18 * ndl3);
  let f0 = mix(vec3f(0.04), albedo, metallic);
  return diff + f0 * spec1;
}

fn shade_piece_hit(
  shape_kind: u32,
  glow_lvl: u32,
  badge: u32,
  c012: u32,
  c345: u32,
  mirror_morph: f32,
  alpha: f32,
  face_id: u32,
  local_hp: vec3f,
  hext: vec3f,
  world_n: vec3f,
  rd: vec3f
) -> vec4f {
  let v = -rd;
  let is_ghost = alpha < 0.65;
  var base_col = vec3f(0.032, 0.038, 0.052);
  var metallic = 0.08;
  var rough = 0.52;

  if (shape_kind == 2u) {
    // 6-axis spider core brass/steel or 15-puzzle frame
    let cid = c012 & 31u;
    base_col = sticker_palette(cid);
    metallic = 0.28;
    rough = 0.44;
  } else if (shape_kind == 1u) {
    let cid = unpack_face_color(face_id, c012, c345);
    let fuv = face_uv_2d(face_id, local_hp, hext);
    let d_st = sd_round_box2d(fuv, vec2f(0.81, 0.81), 0.14);
    if (mirror_morph > 0.5) {
      base_col = vec3f(0.12, 0.14, 0.18);
      metallic = 0.28;
      rough = 0.44;
    }
    if (cid > 0u && d_st < 0.0) {
      var st_col = sticker_palette(cid);
      if (mirror_morph > 0.5) {
        let groove = 0.94 + 0.06 * sin(fuv.x * 95.0 + fuv.y * 18.0);
        st_col *= groove;
      }
      // Supercube center orientation arrow (badge == 1)
      if (badge == 1u) {
        let d_shaft = sd_segment2d(fuv, vec2f(0.0, -0.45), vec2f(0.0, 0.36)) - 0.075;
        let d_l = sd_segment2d(fuv, vec2f(0.0, 0.44), vec2f(-0.28, 0.12)) - 0.075;
        let d_r = sd_segment2d(fuv, vec2f(0.0, 0.44), vec2f( 0.28, 0.12)) - 0.075;
        let d_arr = min(d_shaft, min(d_l, d_r));
        let ink_w = 1.0 - smoothstep(-0.02, 0.02, d_arr);
        st_col = mix(st_col, vec3f(0.04, 0.06, 0.12), ink_w * 0.92);
      } else if ((badge == 2u && face_id == 2u) || (badge == 3u && (face_id == 2u || face_id == 3u))) {
        // Orientation reference tick dot on U/D reference face
        let d_dot = length(fuv) - 0.20;
        let dot_w = 1.0 - smoothstep(-0.02, 0.02, d_dot);
        st_col = mix(st_col, vec3f(0.05, 0.08, 0.15), dot_w * 0.85);
      }
      // Crisp dark sticker border transition
      let edge_aa = smoothstep(-0.035, 0.0, d_st);
      base_col = mix(st_col, base_col, edge_aa);
      rough = select(0.46, 0.44, mirror_morph > 0.5);
    }
  } else if (shape_kind == 3u) {
    // Pyraminx 3D triangular prism
    let cid = c012 & 31u;
    if (face_id == 4u) {
      let sgn = select(1.0, -1.0, badge == 1u);
      let d0 = dot(local_hp.xy, vec2f(0.0, -1.0 * sgn)) - hext.x * 0.76;
      let d1 = dot(local_hp.xy, vec2f( 0.8660254 * sgn, 0.5 * sgn)) - hext.x * 0.76;
      let d2 = dot(local_hp.xy, vec2f(-0.8660254 * sgn, 0.5 * sgn)) - hext.x * 0.76;
      let d_tri = max(d0, max(d1, d2));
      let st_w = 1.0 - smoothstep(-0.015 * hext.x, 0.015 * hext.x, d_tri);
      base_col = mix(base_col, sticker_palette(cid), st_w);
    }
  } else if (shape_kind == 4u) {
    // Megaminx 11-sticker star-pentagon face module!
    let cid = c012 & 31u;
    if (face_id == 4u) {
      let p2 = local_hp.xy / max(hext.x, 1e-4);
      var max_ap = -1e5;
      var min_spoke = 1e5;
      var best_sector = 0u;
      var best_dot = -1e5;
      for (var k = 0u; k < 5u; k++) {
        let ang = f32(k) * 1.25663706;
        let dir = vec2f(sin(ang), cos(ang));
        let pr = dot(p2, dir);
        max_ap = max(max_ap, pr);
        if (pr > best_dot) {
          best_dot = pr;
          best_sector = k;
        }
        // Star-pentagon subdivision seams separating center pentagon, 5 edges, and 5 corners!
        min_spoke = min(min_spoke, abs(pr - 0.34));
      }
      if (max_ap < 0.74) {
        var st_col = sticker_palette(cid);
        // Subtle sector marker on outer ring so 72-deg 5-cycle rotation is visually unmistakable!
        if (max_ap > 0.37 && best_sector == 0u && glow_lvl >= 2u) {
          st_col = mix(st_col, vec3f(0.98, 0.92, 0.55), 0.38);
        }
        let seam = 1.0 - smoothstep(0.014, 0.030, min_spoke);
        st_col = mix(st_col, vec3f(0.03, 0.035, 0.05), seam);
        base_col = st_col;
      }
    }
  } else if (shape_kind == 5u) {
    // 15-Puzzle beveled numbered tile
    let cid = c012 & 31u;
    let fuv = local_hp.xy / max(hext.xy, vec2f(1e-4));
    let d_tile = sd_round_box2d(fuv, vec2f(0.88, 0.88), 0.14);
    if (face_id == 4u && d_tile < 0.0) {
      var st_col = sticker_palette(cid);
      if (badge > 0u) {
        let d_num = sd_tile_number(fuv, badge);
        let num_w = 1.0 - smoothstep(-0.02, 0.02, d_num);
        let num_ink = select(vec3f(0.06, 0.09, 0.16), vec3f(0.98, 0.97, 0.95), cid == 5u);
        st_col = mix(st_col, num_ink, num_w);
      }
      base_col = st_col;
    } else {
      base_col = sticker_palette(cid) * 0.55;
    }
  }

  var shaded = shade_studio_pbr(base_col, world_n, v, metallic, rough);
  let fres = pow(1.0 - clamp(abs(dot(world_n, v)), 0.0, 1.0), 2.8);

  // Active pedagogical spotlight & parity alarm rim (warm neutral grazing rim so WCA sticker hues stay 100% pure!)
  let t_pulse = max(0.0, frame.time + p_time_offset());
  if (glow_lvl >= 5u) {
    let pulse = 0.65 + 0.35 * sin(t_pulse * 5.0);
    shaded += vec3f(0.92, 0.16, 0.20) * (0.14 + 0.62 * fres) * pulse;
  } else if (glow_lvl >= 3u) {
    shaded += vec3f(0.96, 0.90, 0.72) * (0.03 + 0.42 * fres);
  } else if (glow_lvl >= 2u) {
    shaded += vec3f(0.94, 0.76, 0.28) * (0.02 + 0.26 * fres);
  }

  if (is_ghost) {
    // Frosted X-ray glass: preserve faint true sticker color while keeping interior & rear layers crystal-visible!
    let glass_tint = mix(vec3f(0.36, 0.46, 0.62), shaded, 0.56);
    let edge_alpha = clamp(alpha * 0.76 + fres * 0.27, 0.06, 0.52);
    return vec4f(glass_tint + vec3f(0.22, 0.32, 0.46) * fres, edge_alpha);
  }

  return vec4f(shaded, clamp(alpha, 0.0, 1.0));
}

struct PuzzleTraceResult {
  color: vec3f,
  opacity: f32,
  nearest_t: f32,
};

// Analytical 8-layer depth-sorted front-to-back X-ray ray tracer through all active puzzle pieces!
// 8 layers guarantees zero dropped back-layer spotlight cubies even through 4x4x4 Revenge + 6-axis core!
fn trace_puzzle_xray(
  ro: vec3f,
  rd: vec3f,
  puzzle_ctr: vec3f,
  unit_m: f32,
  n_pcs: u32,
  max_dist: f32
) -> PuzzleTraceResult {
  // Generous 7.8 * unit_m bounding sphere so full radial explosions (cur_exp up to 1.0+) never clip outer corners!
  let sph = intersect_sphere(ro, rd, puzzle_ctr, unit_m * 7.8);
  if (!sph.hit || sph.t_near > max_dist) {
    return PuzzleTraceResult(vec3f(0.0), 0.0, 1e6);
  }

  var hit_t = array<f32, 8>(1e6, 1e6, 1e6, 1e6, 1e6, 1e6, 1e6, 1e6);
  var hit_i = array<u32, 8>(999u, 999u, 999u, 999u, 999u, 999u, 999u, 999u);
  var hit_f = array<u32, 8>(0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u);
  var hit_n = array<vec3f, 8>(
    vec3f(0.0), vec3f(0.0), vec3f(0.0), vec3f(0.0),
    vec3f(0.0), vec3f(0.0), vec3f(0.0), vec3f(0.0)
  );
  var hit_p = array<vec3f, 8>(
    vec3f(0.0), vec3f(0.0), vec3f(0.0), vec3f(0.0),
    vec3f(0.0), vec3f(0.0), vec3f(0.0), vec3f(0.0)
  );

  let inv_u = 1.0 / unit_m;
  let ro_u = (ro - puzzle_ctr) * inv_u;

  for (var i = 0u; i < n_pcs; i++) {
    let s0 = 2u + i * 2u;
    let d0 = particles_in[s0];
    let hext = d0.vel.xyz;
    let alpha = d0.vel.w;
    if (alpha <= 0.01 || d0.pos.w <= 0.001) {
      continue;
    }

    let oc = ro_u - d0.pos.xyz;
    let b = dot(oc, rd);
    let r_b = d0.pos.w;
    let disc = b * b - dot(oc, oc) + r_b * r_b;
    if (disc < 0.0) {
      continue;
    }
    let t_est_m = (-b - sqrt(disc)) * unit_m;
    if (t_est_m > min(max_dist, hit_t[7])) {
      continue;
    }

    let d1 = particles_in[s0 + 1u];
    let q_inv = d1.pos;
    let flags_u = u32(round(d1.vel.x));
    let shape_k = flags_u & 7u;
    if (shape_k == 0u) {
      continue;
    }
    let badge = (flags_u >> 7u) & 31u;

    let ro_loc = quat_rot(q_inv, oc);
    let rd_loc = quat_rot(q_inv, rd);

    var ch: ConvexHit;
    if (shape_k == 3u) {
      ch = intersect_local_tri_prism(ro_loc, rd_loc, hext.x, hext.z, badge == 1u);
    } else if (shape_k == 4u) {
      ch = intersect_local_pent_prism(ro_loc, rd_loc, hext.x, hext.z);
    } else {
      ch = intersect_local_box(ro_loc, rd_loc, hext);
    }

    if (!ch.hit) {
      continue;
    }
    let t_m = ch.t_near * unit_m;
    if (t_m <= 0.001 || t_m >= min(max_dist, hit_t[7])) {
      continue;
    }

    let q_fwd = vec4f(-q_inv.xyz, q_inv.w);
    let wn = normalize(quat_rot(q_fwd, ch.local_n));
    let lhp = ro_loc + rd_loc * ch.t_near;

    var slot = 7u;
    for (var s_chk = 0u; s_chk < 7u; s_chk++) {
      if (t_m < hit_t[s_chk]) {
        slot = s_chk;
        break;
      }
    }

    for (var sh = 7u; sh > slot; sh--) {
      hit_t[sh] = hit_t[sh - 1u];
      hit_i[sh] = hit_i[sh - 1u];
      hit_f[sh] = hit_f[sh - 1u];
      hit_n[sh] = hit_n[sh - 1u];
      hit_p[sh] = hit_p[sh - 1u];
    }
    hit_t[slot] = t_m;
    hit_i[slot] = i;
    hit_f[slot] = ch.face_id;
    hit_n[slot] = wn;
    hit_p[slot] = lhp;
  }

  if (hit_i[0] >= 999u) {
    return PuzzleTraceResult(vec3f(0.0), 0.0, 1e6);
  }

  var accum_col = vec3f(0.0);
  var transmittance = 1.0;

  for (var k = 0u; k < 8u; k++) {
    let pi = hit_i[k];
    if (pi >= 999u || transmittance < 0.012) {
      break;
    }
    let s0 = 2u + pi * 2u;
    let d0 = particles_in[s0];
    let d1 = particles_in[s0 + 1u];
    let flags_u = u32(round(d1.vel.x));
    let shape_k = flags_u & 7u;
    let glow_lvl = (flags_u >> 4u) & 7u;
    let badge = (flags_u >> 7u) & 31u;
    let c012 = u32(round(d1.vel.y));
    let c345 = u32(round(d1.vel.z));
    let mmorph = d1.vel.w;

    let rgba = shade_piece_hit(
      shape_k, glow_lvl, badge, c012, c345, mmorph, d0.vel.w,
      hit_f[k], hit_p[k], d0.vel.xyz, hit_n[k], rd
    );
    accum_col += transmittance * rgba.rgb * rgba.a;
    transmittance *= (1.0 - rgba.a);
  }

  return PuzzleTraceResult(accum_col, 1.0 - transmittance, hit_t[0]);
}

// ============================================================================
// 3D Floating Lecture Paper Sheet & Studio Environment
// ============================================================================
struct SheetHit {
  hit: bool,
  t: f32,
  color: vec3f,
};

// Analytical ray-cone mipmap LOD selection across VR180 / Spatial / 2D viewports so downsampled
// lecture sheets sample the exact gamma-filtered mip level without thin-stroke shimmer!
fn compute_sheet_mip_lod(hit_t: f32, cos_incident: f32, sheet_size_world: vec2f, tex_dims: vec2f) -> f32 {
  let vp_wh = active_viewport_wh();
  let min_res = max(min(vp_wh.x, vp_wh.y), 512.0);
  let pixel_cone_world = (1.28 * max(hit_t, 0.05)) / min_res;
  let grazing = clamp(abs(cos_incident), 0.20, 1.0);
  let texels_per_world = max(
    tex_dims.x / max(sheet_size_world.x, 1e-3),
    tex_dims.y / max(sheet_size_world.y, 1e-3)
  );
  let footprint_texels = (pixel_cone_world / grazing) * texels_per_world;
  let max_mip = max(0.0, f32(textureNumLevels(sheet_atlas_tex)) - 1.0);
  return clamp(log2(max(footprint_texels, 1.0)) - 0.30, 0.0, max_mip);
}

fn trace_floating_paper_sheet(
  ro: vec3f,
  rd: vec3f,
  sheet_ctr: vec3f,
  sheet_half: vec2f,
  tilt_rad: f32,
  layer_idx: i32,
  v_top: f32,
  v_bot: f32,
  prog_01: f32
) -> SheetHit {
  let q_sheet = quat_axis_angle(vec3f(0.0, -1.0, 0.0), tilt_rad);
  let q_inv = vec4f(-q_sheet.xyz, q_sheet.w);
  let ro_l = quat_rot(q_inv, ro - sheet_ctr);
  let rd_l = quat_rot(q_inv, rd);

  let hz = 0.004;
  let hext = vec3f(sheet_half.x, sheet_half.y, hz);
  let bh = intersect_local_box(ro_l, rd_l, hext);
  if (!bh.hit) {
    return SheetHit(false, 1e6, vec3f(0.0));
  }

  let corner_r = min(sheet_half.x, sheet_half.y) * 0.075;
  var t_hit = bh.t_near;
  var hp = ro_l + rd_l * t_hit;
  var local_n = bh.local_n;
  var is_front = bh.face_id == 4u;

  // Rounded sheet corners: intersect the extruded 2D rounded bevel within [bh.t_near, bh.t_far] before rejecting!
  let d_corner0 = sd_round_box2d(hp.xy, sheet_half, corner_r);
  if (d_corner0 > 0.0) {
    let xy_speed = length(rd_l.xy);
    if (xy_speed < 1e-5) {
      return SheetHit(false, 1e6, vec3f(0.0));
    }
    var tm = bh.t_near + d_corner0 / xy_speed;
    var hit_side = false;
    for (var st = 0u; st < 10u; st++) {
      if (tm > bh.t_far) {
        break;
      }
      let p_cand = ro_l + rd_l * tm;
      let dr = sd_round_box2d(p_cand.xy, sheet_half, corner_r);
      if (dr <= 2e-4) {
        t_hit = tm;
        hp = p_cand;
        hit_side = true;
        break;
      }
      tm += max(dr / xy_speed, 2e-4);
    }
    if (!hit_side || abs(hp.z) > hz + 1e-3) {
      return SheetHit(false, 1e6, vec3f(0.0));
    }
    let eps = 1e-3;
    let gx = sd_round_box2d(hp.xy + vec2f(eps, 0.0), sheet_half, corner_r) -
             sd_round_box2d(hp.xy - vec2f(eps, 0.0), sheet_half, corner_r);
    let gy = sd_round_box2d(hp.xy + vec2f(0.0, eps), sheet_half, corner_r) -
             sd_round_box2d(hp.xy - vec2f(0.0, eps), sheet_half, corner_r);
    local_n = normalize(vec3f(gx, gy, 0.0));
    is_front = false;
  }

  let wn = normalize(quat_rot(q_sheet, local_n));
  if (!is_front) {
    // Warm walnut/slate backing board bevel
    let rim_c = shade_studio_pbr(vec3f(0.16, 0.19, 0.26), wn, -rd, 0.12, 0.55);
    return SheetHit(true, t_hit, rim_c);
  }

  // Front lecture paper surface: map local XY -> UV [0..1] (u left->right, v top->bottom)
  let u = clamp(hp.x / (sheet_half.x * 2.0) + 0.5, 0.001, 0.999);
  let v = clamp(0.5 - hp.y / (sheet_half.y * 2.0), 0.001, 0.999);
  let uv = vec2f(u, v);

  // 4-tap rotated-grid supersampled fetch with analytical ray-cone mipmap LOD + 8x anisotropic filtering!
  let tex_dims = vec2f(textureDimensions(sheet_atlas_tex, 0));
  let mip_lod = compute_sheet_mip_lod(t_hit, dot(-rd, wn), sheet_half * 2.0, tex_dims);
  let lod_scale = exp2(floor(mip_lod));
  let du = (0.34 * lod_scale) / max(tex_dims.x, 1.0);
  let dv = (0.34 * lod_scale) / max(tex_dims.y, 1.0);
  let max_layer = max(i32(textureNumLayers(sheet_atlas_tex)) - 1, 0);
  let safe_layer = clamp(layer_idx, 0, max_layer);

  let s0 = textureSampleLevel(sheet_atlas_tex, scene_sampler, clamp(uv + vec2f(-du, -dv * 0.5), vec2f(0.001), vec2f(0.999)), safe_layer, mip_lod).rgb;
  let s1 = textureSampleLevel(sheet_atlas_tex, scene_sampler, clamp(uv + vec2f( du * 0.5, -dv), vec2f(0.001), vec2f(0.999)), safe_layer, mip_lod).rgb;
  let s2 = textureSampleLevel(sheet_atlas_tex, scene_sampler, clamp(uv + vec2f(-du * 0.5,  dv), vec2f(0.001), vec2f(0.999)), safe_layer, mip_lod).rgb;
  let s3 = textureSampleLevel(sheet_atlas_tex, scene_sampler, clamp(uv + vec2f( du,  dv * 0.5), vec2f(0.001), vec2f(0.999)), safe_layer, mip_lod).rgb;
  // Muted dark-slate auxiliary reference card: understated luminance (~0.72 gain) so visual focus
  // stays locked on the centered 3D Rubik's Cube while concise large headings remain crisp on glance!
  let srgb = (s0 + s1 + s2 + s3) * 0.25;
  var paper_lin = pow(clamp(srgb, vec3f(0.0), vec3f(1.0)), vec3f(1.85)) * 0.80;

  // Voice-synchronized active row highlighter bar!
  if (v >= 0.40 && v <= 0.962 && v_bot > v_top) {
    let in_active_y = smoothstep(v_top - 0.008, v_top + 0.004, v) * (1.0 - smoothstep(v_bot - 0.004, v_bot + 0.008, v));
    let in_active_x = smoothstep(0.022, 0.028, u) * (1.0 - smoothstep(0.972, 0.978, u));
    let hi_mask = in_active_y * in_active_x;
    // Gently dim inactive rows while softly illuminating the active spoken row
    paper_lin = paper_lin * mix(0.76, 1.16, hi_mask) + vec3f(0.018, 0.032, 0.058) * hi_mask;
    // Glowing left reading indicator bar on active row
    let left_bar = in_active_y * smoothstep(0.021, 0.025, u) * (1.0 - smoothstep(0.032, 0.036, u));
    paper_lin = mix(paper_lin, vec3f(0.96, 0.62, 0.08), left_bar * 0.90);
  }

  // Subtle bottom lecture progress hairline
  if (v >= 0.976 && v <= 0.986 && u >= 0.03 && u <= 0.97) {
    let u_bar = (u - 0.03) / 0.94;
    let bar_col = select(vec3f(0.10, 0.14, 0.22), vec3f(0.16, 0.50, 0.92), u_bar <= prog_01);
    paper_lin = mix(paper_lin, bar_col, 0.88);
  }

  // Subtle directional diffuse paper shading (zero harsh specular glare!)
  let l_dir = normalize(vec3f(0.28, 0.62, 0.73));
  let lambert = 0.88 + 0.18 * max(dot(wn, l_dir), 0.0);
  return SheetHit(true, t_hit, paper_lin * lambert);
}

// 3D Holographic Cycle Trajectory Ring Glow around the Puzzle
fn eval_cycle_arc_glow(
  ro: vec3f,
  rd: vec3f,
  puzzle_ctr: vec3f,
  q_global: vec4f,
  unit_m: f32,
  arc_mode: u32,
  max_t: f32
) -> vec3f {
  if (arc_mode == 0u) {
    return vec3f(0.0);
  }
  let q_inv = vec4f(-q_global.xyz, q_global.w);
  let ro_l = quat_rot(q_inv, ro - puzzle_ctr) / unit_m;
  let rd_l = quat_rot(q_inv, rd);

  var glow = vec3f(0.0);
  let pulse_ang = max(0.0, frame.time + p_time_offset()) * 2.6;

  // Plane intersection helper in puzzle local coordinates
  // arc_mode: 1=R/U generator rings, 2=top-right 3-cycle surgical triangle/circle,
  //           3=conjugate setup-and-return arc, 4=equatorial conservation halo,
  //           5=4x4 inner-slice `r` (x=+0.5) ring, 6=Megaminx front (+Z) 5-cycle star ring
  var p_n = vec3f(0.0, 1.0, 0.0);
  var p_off = 1.05;
  var ring_r = 1.38;
  var col = vec3f(0.18, 0.72, 0.98);

  if (arc_mode == 1u) {
    p_n = vec3f(1.0, 0.0, 0.0);
    p_off = 1.02;
    ring_r = 1.62;
    col = vec3f(0.16, 0.82, 0.76);
  } else if (arc_mode == 2u) {
    p_n = normalize(vec3f(0.45, 0.82, 0.35));
    p_off = 1.25;
    ring_r = 1.18;
    col = vec3f(0.98, 0.72, 0.16);
  } else if (arc_mode == 3u) {
    p_n = vec3f(0.0, 0.0, 1.0);
    p_off = 1.08;
    ring_r = 1.64;
    col = vec3f(0.62, 0.36, 0.98);
  } else if (arc_mode == 4u) {
    p_n = vec3f(0.0, 1.0, 0.0);
    p_off = 0.0;
    ring_r = 2.08;
    col = vec3f(0.96, 0.28, 0.38);
  } else if (arc_mode == 5u) {
    p_n = vec3f(1.0, 0.0, 0.0);
    p_off = 0.38; // 4x4 inner right slice `r`!
    ring_r = 1.82;
    col = vec3f(0.98, 0.26, 0.42);
  } else if (arc_mode == 6u) {
    p_n = vec3f(0.0, 0.0, 1.0);
    p_off = 1.34; // Megaminx front pentagon!
    ring_r = 1.15;
    col = vec3f(0.98, 0.74, 0.18);
  }

  let denom = dot(rd_l, p_n);
  if (abs(denom) > 1e-4) {
    let t_u = (p_off - dot(ro_l, p_n)) / denom;
    let t_m = t_u * unit_m;
    if (t_m > 0.05 && t_m < max_t) {
      let hp = ro_l + rd_l * t_u - p_n * p_off;
      let r = length(hp);
      let dr = abs(r - ring_r);
      if (dr < 0.16) {
        let u_ax = normalize(select(cross(p_n, vec3f(0.0, 1.0, 0.0)), cross(p_n, vec3f(1.0, 0.0, 0.0)), abs(p_n.y) > 0.9));
        let v_ax = cross(p_n, u_ax);
        let ang = atan2(dot(hp, v_ax), dot(hp, u_ax));
        let n_lobes = select(select(3.0, 4.0, arc_mode == 1u || arc_mode == 5u), 5.0, arc_mode == 6u);
        let wave = 0.55 + 0.45 * cos(ang * n_lobes - pulse_ang * 2.2);
        let band = exp(-(dr * dr) / 0.0018);
        glow += col * band * wave * 0.68;
      }
    }
  }
  return glow;
}

// Serene Low-Glare 180-deg Hemispherical Architectural Math Studio Dome & Workbench Table
fn eval_studio_background(
  ro: vec3f,
  rd: vec3f,
  puzzle_ctr: vec3f,
  sheet_ctr: vec3f,
  is_vr180: bool
) -> vec4f {
  // Returns (rgb, hit_t)
  var bg = mix(vec3f(0.022, 0.030, 0.048), vec3f(0.048, 0.068, 0.105), clamp(rd.y * 0.65 + 0.35, 0.0, 1.0));

  // Subtle planetarium geodesic latitude/longitude ribs at dome radius 9.2m
  let dome_hit = intersect_sphere(ro, rd, vec3f(0.0, 0.0, -0.8), 9.2);
  if (dome_hit.hit && dome_hit.t_far > 0.5) {
    let dp = normalize(ro + rd * dome_hit.t_far - vec3f(0.0, 0.0, -0.8));
    let lon = atan2(dp.x, -dp.z);
    let lat = asin(clamp(dp.y, -1.0, 1.0));
    let g_lon = exp(-pow(abs(fract(lon / 0.261799 + 0.5) - 0.5) * 95.0, 2.0));
    let g_lat = exp(-pow(abs(fract(lat / 0.261799 + 0.5) - 0.5) * 95.0, 2.0));
    let grid = max(g_lon, g_lat) * smoothstep(-0.15, 0.35, dp.y);
    bg += vec3f(0.035, 0.065, 0.115) * grid * 0.45;
  }

  // Curved matte slate-walnut workbench table adapted to ~1.0m intimate centered tabletop scale
  let table_y = select(-0.33, -0.35, is_vr180);
  let stage_z = puzzle_ctr.z + 0.04;
  let desk_half = select(vec2f(1.12, 0.62), vec2f(1.38, 0.76), is_vr180);
  let grid_freq = 6.5;
  let ao_falloff = 13.5;

  if (rd.y < -0.001) {
    let t_tb = (table_y - ro.y) / rd.y;
    if (t_tb > 0.1 && t_tb < 8.6) {
      let tp = ro + rd * t_tb;
      let d_desk = sd_round_box2d(tp.xz - vec2f(0.0, stage_z), desk_half, 0.34);
      if (d_desk < 0.0) {
        let rim = smoothstep(-0.05, -0.006, d_desk);
        let grid_x = exp(-pow(abs(fract(tp.x * grid_freq + 0.5) - 0.5) * 48.0, 2.0));
        let grid_z = exp(-pow(abs(fract(tp.z * grid_freq + 0.5) - 0.5) * 48.0, 2.0));
        var desk_col = vec3f(0.055, 0.066, 0.090) + vec3f(0.020, 0.032, 0.052) * max(grid_x, grid_z) * 0.45;
        desk_col = mix(desk_col, vec3f(0.16, 0.24, 0.38), rim * 0.65);

        // Soft contact ambient occlusion shadows under the 3D puzzle and floating 3D paper sheet
        let d_puz = length(tp.xz - puzzle_ctr.xz);
        let d_sht = length((tp.xz - sheet_ctr.xz) * vec2f(0.75, 1.8));
        let ao = (1.0 - 0.55 * exp(-d_puz * d_puz * ao_falloff)) * (1.0 - 0.48 * exp(-d_sht * d_sht * (ao_falloff * 0.85)));
        return vec4f(desk_col * ao, t_tb);
      }
    }
  }

  return vec4f(bg, 1e5);
}

@fragment
fn optics_frag(in: FullscreenOut) -> @location(0) vec4f {
  let ray = compute_camera_ray(in.ndc);

  // Convert Lagopus world ray into human-scale right-handed stereo meters (IPD = 0.063m)!
  let eye_center = frame.camera_position - frame.cone_back_scale * frame.look_distance * frame.forward;
  let abs_vr = abs(frame.vr180_mode);
  let ipd_units = select(18.0, max(frame.vr180_ipd, 1.0), abs_vr > 0.5);
  let m_per_unit = 0.063 / ipd_units;

  let ro_rel = ray.origin - eye_center;
  let ro = vec3f(
    dot(ro_rel, frame.rightward),
    dot(ro_rel, frame.upward),
    -dot(ro_rel, frame.forward)
  ) * m_per_unit;
  let rd_raw = normalize(vec3f(
    dot(ray.dir, frame.rightward),
    dot(ray.dir, frame.upward),
    -dot(ray.dir, frame.forward)
  ));

  // In Apple Spatial Video (`abs_vr > 2.5`), converge left/right eye frustums off-axis at `z_window = 1.14m`
  // so the compact ~24cm Rubik's Cube sits comfortably ~1.08m in front of the viewer in the center of the frame!
  var rd = rd_raw;
  if (abs_vr > 2.5) {
    let z_window = 1.14;
    let t_window = z_window / max(-rd_raw.z, 0.15);
    let p_window = rd_raw * t_window;
    rd = normalize(p_window - ro);
  }

  // Centered, intimate ~1.0m tabletop Rubik's Cube staging + understated peripheral right-side reference card:
  //   - VR180 (180x180 hemisphere): Cube dead-center at z = -1.00m (~25.8cm scale), small card far right (x = +0.58m)
  //   - Spatial Video & 2D (58.1 deg 16:9): Cube centered at z = -1.08m (~24.0cm scale), compact card on right margin
  let is_vr180 = abs_vr > 0.5 && abs_vr < 1.5;
  let puzzle_ctr = select(vec3f(-0.06,  0.01, -1.08), vec3f( 0.00,  0.00, -1.00), is_vr180);
  let unit_m     = select(0.066, 0.076, is_vr180);
  let mirror_ctr = select(vec3f(-0.37, -0.11, -1.24), vec3f(-0.40, -0.12, -1.16), is_vr180);
  let mirror_rad = select(0.092, 0.105, is_vr180);
  let sheet_ctr  = select(vec3f( 0.42,  0.01, -1.15), vec3f( 0.68,  0.00, -1.08), is_vr180);
  let sheet_half = select(vec2f(0.172, 0.110), vec2f(0.270, 0.172), is_vr180);
  let sheet_tilt = select(0.260, 0.480, is_vr180) * p_sheet_tilt();

  // Read precomputed per-frame state from `particles_in[0..1]`
  let meta0 = particles_in[0];
  let meta1 = particles_in[1];
  let sheet_layer = i32(round(meta0.pos.x));
  let n_pcs = min(u32(round(meta0.pos.y)), 60u);
  let mirror_w = meta0.pos.z;
  let arc_mode = u32(round(meta0.pos.w));
  let v_top = meta0.vel.x;
  let v_bot = meta0.vel.y;
  let prog_01 = meta0.vel.z;
  let q_global = meta1.pos;

  // 1. Studio dome & workbench floor
  let bg_res = eval_studio_background(ro, rd, puzzle_ctr, sheet_ctr, is_vr180);
  var solid_col = bg_res.rgb;
  var solid_t = bg_res.w;

  // Subtle Stage-3 star motes behind everything
  let star_motes = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;
  if (solid_t > 100.0) {
    solid_col += star_motes * 0.45;
  }

  // 2. 3D Floating Lecture Paper Sheet (right side of workbench)
  let sh_hit = trace_floating_paper_sheet(
    ro, rd, sheet_ctr, sheet_half, sheet_tilt, sheet_layer, v_top, v_bot, prog_01
  );
  if (sh_hit.hit && sh_hit.t < solid_t) {
    solid_col = sh_hit.color;
    solid_t = sh_hit.t;
  }

  // 3. 3D Floating Rear-Inspection Mirror Disc (shows hidden Back / Bottom / Left stickers live!)
  if (mirror_w > 0.03) {
    let n_mir_center = normalize(normalize(-mirror_ctr) + normalize(puzzle_ctr - mirror_ctr));
    let denom_m = dot(rd, n_mir_center);
    if (denom_m < -1e-4) {
      let t_mir = dot(mirror_ctr - ro, n_mir_center) / denom_m;
      if (t_mir > 0.1 && t_mir < solid_t) {
        let mp = ro + rd * t_mir;
        let rel_m = mp - mirror_ctr;
        let r_m = length(rel_m);
        if (r_m <= mirror_rad * 1.07) {
          if (r_m > mirror_rad) {
            // Brushed titanium/brass circular bezel frame
            let bezel = shade_studio_pbr(vec3f(0.42, 0.48, 0.58), n_mir_center, -rd, 0.26, 0.45);
            solid_col = mix(solid_col, bezel, mirror_w);
            solid_t = t_mir;
          } else {
            // Slight concave magnification so the reflected rear cube fills the mirror disc crisply
            let tang = rel_m - n_mir_center * dot(rel_m, n_mir_center);
            let n_curved = normalize(n_mir_center - tang * 0.36);
            let rd_refl = reflect(rd, n_curved);
            var mir_img = vec3f(0.032, 0.044, 0.068);
            let puz_refl = trace_puzzle_xray(mp + n_curved * 0.004, rd_refl, puzzle_ctr, unit_m, n_pcs, 4.0);
            mir_img = mix(mir_img, puz_refl.color, puz_refl.opacity);
            // Anti-glare mirror glass sheen
            let rim_f = smoothstep(mirror_rad * 0.85, mirror_rad, r_m);
            mir_img += vec3f(0.08, 0.13, 0.22) * rim_f;
            solid_col = mix(solid_col, mir_img, mirror_w);
            solid_t = t_mir;
          }
        }
      }
    }
  }

  // 4. Primary 4-Layer Depth-Sorted Semi-Transparent / X-Ray 3D Puzzle!
  let puz = trace_puzzle_xray(ro, rd, puzzle_ctr, unit_m, n_pcs, solid_t);
  var final_hdr = puz.color + solid_col * (1.0 - puz.opacity);
  let nearest_opaque_t = select(solid_t, min(solid_t, puz.nearest_t), puz.opacity > 0.72);

  // 5. 3D Holographic Cycle Trajectory Ring Glow
  final_hdr += eval_cycle_arc_glow(ro, rd, puzzle_ctr, q_global, unit_m, arc_mode, nearest_opaque_t);

  return vec4f(aces_tonemap(max(final_hdr, vec3f(0.0)) * 1.08), 1.0);
}
