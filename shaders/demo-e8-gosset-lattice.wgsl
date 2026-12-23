// Demo: 8D E8 Exceptional Lie Group Root Lattice & Gosset 4_21 Quasi-Crystal
// Category: HIGHDIM (8D E8 Lattice Coxeter-Plane Projection + O(8) Exact D8/E8 Nearest-Lattice Folding)
// Embeds 3D space as a rotating 3-plane inside R^8 and evaluates the exact 8D E8 root honeycomb
// (D8 U (D8 + 1/2)), producing an intricate 8D-to-3D quasi-crystalline star-polytope cathedral!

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

// Generate one of the 240 exact 8D root vectors of E8 from index iid!
fn e8_root_8d(idx: u32) -> array<f32, 8> {
  var v = array<f32, 8>(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
  let m = idx % 240u;
  if (m < 112u) {
    // 112 integer roots: (+/-1, +/-1, 0, 0, 0, 0, 0, 0) across 28 pairs * 4 sign combos
    let pair_idx = m / 4u;
    let signs = m % 4u;
    var p_cnt = 0u;
    var i0 = 0u;
    var j0 = 1u;
    for (var i = 0u; i < 8u; i++) {
      for (var j = i + 1u; j < 8u; j++) {
        if (p_cnt == pair_idx) {
          i0 = i;
          j0 = j;
        }
        p_cnt += 1u;
      }
    }
    v[i0] = select(-1.0, 1.0, (signs & 1u) == 0u);
    v[j0] = select(-1.0, 1.0, (signs & 2u) == 0u);
  } else {
    // 128 spinor half-integer roots: (+/-0.5)^8 with an EVEN number of minus signs
    let spin = m - 112u;
    var parity = 0u;
    for (var b = 0u; b < 7u; b++) {
      let bit = (spin >> b) & 1u;
      parity ^= bit;
      v[b] = select(0.5, -0.5, bit == 1u);
    }
    v[7] = select(0.5, -0.5, parity == 1u);
  }
  return v;
}

// Project an 8D vector into R^3 via 3 orthonormal 8D Coxeter-inspired basis vectors rotated in 4 8D planes
fn project_8d_to_3d(x_in: array<f32, 8>, t: f32) -> vec3f {
  var x = x_in;
  let s = t * 0.24 * p_rot8d();
  let r04 = rot2(vec2f(x[0], x[4]), s);
  x[0] = r04.x; x[4] = r04.y;
  let r15 = rot2(vec2f(x[1], x[5]), s * 0.78 + 0.4);
  x[1] = r15.x; x[5] = r15.y;
  let r26 = rot2(vec2f(x[2], x[6]), s * 0.618 - 0.3);
  x[2] = r26.x; x[6] = r26.y;
  let r37 = rot2(vec2f(x[3], x[7]), s * 0.47 + 0.9);
  x[3] = r37.x; x[7] = r37.y;

  // Orthonormal 3x8 Coxeter-plane projection rows (each row has norm 1 and rows are mutually orthogonal!)
  // Row U, V = H4/E8 30-fold Coxeter plane; Row W = secondary orthogonal symmetry plane
  var px = 0.0;
  var py = 0.0;
  var pz = 0.0;
  for (var k = 0u; k < 8u; k++) {
    let a = (f32(k) + 0.5) * (PI / 8.0);
    let b = (f32(k) + 0.5) * (3.0 * PI / 8.0);
    px += x[k] * 0.5 * cos(a);
    py += x[k] * 0.5 * sin(a);
    pz += x[k] * 0.5 * cos(b);
  }
  return vec3f(px, py, pz);
}

@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_out)) { return; }
  let fi = f32(idx);
  let root = e8_root_8d(idx);
  let shell_r = 115.0 + (hash11(fi * 2.17) * 145.0);
  let p3 = project_8d_to_3d(root, 0.0) * shell_r;
  particles_out[idx] = Particle(
    vec4f(p3, hash11(fi * 5.09)),
    vec4f(shell_r, hash11(fi * 3.41) * TAU, 0.0, 0.9 + hash11(fi * 6.91) * 1.6)
  );
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let t = frame.time * p_speed();
  let root = e8_root_8d(idx);
  let breathe = 1.0 + 0.12 * sin(t * 0.6 + pt.vel.y);
  let jitter_a = pt.vel.y + t * 0.22;
  let j = vec3f(cos(jitter_a), sin(jitter_a * 1.3), sin(jitter_a * 0.7)) * 8.0;
  let p3 = project_8d_to_3d(root, t) * (pt.vel.x * breathe) + j;
  pt.pos = vec4f(p3, pt.pos.w);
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
  let px_size = clamp(pt.vel.w * 2.0 / max(proj.r + 1.2, 0.35), 1.0, 7.2);
  let ndc_off = vec2f(
    quad.x * px_size * 2.0 / max(frame.screen_wh.x, 1.0),
    quad.y * px_size * 2.0 / max(frame.screen_wh.y, 1.0)
  );
  out.position = vec4f(proj.ndc.xy + ndc_off, 0.0, 1.0);
  out.local_uv = quad;
  let is_spinor = select(0.0, 1.0, (iid % 240u) >= 112u);
  out.color = mix(vec3f(0.26, 0.86, 1.0), vec3f(1.0, 0.72, 0.28), is_spinor * 0.7 + pt.pos.w * 0.3);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.4) * 0.50;
  return vec4f(in.color * a, a);
}

// Exact O(8) Conway-Sloane nearest D8 lattice point distance & 2nd-moment ridge in R^8!
// Returns vec2f(dist_to_nearest_D8_vertex, dist_to_voronoi_cell_ridge)
fn d8_nearest(x: array<f32, 8>) -> vec2f {
  var sum_i = 0;
  var d2 = 0.0;
  var max_err = -1.0;
  var max_idx = 0u;
  var errs = array<f32, 8>(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);

  for (var k = 0u; k < 8u; k++) {
    let rk = round(x[k]);
    let diff = x[k] - rk;
    let ad = abs(diff);
    errs[k] = ad;
    sum_i += i32(rk);
    d2 += ad * ad;
    if (ad > max_err) {
      max_err = ad;
      max_idx = k;
    }
  }
  // D8 requires even coordinate sum; if odd, flip the coordinate closest to 0.5!
  if ((sum_i & 1) != 0) {
    let old_e = errs[max_idx];
    let new_e = 1.0 - old_e;
    d2 += new_e * new_e - old_e * old_e;
    errs[max_idx] = new_e;
  }
  // Track largest coordinate deviation for crisp 8D Voronoi strut skeleton
  var top1 = 0.0;
  var top2 = 0.0;
  for (var k = 0u; k < 8u; k++) {
    let e = errs[k];
    if (e > top1) { top2 = top1; top1 = e; }
    else if (e > top2) { top2 = e; }
  }
  return vec2f(sqrt(max(d2, 0.0)), abs(top1 - top2) + abs(0.5 - top1));
}

// Lift 3D point p into rotating 8D subspace and evaluate exact E8 = D8 U (D8 + 1/2) quasi-crystal skeleton!
fn map_e8(p_in: vec3f, t: f32) -> vec3f {
  var p = p_in;
  let rxz = rot2(p.xz, t * 0.12);
  p = vec3f(rxz.x, p.y, rxz.y);

  let rad = length(p);
  let outer_shell = rad - 2.35 * p_shell();
  if (rad > 2.65 * p_shell()) {
    return vec3f(outer_shell, 0.0, 0.0);
  }

  // Lift R^3 -> R^8 using orthonormal Coxeter rows
  let q = p * 1.55;
  var x = array<f32, 8>(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
  for (var k = 0u; k < 8u; k++) {
    let a = (f32(k) + 0.5) * (PI / 8.0);
    let b = (f32(k) + 0.5) * (3.0 * PI / 8.0);
    x[k] = q.x * 0.5 * cos(a) + q.y * 0.5 * sin(a) + q.z * 0.5 * cos(b);
  }

  // Rotate the 3-plane smoothly inside R^8!
  let s = t * 0.24 * p_rot8d();
  let r04 = rot2(vec2f(x[0], x[4]), s);
  x[0] = r04.x; x[4] = r04.y;
  let r15 = rot2(vec2f(x[1], x[5]), s * 0.78 + 0.4);
  x[1] = r15.x; x[5] = r15.y;
  let r26 = rot2(vec2f(x[2], x[6]), s * 0.618 - 0.3);
  x[2] = r26.x; x[6] = r26.y;
  let r37 = rot2(vec2f(x[3], x[7]), s * 0.47 + 0.9);
  x[3] = r37.x; x[7] = r37.y;

  // Evaluate both cosets: D8 (integer roots) and D8 + 1/2 (spinor half-integer roots)!
  var x_half = array<f32, 8>(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
  for (var k = 0u; k < 8u; k++) { x_half[k] = x[k] - 0.5; }

  let d_int = d8_nearest(x);
  let d_spin = d8_nearest(x_half);

  let is_spinor = select(0.0, 1.0, d_spin.x < d_int.x);
  let v_dist = min(d_int.x, d_spin.x);
  // Dual-coset interference creates the 240-fold E8 Gosset Voronoi struts!
  let coset_bridge = abs(d_int.x - d_spin.x);
  let ridge = min(min(d_int.y, d_spin.y), coset_bridge * 1.15);

  let strut_w = 0.042 * p_strut();
  let d_strut = (ridge - strut_w) / 1.55;
  let d_node = (v_dist - strut_w * 3.2) / 1.55;

  // Carve inner observatory sanctuary so viewer/camera can look outward or orbit outside
  let core_glow = (rad - 0.32);
  let mat = select(select(1.0, 2.0, d_node < d_strut), 3.0, core_glow < min(d_strut, d_node));
  let struct_d = max(min(d_strut, d_node), outer_shell);
  return vec3f(min(struct_d, max(core_glow, outer_shell)), mat, is_spinor);
}

fn calc_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.0025, -0.0025);
  return normalize(
    e.xyy * map_e8(p + e.xyy, t).x +
    e.yyx * map_e8(p + e.yyx, t).x +
    e.yxy * map_e8(p + e.yxy, t).x +
    e.xxx * map_e8(p + e.xxx, t).x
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

  let ro = ray.origin * 0.0060;
  let rd = ray.dir;

  var dist = 0.15;
  var hit = false;
  var res_hit = vec3f(0.0);
  var glow = vec3f(0.0);
  var steps = 0;

  for (var i = 0; i < 108; i++) {
    steps = i;
    let p = ro + rd * dist;
    let res = map_e8(p, t);
    let g = exp(-abs(res.x) * 26.0) * 0.009;
    let gcol = mix(vec3f(0.20, 0.80, 1.0), vec3f(1.0, 0.68, 0.24), res.z);
    glow += gcol * g;
    if (res.x < 0.0016) {
      hit = true;
      res_hit = res;
      break;
    }
    if (dist > 11.0) { break; }
    dist += max(res.x * 0.65, 0.0028);
  }

  let bg = mix(vec3f(0.007, 0.011, 0.026), vec3f(0.018, 0.028, 0.062), clamp(rd.y * 0.5 + 0.5, 0.0, 1.0));
  var col = bg + glow * p_glow();

  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t);
    let l1 = normalize(vec3f(0.5, 0.85, 0.45));
    let l2 = normalize(-p);
    let diff = max(dot(n, l1), 0.0) * 0.85 + max(dot(n, l2), 0.0) * 0.65;
    let spec = pow(max(dot(reflect(-l1, n), -rd), 0.0), 46.0);
    let fres = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
    let ao = exp(-f32(steps) * 0.018);

    var lit = vec3f(0.0);
    if (res_hit.y > 2.5) {
      lit = vec3f(1.6, 1.15, 0.55) * p_glow();
    } else if (res_hit.y > 1.5) {
      // E8 Root Node: sapphire for D8 integer roots, amber-gold for spinor half-integer roots
      let node_c = mix(vec3f(0.24, 0.86, 1.0), vec3f(1.0, 0.72, 0.26), res_hit.z);
      lit = node_c * (0.45 + diff * 0.95) * p_glow() + vec3f(1.0) * (spec * 1.1 + fres * 0.65);
    } else {
      let strut_c = mix(vec3f(0.45, 0.68, 0.92), vec3f(0.92, 0.74, 0.42), res_hit.z * 0.65);
      lit = strut_c * (0.24 + diff * 1.05) * ao + vec3f(0.88, 0.96, 1.0) * (spec * 0.95 + fres * 0.55);
    }
    col = mix(bg, lit, exp(-dist * 0.06)) + glow * p_glow() * 0.75;
  }

  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
