// Lagopus Optics — Signed Distance Fields, Ray Intersections & Fractal Folds

fn sd_sphere(p: vec3f, r: f32) -> f32 {
  return length(p) - r;
}

fn sd_box(p: vec3f, b: vec3f) -> f32 {
  let q = abs(p) - b;
  return length(max(q, vec3f(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

fn sd_octahedron(p_in: vec3f, s: f32) -> f32 {
  let p = abs(p_in);
  return (p.x + p.y + p.z - s) * 0.57735027;
}

fn sd_torus(p: vec3f, t: vec2f) -> f32 {
  let q = vec2f(length(p.xz) - t.x, p.y);
  return length(q) - t.y;
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
  let h = max(k - abs(a - b), 0.0) / k;
  return min(a, b) - h * h * k * 0.25;
}

struct SphereHit {
  hit: bool,
  t_near: f32,
  t_far: f32,
};

fn intersect_sphere(ro: vec3f, rd: vec3f, center: vec3f, radius: f32) -> SphereHit {
  let oc = ro - center;
  let b = dot(oc, rd);
  let c = dot(oc, oc) - radius * radius;
  let h = b * b - c;
  if (h < 0.0) {
    return SphereHit(false, 0.0, 0.0);
  }
  let sq = sqrt(h);
  let t0 = -b - sq;
  let t1 = -b + sq;
  if (t1 < 0.001) {
    return SphereHit(false, 0.0, 0.0);
  }
  return SphereHit(true, t0, t1);
}

// 4D Apollonian inversion fold for selective mirror-world fractal patterns
fn apollonian_aura(p_in: vec3f, t: f32) -> vec2f {
  var p = vec4f(p_in * 0.006, 0.12 * sin(t * 0.35));
  var scale = 1.0;
  var trap = 100.0;
  for (var i = 0u; i < 6u; i++) {
    p = -1.0 + 2.0 * fract(0.5 * p + 0.5);
    let r2 = max(dot(p, p), 0.02);
    trap = min(trap, r2);
    let k = 1.25 / r2;
    p *= k;
    scale *= k;
  }
  let d = abs(p.y) / scale;
  return vec2f(d, trap);
}

// Analytical intersection with the interior of a 14-face cuboctahedral mirror chamber
struct CavityHit {
  hit: bool,
  t: f32,
  inward_normal: vec3f,
  facet_id: u32,
};

fn intersect_mirror_cavity(ro: vec3f, rd: vec3f, half_extent: f32) -> CavityHit {
  let s3 = 0.57735027;
  let normals = array<vec3f, 14>(
    vec3f( 1.0,  0.0,  0.0), vec3f(-1.0,  0.0,  0.0),
    vec3f( 0.0,  1.0,  0.0), vec3f( 0.0, -1.0,  0.0),
    vec3f( 0.0,  0.0,  1.0), vec3f( 0.0,  0.0, -1.0),
    vec3f( s3,   s3,   s3),  vec3f(-s3,   s3,   s3),
    vec3f( s3,  -s3,   s3),  vec3f(-s3,  -s3,   s3),
    vec3f( s3,   s3,  -s3),  vec3f(-s3,   s3,  -s3),
    vec3f( s3,  -s3,  -s3),  vec3f(-s3,  -s3,  -s3)
  );
  var best_t = 1e9;
  var best_n = vec3f(0.0, 1.0, 0.0);
  var best_id = 0u;
  var found = false;

  for (var i = 0u; i < 14u; i++) {
    let n = normals[i];
    let denom = dot(rd, n);
    if (denom > 0.0001) {
      let d_plane = select(half_extent * 0.88, half_extent, i < 6u);
      let t = (d_plane - dot(ro, n)) / denom;
      if (t > 0.5 && t < best_t) {
        best_t = t;
        best_n = -n; // inward mirror normal
        best_id = i;
        found = true;
      }
    }
  }
  return CavityHit(found, best_t, best_n, best_id);
}
