// Lagopus Stereo 3D / VR180 / Spatial Video Physical Object & Declarative Card Showcase
// Demo: `:spatial-cards-showcase-vr` ("空间魔方与多态公式卡片工坊 VR")
// Demonstrates the `optics-cards` 3D card library (`assets/cards/spatial-cards-showcase-vr.cards.json`)
// working identically across Browser WebGPU (`<canvas>` 2D) and Native Rust (`ab_glyph` vector rasterizer).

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

#import optics::cards

fn smootherstep01(x: f32) -> f32 {
  let t = clamp(x, 0.0, 1.0);
  return t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
}

fn quat_from_axis_angle(axis: vec3f, angle: f32) -> vec4f {
  let ha = angle * 0.5;
  return vec4f(axis * sin(ha), cos(ha));
}

fn quat_compose(a: vec4f, b: vec4f) -> vec4f {
  return normalize(vec4f(
    a.w * b.xyz + b.w * a.xyz + cross(a.xyz, b.xyz),
    a.w * b.w - dot(a.xyz, b.xyz)
  ));
}

// Maps move slot inside active algorithm:
// - Commutator `[R, U] = R U R' U'` (4 moves x 6 = 24 moves = Identity)
// - Sune `R U R' U R U2 R'` (`mode_sel == 1u`, 7 moves x 6 = 42 moves = Identity)
// Encodes move op: 0 = R, 1 = U, 2 = R', 3 = U', 4 = U2
fn algorithm_move_op(is_sune: bool, step_idx: u32) -> u32 {
  if (is_sune) {
    let m = step_idx % 7u;
    if (m == 0u || m == 4u) { return 0u; } // R
    if (m == 1u || m == 3u) { return 1u; } // U
    if (m == 5u) { return 4u; }            // U2
    return 2u;                             // R' (m == 2 or m == 6)
  }
  return step_idx % 4u;
}

// Evaluates exact 3x3x3 Rubik's Cube commutator `[R, U]` or 7-move Sune `R U R' U R U2 R'`
fn write_cubie_state(idx: u32, t_raw: f32) {
  let mode_sel = u32(clamp(round(p_card_mode()), 0.0, 3.0));
  let is_sune = mode_sel == 1u;
  let algo_len = select(4u, 7u, is_sune);
  let cycle_steps = algo_len * 6u; // 24 for [R, U], 42 for Sune — both exact group order 6!
  let cycle_steps_f = f32(cycle_steps);

  let speed = max(0.0, p_speed());
  let move_rate = 1.25 * speed; // moves per second
  let total_pos = t_raw * move_rate;
  let cycle_pos = total_pos - floor(total_pos / cycle_steps_f) * cycle_steps_f;
  let cur_step = u32(floor(cycle_pos)) % cycle_steps;
  let raw_sub = fract(cycle_pos);
  // Crisp turn window (0.08..0.86) with brief tactile pause between moves so active pill reading is effortless
  let turn_frac = smootherstep01((raw_sub - 0.08) / 0.78);
  let cur_tok_idx = cur_step % algo_len;
  let cur_op = algorithm_move_op(is_sune, cur_step);

  // Global ergonomic display pose: shows Top (+Y), Front (+Z), and Right (+X) faces clearly
  let q_tilt_x = quat_from_axis_angle(vec3f(1.0, 0.0, 0.0), 0.38 + 0.05 * sin(t_raw * 0.35));
  let q_tilt_y = quat_from_axis_angle(vec3f(0.0, 1.0, 0.0), -0.56 + 0.14 * sin(t_raw * 0.24));
  let q_global = quat_compose(q_tilt_x, q_tilt_y);

  let cube_center = vec3f(-3.0, 2.0, -148.0);
  let pitch_unit = 17.0;

  if (idx < 27u) {
    let orig_ix = i32(idx % 3u) - 1;
    let orig_iy = i32((idx / 3u) % 3u) - 1;
    let orig_iz = i32(idx / 9u) - 1;

    var ix = orig_ix;
    var iy = orig_iy;
    var iz = orig_iz;
    var q_piece = vec4f(0.0, 0.0, 0.0, 1.0);

    // Apply completed discrete turns `0 .. cur_step`
    for (var s = 0u; s < 42u; s++) {
      if (s >= cur_step) {
        break;
      }
      let mv = algorithm_move_op(is_sune, s);
      if (mv == 0u && ix == 1) {
        // R: -90 deg around +X
        let ny = iz;
        let nz = -iy;
        iy = ny;
        iz = nz;
        q_piece = quat_compose(quat_from_axis_angle(vec3f(1.0, 0.0, 0.0), -1.5707963), q_piece);
      } else if (mv == 1u && iy == 1) {
        // U: -90 deg around +Y
        let nx = -iz;
        let nz = ix;
        ix = nx;
        iz = nz;
        q_piece = quat_compose(quat_from_axis_angle(vec3f(0.0, 1.0, 0.0), -1.5707963), q_piece);
      } else if (mv == 2u && ix == 1) {
        // R': +90 deg around +X
        let ny = -iz;
        let nz = iy;
        iy = ny;
        iz = nz;
        q_piece = quat_compose(quat_from_axis_angle(vec3f(1.0, 0.0, 0.0), 1.5707963), q_piece);
      } else if (mv == 3u && iy == 1) {
        // U': +90 deg around +Y
        let nx = iz;
        let nz = -ix;
        ix = nx;
        iz = nz;
        q_piece = quat_compose(quat_from_axis_angle(vec3f(0.0, 1.0, 0.0), 1.5707963), q_piece);
      } else if (mv == 4u && iy == 1) {
        // U2: -180 deg around +Y
        ix = -ix;
        iz = -iz;
        q_piece = quat_compose(quat_from_axis_angle(vec3f(0.0, 1.0, 0.0), -3.14159265), q_piece);
      }
    }

    // Apply live fractional turn on the currently active slice
    var pos_local = vec3f(f32(ix), f32(iy), f32(iz));
    var on_active_slice = 0.0;
    if ((cur_op == 0u || cur_op == 2u) && ix == 1) {
      let sgn = select(1.0, -1.0, cur_op == 0u);
      let q_live = quat_from_axis_angle(vec3f(1.0, 0.0, 0.0), sgn * 1.5707963 * turn_frac);
      pos_local = card_quat_rot_fwd(q_live, pos_local);
      q_piece = quat_compose(q_live, q_piece);
      on_active_slice = 1.0;
    } else if ((cur_op == 1u || cur_op == 3u || cur_op == 4u) && iy == 1) {
      let full_ang = select(select(1.5707963, -1.5707963, cur_op == 1u), -3.14159265, cur_op == 4u);
      let q_live = quat_from_axis_angle(vec3f(0.0, 1.0, 0.0), full_ang * turn_frac);
      pos_local = card_quat_rot_fwd(q_live, pos_local);
      q_piece = quat_compose(q_live, q_piece);
      on_active_slice = 1.0;
    }

    let q_world = quat_compose(q_global, q_piece);
    let world_ctr = cube_center + card_quat_rot_fwd(q_global, pos_local * pitch_unit);

    let slot = idx * 2u;
    particles_out[slot] = Particle(
      vec4f(world_ctr, pitch_unit * 0.482),
      q_world
    );
    particles_out[slot + 1u] = Particle(
      vec4f(f32(orig_ix), f32(orig_iy), f32(orig_iz), on_active_slice),
      vec4f(f32(cur_tok_idx), (f32(cur_step) + turn_frac) / cycle_steps_f, f32(cur_step), turn_frac)
    );

    // Cubie #26 is the original URF corner (`orig_ix=1, orig_iy=1, orig_iz=1`) tracked by the 3D callout line!
    if (idx == 26u) {
      particles_out[54u] = Particle(
        vec4f(world_ctr, f32(cur_tok_idx)),
        vec4f((f32(cur_step) + turn_frac) / cycle_steps_f, f32(cur_step), turn_frac, 1.0)
      );
    }
  } else if (idx > 54u && idx < 64u) {
    particles_out[idx] = Particle(vec4f(0.0), vec4f(0.0));
  }
}

@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  if (gid.x >= 64u) {
    return;
  }
  write_cubie_state(gid.x, frame.time);
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  if (gid.x >= 64u) {
    return;
  }
  write_cubie_state(gid.x, frame.time);
}

struct ParticleVSOut {
  @builtin(position) clip_pos: vec4f,
};

@vertex
fn particle_vert(@builtin(vertex_index) _vid: u32, @builtin(instance_index) _iid: u32) -> ParticleVSOut {
  return ParticleVSOut(vec4f(0.0, 0.0, -2.0, 1.0));
}

@fragment
fn particle_frag(_in: ParticleVSOut) -> @location(0) vec4f {
  return vec4f(0.0);
}

// ============================================================================
// Ray-Traced Rounded Physical 3x3x3 Speedcube + Studio Backdrop + Spatial Cards
// ============================================================================
struct CubieHit {
  hit: bool,
  t: f32,
  color: vec3f,
};

fn sticker_color_linear(face_axis: i32, face_sign: f32) -> vec3f {
  // Standard WCA scheme: +Y Yellow, -Y White, +X Red, -X Orange, +Z Green, -Z Blue
  if (face_axis == 0) {
    return select(vec3f(0.92, 0.24, 0.03), vec3f(0.78, 0.04, 0.08), face_sign > 0.0);
  }
  if (face_axis == 1) {
    return select(vec3f(0.88, 0.90, 0.93), vec3f(0.92, 0.72, 0.03), face_sign > 0.0);
  }
  return select(vec3f(0.04, 0.19, 0.78), vec3f(0.04, 0.56, 0.14), face_sign > 0.0);
}

fn shade_cubie_pbr(
  local_p: vec3f,
  local_n: vec3f,
  world_n: vec3f,
  rd: vec3f,
  half_ext: f32,
  orig_ijk: vec3f,
  active_slice: f32,
  light_dir: vec3f
) -> vec3f {
  let abs_n = abs(local_n);
  var face_axis = 2;
  var face_sign = sign(local_n.z);
  var uv_face = local_p.xy / max(half_ext, 1e-3);
  var has_sticker = abs(orig_ijk.z - face_sign) < 0.25;

  if (abs_n.x > abs_n.y && abs_n.x > abs_n.z) {
    face_axis = 0;
    face_sign = sign(local_n.x);
    uv_face = local_p.yz / max(half_ext, 1e-3);
    has_sticker = abs(orig_ijk.x - face_sign) < 0.25;
  } else if (abs_n.y > abs_n.z) {
    face_axis = 1;
    face_sign = sign(local_n.y);
    uv_face = local_p.xz / max(half_ext, 1e-3);
    has_sticker = abs(orig_ijk.y - face_sign) < 0.25;
  }

  // Rounded recessed sticker inset (`0.83` of cubie half-width, corner radius `0.16`)
  let d_sticker = card_sd_round_rect2d(uv_face, vec2f(0.83, 0.83), 0.16);
  let sticker_mask = select(0.0, 1.0 - smoothstep(-0.02, 0.02, d_sticker), has_sticker);

  let abs_plastic = vec3f(0.035, 0.04, 0.052);
  let sticker_col = sticker_color_linear(face_axis, face_sign);
  let albedo = mix(abs_plastic, sticker_col, sticker_mask);

  let v_dir = -rd;
  let l1 = normalize(light_dir);
  let l2 = normalize(vec3f(-0.55, 0.35, 0.75));
  let ndl1 = max(dot(world_n, l1), 0.0);
  let ndl2 = max(dot(world_n, l2), 0.0);

  let h1 = normalize(l1 + v_dir);
  let shininess = mix(28.0, 72.0, sticker_mask);
  let spec = pow(max(dot(world_n, h1), 0.0), shininess) * mix(0.14, 0.26, sticker_mask);
  let fresnel = pow(1.0 - clamp(dot(world_n, v_dir), 0.0, 1.0), 4.0) * 0.08;

  var col = albedo * (0.24 + 0.72 * ndl1 + 0.24 * ndl2) + vec3f(spec + fresnel);
  // Subtle warm rim pulse on the currently turning slice
  if (active_slice > 0.5 && sticker_mask < 0.2) {
    col += vec3f(0.10, 0.26, 0.55) * 0.18;
  }
  return col;
}

fn trace_speedcube(ro: vec3f, rd: vec3f, light_dir: vec3f) -> CubieHit {
  let cube_center = vec3f(-3.0, 2.0, -148.0);
  // Fast bounding-sphere early-out around the 3x3x3 cube (`R = 54`)
  let oc = ro - cube_center;
  let b_sph = dot(oc, rd);
  let c_sph = dot(oc, oc) - 56.0 * 56.0;
  if (b_sph * b_sph - c_sph < 0.0) {
    return CubieHit(false, 1e6, vec3f(0.0));
  }

  var best_t = 1e6;
  var best_col = vec3f(0.0);

  for (var i = 0u; i < 27u; i++) {
    let p0 = particles_in[i * 2u];
    let p1 = particles_in[i * 2u + 1u];
    let ctr = p0.pos.xyz;
    let hext = p0.pos.w;
    let q_w = p0.vel;

    let ro_l = card_quat_rot_inv(q_w, ro - ctr);
    let rd_l = card_quat_rot_inv(q_w, rd);

    let inv_d = 1.0 / select(rd_l, sign(rd_l) * 1e-6, abs(rd_l) < vec3f(1e-6));
    let t0 = (-vec3f(hext) - ro_l) * inv_d;
    let t1 = ( vec3f(hext) - ro_l) * inv_d;
    let tmin3 = min(t0, t1);
    let tmax3 = max(t0, t1);
    let t_near = max(max(tmin3.x, tmin3.y), tmin3.z);
    let t_far = min(min(tmax3.x, tmax3.y), tmax3.z);

    if (t_far >= max(t_near, 1e-3) && t_near > 1e-3 && t_near < best_t) {
      // Short 5-step analytical round-box bevel refinement so cubies have realistic R2.4 chamfered edges!
      let bevel_r = hext * 0.14;
      let inner_b = vec3f(hext - bevel_r);
      var tm = t_near;
      var hit_round = false;
      for (var st = 0u; st < 7u; st++) {
        let lp = ro_l + rd_l * tm;
        let q = abs(lp) - inner_b;
        let d = length(max(q, vec3f(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0) - bevel_r;
        if (d < 0.025) {
          hit_round = true;
          break;
        }
        tm += d;
        if (tm > t_far + 0.2) {
          break;
        }
      }
      if (hit_round && tm < best_t) {
        let hp = ro_l + rd_l * tm;
        let eps = 0.02;
        let qpx = abs(hp + vec3f(eps, 0.0, 0.0)) - inner_b;
        let qmx = abs(hp - vec3f(eps, 0.0, 0.0)) - inner_b;
        let qpy = abs(hp + vec3f(0.0, eps, 0.0)) - inner_b;
        let qmy = abs(hp - vec3f(0.0, eps, 0.0)) - inner_b;
        let qpz = abs(hp + vec3f(0.0, 0.0, eps)) - inner_b;
        let qmz = abs(hp - vec3f(0.0, 0.0, eps)) - inner_b;
        let dx = (length(max(qpx, vec3f(0.0))) + min(max(qpx.x, max(qpx.y, qpx.z)), 0.0)) -
                 (length(max(qmx, vec3f(0.0))) + min(max(qmx.x, max(qmx.y, qmx.z)), 0.0));
        let dy = (length(max(qpy, vec3f(0.0))) + min(max(qpy.x, max(qpy.y, qpy.z)), 0.0)) -
                 (length(max(qmy, vec3f(0.0))) + min(max(qmy.x, max(qmy.y, qmy.z)), 0.0));
        let dz = (length(max(qpz, vec3f(0.0))) + min(max(qpz.x, max(qpz.y, qpz.z)), 0.0)) -
                 (length(max(qmz, vec3f(0.0))) + min(max(qmz.x, max(qmz.y, qmz.z)), 0.0));
        let ln = normalize(vec3f(dx, dy, dz));
        let wn = normalize(card_quat_rot_fwd(q_w, ln));

        best_t = tm;
        best_col = shade_cubie_pbr(hp, ln, wn, rd, hext, p1.pos.xyz, p1.pos.w, light_dir);
      }
    }
  }

  return CubieHit(best_t < 1e5, best_t, best_col);
}

fn eval_studio_environment(ro: vec3f, rd: vec3f) -> vec4f {
  // Architectural warm-slate exhibition studio + subtle tabletop reflection plane at y = -48
  let sky_t = clamp(rd.y * 0.5 + 0.5, 0.0, 1.0);
  var bg = mix(vec3f(0.035, 0.045, 0.068), vec3f(0.095, 0.125, 0.185), pow(sky_t, 0.85));
  let softbox = pow(max(dot(rd, normalize(vec3f(-0.2, 0.65, -0.72))), 0.0), 6.0);
  bg += vec3f(0.08, 0.11, 0.16) * softbox;

  var hit_t = 1e5;
  if (rd.y < -1e-3) {
    let t_floor = (-48.0 - ro.y) / rd.y;
    if (t_floor > 0.1 && t_floor < 650.0) {
      let fp = ro + rd * t_floor;
      let gx = abs(fract(fp.x / 28.0 + 0.5) - 0.5);
      let gz = abs(fract(fp.z / 28.0 + 0.5) - 0.5);
      let line = 1.0 - smoothstep(0.0, 0.022, min(gx, gz));
      let radial_fade = exp(-length(fp.xz - vec2f(0.0, -155.0)) * 0.0045);
      // Soft contact shadow under the floating speedcube
      let shadow_d = length(fp.xz - vec2f(-10.0, -148.0));
      let contact_ao = smoothstep(10.0, 52.0, shadow_d);
      let floor_base = mix(vec3f(0.032, 0.040, 0.056), vec3f(0.075, 0.105, 0.155), line * 0.55);
      bg = mix(bg, floor_base * (0.45 + 0.55 * contact_ao), radial_fade * 0.92);
      hit_t = t_floor;
    }
  }
  return vec4f(bg, hit_t);
}

struct FullscreenOut {
  @builtin(position) pos: vec4f,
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
  let abs_vr = abs(frame.vr180_mode);
  let is_spherical_vr = abs_vr > 0.5 && abs_vr < 2.5;
  let fov_boost = select(1.0, 1.56, abs_vr < 0.5);
  let rd = normalize(vec3f(
    dot(ray.dir, frame.rightward) * fov_boost,
    dot(ray.dir, frame.upward) * fov_boost,
    -dot(ray.dir, frame.forward)
  ));

  // Comfortable tabletop reading distance in VR180/VR360 (~1.15m) and full two-card framing in 16:9 2D / Spatial!
  var ro = vec3f(0.0, 4.0, select(34.0, -34.0, is_spherical_vr));
  if (abs_vr > 0.5) {
    let eye_center = frame.camera_position - frame.cone_back_scale * frame.look_distance * frame.forward;
    let ed = ray.origin - eye_center;
    ro += vec3f(
      dot(ed, frame.rightward),
      dot(ed, frame.upward),
      -dot(ed, frame.forward)
    ) * 0.28;
  }

  let light_dir = normalize(vec3f(0.34, 0.68, 0.65));
  let cube_meta = particles_in[54u];
  let ufr_corner_pos = cube_meta.pos.xyz;
  let cur_move_idx = i32(round(cube_meta.pos.w));
  let cycle_prog = clamp(cube_meta.vel.x, 0.0, 1.0);
  let cur_step_u = u32(round(cube_meta.vel.y));
  let active_row = i32((cur_step_u / 4u) % 3u);

  let mode_sel = u32(clamp(round(p_card_mode()), 0.0, 3.0));
  let c_scale = clamp(p_card_scale(), 0.6, 1.5);
  let glass_op = clamp(p_glass_opacity(), 0.35, 1.0);
  let card_half = vec2f(44.0, 28.0) * c_scale; // Exact 1408:896 aspect ratio!

  // 1. Studio backdrop & floor
  let env = eval_studio_environment(ro, rd);
  var color = env.rgb + particles * 0.0;
  var nearest_opaque_t = env.w;

  // 2. Physical 3x3x3 speedcube
  let cube_hit = trace_speedcube(ro, rd, light_dir);
  if (cube_hit.hit && cube_hit.t < nearest_opaque_t) {
    color = cube_hit.color;
    nearest_opaque_t = cube_hit.t;
  }

  // 3. Primary Left/Right Declarative Formula & Lecture Cards (`#import optics::cards`)
  var primary_layer = 0;
  var primary_tok_count = 4;
  var primary_active_tok = cur_move_idx;
  var primary_rows = 3;
  var primary_accent = vec3f(0.08, 0.32, 0.92);
  var primary_style = CARD_STYLE_MATTE_PAPER;

  if (mode_sel == 1u) {
    primary_layer = 1; // Matte Paper OLL Sune Card (7 tokens executed 1:1 by write_cubie_state!)
    primary_tok_count = 7;
    primary_active_tok = cur_move_idx;
    primary_rows = 2;
    primary_accent = vec3f(0.82, 0.38, 0.02);
  } else if (mode_sel == 3u) {
    primary_layer = 3; // Engineering Blueprint Card (4 static mechanical spec pills — disable move-synchronized highlight)
    primary_tok_count = 4;
    primary_active_tok = -1;
    primary_rows = 2;
    primary_accent = vec3f(0.06, 0.72, 0.92);
    primary_style = CARD_STYLE_BLUEPRINT_PANEL;
  }

  let left_card_ctr = vec3f(-80.0, 4.0, -150.0);
  let left_card_q = quat_from_axis_angle(vec3f(0.0, 1.0, 0.0), 0.28);

  if (mode_sel != 2u) {
    let left_hit = trace_planar_card(
      ro,
      rd,
      left_card_ctr,
      left_card_q,
      card_half,
      0.85,
      2.2 * c_scale,
      primary_layer,
      primary_style,
      primary_active_tok,
      primary_tok_count,
      true,
      active_row % primary_rows,
      primary_rows,
      cycle_prog,
      primary_accent,
      light_dir
    );
    if (left_hit.hit && left_hit.t < nearest_opaque_t) {
      color = mix(color, left_hit.color, left_hit.alpha);
      if (left_hit.alpha > 0.96) {
        nearest_opaque_t = left_hit.t;
      }
    }
  }

  // 4. Translucent Frosted-Glass Spatial HUD Card (Planar in Mode 0, Ergonomic Curved Cylinder in Mode 2!)
  var glass_hit = card_empty_hit();
  var leader_anchor = vec3f(34.0, 10.0, -142.0);

  if (mode_sel == 0u) {
    let right_ctr = vec3f(76.0, 4.5, -148.0);
    let right_q = quat_from_axis_angle(vec3f(0.0, 1.0, 0.0), -0.28);
    glass_hit = trace_planar_card(
      ro,
      rd,
      right_ctr,
      right_q,
      card_half * 0.94,
      0.65,
      2.2 * c_scale,
      2,
      CARD_STYLE_FROSTED_GLASS,
      -1,
      0,
      true,
      i32((cur_step_u / 4u) % 2u),
      2,
      cycle_prog,
      vec3f(0.14, 0.68, 0.98),
      light_dir
    );
    leader_anchor = right_ctr + card_quat_rot_fwd(right_q, vec3f(-card_half.x * 0.90, 4.0, 0.0));
  } else if (mode_sel == 2u) {
    glass_hit = trace_curved_hud_card(
      ro,
      rd,
      vec3f(0.0, 0.0, 0.0),
      154.0,
      0.44,
      0.64 * c_scale,
      5.0,
      32.0 * c_scale,
      2,
      CARD_STYLE_FROSTED_GLASS,
      -1,
      0,
      true,
      i32((cur_step_u / 4u) % 2u),
      2,
      cycle_prog,
      vec3f(0.14, 0.68, 0.98)
    );
    let anchor_ang = 0.44 - 0.32 * c_scale;
    leader_anchor = vec3f(sin(anchor_ang) * 154.0, 6.0, -cos(anchor_ang) * 154.0);
  }

  if (glass_hit.hit && glass_hit.t < nearest_opaque_t) {
    let eff_alpha = clamp(glass_hit.alpha * glass_op, 0.0, 1.0);
    color = mix(color, glass_hit.color, eff_alpha);
  }

  // 5. Anti-aliased 3D Callout Leader Line tracking the live rotating URF corner cubie!
  if ((mode_sel == 0u || mode_sel == 2u) && p_leader_glow() > 0.01) {
    let occlusion_t = select(nearest_opaque_t, min(nearest_opaque_t, glass_hit.t), glass_hit.hit);
    color += eval_card_leader_line(
      ro,
      rd,
      leader_anchor,
      ufr_corner_pos,
      0.42,
      vec3f(0.20, 0.76, 1.0) * p_leader_glow(),
      occlusion_t
    );
  }

  return vec4f(max(color, vec3f(0.0)), 1.0);
}
