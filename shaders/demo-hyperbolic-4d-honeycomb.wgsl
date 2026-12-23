// Demo: 4D Minkowski Space Hyperbolic {4,3,5} Coxeter Honeycomb Sanctuary
// Category: HIGHDIM (4D Lorentzian R^{3,1} Hyperboloid Reflection Group -> Poincare Ball H^3)
// Embeds the Poincare 3-ball onto the upper sheet of the 4D hyperboloid in Minkowski space R^{3,1},
// applies a continuous 4D Lorentz boost, and folds across the {4,3,5} hyperbolic Coxeter mirror group!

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
  let lon = hash11(fi * 1.37) * TAU;
  let lat = asin(clamp(hash11(fi * 2.61) * 2.0 - 1.0, -1.0, 1.0));
  let r = 55.0 + pow(hash11(fi * 3.89), 0.55) * 235.0;
  let p = vec3f(r * cos(lat) * cos(lon), r * sin(lat), r * cos(lat) * sin(lon));
  particles_out[idx] = Particle(
    vec4f(p, hash11(fi * 5.17)),
    vec4f(r, lon, lat, 0.85 + hash11(fi * 6.79) * 1.5)
  );
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  let next_lon = pt.vel.y + dt * (0.16 + 0.12 * pt.pos.w);
  let lat = pt.vel.z + sin(frame.time * 0.4 + pt.pos.w * TAU) * 0.05 * dt;
  let r = pt.vel.x;
  let p = vec3f(r * cos(lat) * cos(next_lon), r * sin(lat), r * cos(lat) * sin(next_lon));
  pt.pos = vec4f(p, pt.pos.w);
  pt.vel = vec4f(r, next_lon, lat, pt.vel.w);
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
  let px_size = clamp(pt.vel.w * 2.0 / max(proj.r + 1.2, 0.35), 1.0, 7.0);
  let ndc_off = vec2f(
    quad.x * px_size * 2.0 / max(frame.screen_wh.x, 1.0),
    quad.y * px_size * 2.0 / max(frame.screen_wh.y, 1.0)
  );
  out.position = vec4f(proj.ndc.xy + ndc_off, 0.0, 1.0);
  out.local_uv = quad;
  out.color = mix(vec3f(0.32, 0.90, 0.96), vec3f(0.98, 0.76, 0.38), pt.pos.w);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.3) * 0.48;
  return vec4f(in.color * a, a);
}

// Minkowski R^{3,1} inner product: <a, b>_{3,1} = ax*bx + ay*by + az*bz - aw*bw
fn dot_minkowski(a: vec4f, b: vec4f) -> f32 {
  return dot(a.xyz, b.xyz) - a.w * b.w;
}

// Evaluate {4,3,5} order-5 cubic hyperbolic honeycomb inside Poincare ball |p| < R_BALL
fn map_h3_honeycomb(p_in: vec3f, t: f32) -> vec3f {
  let r_ball = 2.25;
  var p = p_in;
  let rxz = rot2(p.xz, t * 0.14);
  p = vec3f(rxz.x, p.y, rxz.y);

  let r = length(p);
  if (r >= r_ball * 0.975) {
    return vec3f(r - r_ball * 0.965, 0.0, 0.0);
  }

  let u = p / r_ball;
  let u2 = dot(u, u);
  let denom = max(1.0 - u2, 0.015);

  // Lift Poincare ball point u onto upper hyperboloid X in R^{3,1} (X.xyz^2 - X.w^2 = -1)
  var x = vec4f(2.0 * u / denom, (1.0 + u2) / denom);

  // Smooth 4D Lorentz boost in (X.z, X.w) — true isometric hyperbolic flight in H^3!
  let eta_boost = sin(t * 0.28) * 0.85;
  let ch = cosh(eta_boost);
  let sh = sinh(eta_boost);
  x = vec4f(x.x, x.y, ch * x.z + sh * x.w, sh * x.z + ch * x.w);

  // Order-5 cubic hyperbolic honeycomb {4,3,5}:
  // Spacelike cell-wall mirror normal N in R^{3,1} with <N, N>_{3,1} = 1:
  // cos(PI/5) = phi / 2 = 0.80901699; for {4,3,5} dihedral PI/5: nx = ny = nz = phi/2?
  // Exact unit spacelike normal for {4,3,5}: N = (cosh_a, 0, 0, sinh_a) after octahedral sorting x >= y >= z >= 0,
  // where nx = sqrt((1 + sqrt(5)) / 2) = 1.27201965, nw = sqrt(phi - 1) = 0.78615138 -> nx^2 - nw^2 = phi - (phi - 1) = 1.0!!
  let nx = 1.27201965 * p_curvature();
  let nw = sqrt(max(nx * nx - 1.0, 0.05));
  let n_cell = vec4f(nx, 0.0, 0.0, nw);

  var folds = 0.0;
  for (var i = 0; i < 12; i++) {
    x = vec4f(abs(x.xyz), x.w);
    if (x.x < x.y) { x = vec4f(x.y, x.x, x.z, x.w); }
    if (x.y < x.z) { x = vec4f(x.x, x.z, x.y, x.w); }
    if (x.x < x.y) { x = vec4f(x.y, x.x, x.z, x.w); }

    let m = dot_minkowski(x, n_cell);
    if (m > 0.0) {
      // Lorentzian reflection across unit spacelike hyperplane: X' = X - 2 <X, N>_{3,1} N
      x -= 2.0 * m * n_cell;
      folds += 1.0;
    }
  }

  // Hyperbolic distance to cell edges (x.y == x.z and cell mirror m == 0) & vertices
  let m_wall = abs(dot_minkowski(x, n_cell));
  let edge_d_hyp = length(vec2f(x.y - x.z, m_wall)) * 0.7071;
  let pillar_d_hyp = length(vec2f(x.y, x.z));
  let skel_hyp = min(edge_d_hyp, pillar_d_hyp * 0.85);

  // Poincare conformal metric factor converts hyperbolic H^3 distance into Euclidean R^3 distance:
  // ds_euclid = r_ball * ((1 - u^2) / 2) * ds_hyp!
  let poincare_scale = r_ball * 0.5 * denom;
  let tube = (skel_hyp - 0.12 * p_aperture()) * poincare_scale;

  // Cut a front hemisphere / lens window so the camera gazes deep into the infinite hyperbolic crystal dome!
  let cut = -p_in.z - 0.95;
  let outer = r - r_ball * 0.955;
  return vec3f(max(tube, outer), folds / 12.0, u2);
}

fn calc_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.0022, -0.0022);
  return normalize(
    e.xyy * map_h3_honeycomb(p + e.xyy, t).x +
    e.yyx * map_h3_honeycomb(p + e.yyx, t).x +
    e.yxy * map_h3_honeycomb(p + e.yxy, t).x +
    e.xxx * map_h3_honeycomb(p + e.xxx, t).x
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

  let ro = ray.origin * 0.0054;
  let rd = ray.dir;

  var dist = 0.10;
  var hit = false;
  var h = vec3f(0.0);
  var glow = vec3f(0.0);
  var steps = 0;

  for (var i = 0; i < 112; i++) {
    steps = i;
    let p = ro + rd * dist;
    let res = map_h3_honeycomb(p, t);
    let g = exp(-abs(res.x) * 32.0) * 0.0085;
    glow += mix(vec3f(0.18, 0.86, 0.96), vec3f(1.0, 0.72, 0.30), res.y) * g;
    if (res.x < 0.0012) {
      hit = true;
      h = res;
      break;
    }
    if (dist > 10.0) { break; }
    dist += max(res.x * 0.68, 0.002);
  }

  let bg = mix(vec3f(0.007, 0.014, 0.028), vec3f(0.018, 0.036, 0.068), clamp(rd.y * 0.5 + 0.5, 0.0, 1.0));
  var col = bg + glow * p_glow();

  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t);
    let l1 = normalize(vec3f(0.45, 0.85, 0.45));
    let l2 = normalize(-p);
    let diff = max(dot(n, l1), 0.0) * 0.88 + max(dot(n, l2), 0.0) * 0.52;
    let spec = pow(max(dot(reflect(-l1, n), -rd), 0.0), 44.0);
    let fres = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
    let ao = exp(-f32(steps) * 0.017);

    // Generation-indexed stained-crystal & gilded ivory palette
    let depth_hue = fract(0.50 + h.y * 0.55 + h.z * 0.25);
    let crystal = hsl_to_rgb(depth_hue, 0.72, 0.58);
    let ivory = vec3f(0.94, 0.90, 0.80);
    let albedo = mix(ivory, crystal, 0.68);
    let boundary_glow = vec3f(0.32, 0.92, 1.0) * smoothstep(0.68, 0.96, h.z) * 0.85 * p_glow();

    let lit = albedo * (0.26 + diff) * ao + boundary_glow + vec3f(1.0, 0.95, 0.84) * (spec * 0.95 + fres * 0.55);
    col = mix(bg, lit, exp(-dist * 0.055)) + glow * p_glow() * 0.78;
  }

  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
