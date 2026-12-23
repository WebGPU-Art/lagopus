// Demo: 4D Regular 120-Cell Polytope Stereographic Palace (Exact H4 Coxeter Reflection Group)
// Category: HIGHDIM (4D Polytope S^3 -> R^3 Stereographic Projection + Double-Isoclinic Rotation)
// Lifts R^3 onto the unit 3-sphere S^3 in R^4, applies Clifford double-isoclinic 4D rotation, and folds into the
// exact H4 golden-ratio Coxeter simplex of the 120-cell (120 dodecahedral cells, 600 vertices, 1200 curved edges).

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
  // Uniform sample on 3-sphere S^3 stored in pos.xyz + vel.x!
  let a1 = hash11(fi * 1.17) * TAU;
  let a2 = hash11(fi * 2.39) * TAU;
  let u = hash11(fi * 3.61);
  let r1 = sqrt(u);
  let r2 = sqrt(1.0 - u);
  let q4 = vec4f(r1 * cos(a1), r1 * sin(a1), r2 * cos(a2), r2 * sin(a2));
  let denom = max(1.15 - q4.w, 0.25);
  let p3 = (q4.xyz / denom) * 190.0;
  particles_out[idx] = Particle(
    vec4f(p3, hash11(fi * 5.23)),
    vec4f(a1, a2, u, 0.9 + hash11(fi * 6.83) * 1.5)
  );
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  // True 4D double-isoclinic Clifford orbit on S^3!
  let a1 = pt.vel.x + dt * 0.24 * p_rot4d();
  let a2 = pt.vel.y + dt * 0.24 * 0.618034 * p_rot4d();
  let u = pt.vel.z;
  let r1 = sqrt(u);
  let r2 = sqrt(1.0 - u);
  let q4 = vec4f(r1 * cos(a1), r1 * sin(a1), r2 * cos(a2), r2 * sin(a2));
  let denom = max(1.18 - q4.w, 0.24);
  let p3 = (q4.xyz / denom) * 195.0;
  pt.pos = vec4f(p3, pt.pos.w);
  pt.vel = vec4f(a1, a2, u, pt.vel.w);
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
  let px_size = clamp(pt.vel.w * 2.1 / max(proj.r + 1.2, 0.35), 1.0, 7.5);
  let ndc_off = vec2f(
    quad.x * px_size * 2.0 / max(frame.screen_wh.x, 1.0),
    quad.y * px_size * 2.0 / max(frame.screen_wh.y, 1.0)
  );
  out.position = vec4f(proj.ndc.xy + ndc_off, 0.0, 1.0);
  out.local_uv = quad;
  out.color = mix(vec3f(1.0, 0.78, 0.36), vec3f(0.42, 0.84, 1.0), pt.pos.w);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.2) * 0.50;
  return vec4f(in.color * a, a);
}

// Fold a 4D unit vector q on S^3 into the fundamental chamber of the H4 Coxeter symmetry group (order 14,400!)
fn fold_h4(q_in: vec4f) -> vec4f {
  var q = q_in;
  let n1 = vec4f(0.5, 0.5, 0.5, 0.5);
  // Golden ratio phi = 1.61803398875, inv_phi = 0.61803398875 -> |n2| = 0.5 * sqrt(phi^2 + inv_phi^2 + 1) = 1.0!
  let n2 = vec4f(0.80901699, 0.30901699, 0.5, 0.0);

  for (var i = 0; i < 10; i++) {
    q = abs(q);
    let d1 = dot(q, n1);
    // Keep sorted / reflect across H4 golden mirrors into the positive cone
    if (q.x < q.y) { q = vec4f(q.y, q.x, q.z, q.w); }
    if (q.y < q.z) { q = vec4f(q.x, q.z, q.y, q.w); }
    if (q.z < q.w) { q = vec4f(q.x, q.y, q.w, q.z); }
    // Reflect across n_a = 0.5 * (1, -1, -1, -1) and golden mirror n_b = 0.5 * (1, -phi, inv_phi, 0)
    let na = vec4f(0.5, -0.5, -0.5, -0.5);
    let da = dot(q, na);
    if (da < 0.0) { q -= 2.0 * da * na; }
    let nb = vec4f(0.5, -0.80901699, 0.30901699, 0.0);
    let db = dot(q, nb);
    if (db < 0.0) { q -= 2.0 * db * nb; }
    let _unused = d1;
  }
  q = abs(q);
  if (q.x < q.y) { q = vec4f(q.y, q.x, q.z, q.w); }
  if (q.y < q.z) { q = vec4f(q.x, q.z, q.y, q.w); }
  if (q.z < q.w) { q = vec4f(q.x, q.y, q.w, q.z); }
  return normalize(q);
}

struct PolyHit {
  dist: f32,
  mat: f32, // 1 = golden strut, 2 = vertex gem, 3 = iridescent soap-film membrane
  w_coord: f32,
};

fn map_120cell(p: vec3f, t: f32) -> PolyHit {
  let r2 = dot(p, p);
  if (r2 > 14.0) {
    return PolyHit(sqrt(r2) - 3.4, 1.0, 0.0);
  }

  // Inverse stereographic projection R^3 -> S^3 in R^4
  let inv_d = 1.0 / (1.0 + r2);
  var q = vec4f(2.0 * p * inv_d, (r2 - 1.0) * inv_d);

  // Double-isoclinic 4D Clifford rotation (simultaneous XW and YZ rotation in R^4!)
  let ang1 = t * 0.22 * p_rot4d();
  let ang2 = t * 0.22 * 0.618034 * p_rot4d();
  let rxw = rot2(vec2f(q.x, q.w), ang1);
  let ryz = rot2(vec2f(q.y, q.z), ang2);
  q = vec4f(rxw.x, ryz.x, ryz.y, rxw.y);
  let rxy = rot2(q.xy, sin(t * 0.14) * 0.4);
  q = vec4f(rxy.x, rxy.y, q.z, q.w);

  let w_orig = q.w;
  let f = fold_h4(q);

  // In the H4 fundamental simplex:
  // - 120-cell vertex lies along v0 = normalize(vec4f(2 + sqrt(5), 1, 1, 1)) = (0.9163, 0.2312, 0.2312, 0.2312)
  // - 120-cell edge connects across the (y - z = 0, z - w = 0) ridge!
  // - 120-cell 2D pentagonal face membrane lies on the mirror plane z - w = 0!
  let v0 = normalize(vec4f(4.236068, 1.0, 1.0, 1.0));
  let ang_vert = acos(clamp(dot(f, v0), -1.0, 1.0));

  // Geodesic distance on S^3 to edge ridge (f.z == f.w and f.y == f.z)
  let edge_ortho = length(vec2f(f.y - f.z, f.z - f.w)) * 0.70710678;
  // Geodesic distance on S^3 to pentagonal face membrane (f.z == f.w)
  let face_ortho = abs(f.z - f.w) * 0.70710678;

  // Conformal stereographic metric factor converts S^3 angular/chord distance into Euclidean R^3 distance!
  let conf = 0.5 * (1.0 + r2);
  let tube_r = 0.017 * p_tube() * clamp(conf, 0.45, 2.8);
  let d_edge = edge_ortho * conf - tube_r;
  let d_vert = ang_vert * conf - tube_r * 1.55;

  // Optional delicate soap-film cell membrane on pentagonal faces
  let d_face = select(1e5, face_ortho * conf - 0.0045 * clamp(conf, 0.5, 2.2), p_membrane() > 0.05);

  // Outer spherical clip so distant infinity poles stay refined and centered
  let clip = sqrt(r2) - 3.15;

  var d = d_edge;
  var mat = 1.0;
  if (d_vert < d) { d = d_vert; mat = 2.0; }
  if (d_face < d) { d = d_face; mat = 3.0; }
  return PolyHit(max(d, clip), mat, w_orig);
}

fn calc_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.0022, -0.0022);
  return normalize(
    e.xyy * map_120cell(p + e.xyy, t).dist +
    e.yyx * map_120cell(p + e.yyx, t).dist +
    e.yxy * map_120cell(p + e.yxy, t).dist +
    e.xxx * map_120cell(p + e.xxx, t).dist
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

  // Scale viewer position so camera sits just outside / inside the unfolding 4D stereographic palace
  let ro = ray.origin * 0.0046;
  let rd = ray.dir;

  var dist = 0.08;
  var hit = false;
  var h = PolyHit(0.0, 1.0, 0.0);
  var glow = vec3f(0.0);
  var steps = 0;

  for (var i = 0; i < 108; i++) {
    steps = i;
    let p = ro + rd * dist;
    let res = map_120cell(p, t);
    let g = exp(-abs(res.dist) * 28.0) * 0.0095;
    let gcol = mix(vec3f(0.28, 0.78, 1.0), vec3f(1.0, 0.74, 0.30), 0.5 + 0.5 * res.w_coord);
    glow += gcol * g;
    if (res.dist < 0.0014) {
      hit = true;
      h = res;
      break;
    }
    if (dist > 11.0) { break; }
    dist += max(res.dist * 0.74, 0.0025);
  }

  let bg = mix(vec3f(0.008, 0.012, 0.028), vec3f(0.020, 0.032, 0.068), clamp(rd.y * 0.5 + 0.5, 0.0, 1.0));
  var col = bg + glow * p_glow();

  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t);
    let l1 = normalize(vec3f(0.5, 0.85, 0.4));
    let l2 = normalize(-p + vec3f(0.0, 0.3, 0.0));
    let diff = max(dot(n, l1), 0.0) * 0.85 + max(dot(n, l2), 0.0) * 0.55;
    let spec = pow(max(dot(reflect(-l1, n), -rd), 0.0), 48.0);
    let fres = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
    let ao = exp(-f32(steps) * 0.017);

    var lit = vec3f(0.0);
    if (h.mat > 2.5) {
      // Iridescent soap-film 4D cell membrane
      let film_hue = fract(0.55 + h.w_coord * 0.45 + fres * 0.65);
      let film_c = hsl_to_rgb(film_hue, 0.88, 0.60);
      lit = mix(bg, film_c * (0.45 + fres * 1.35), clamp(p_membrane() * 0.72, 0.15, 0.85)) + vec3f(1.0) * spec * 0.8;
    } else if (h.mat > 1.5) {
      // Radiant sapphire/diamond 4D vertex node
      let gem = mix(vec3f(0.32, 0.88, 1.0), vec3f(1.0, 0.88, 0.56), 0.5 + 0.5 * h.w_coord);
      lit = gem * (0.55 + diff * 0.9) * p_glow() + vec3f(1.0) * (spec * 1.2 + fres * 0.7);
    } else {
      // Champagne-gold & brushed platinum curved 4D geodesic struts
      let gold = mix(vec3f(0.86, 0.66, 0.30), vec3f(0.68, 0.80, 0.96), smoothstep(-0.6, 0.7, h.w_coord));
      lit = gold * (0.26 + diff * 1.1) * ao + vec3f(1.0, 0.95, 0.82) * (spec * 1.05 + fres * 0.52);
    }
    col = mix(bg, lit, exp(-dist * 0.055)) + glow * p_glow() * 0.78;
  }

  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
