// Lagopus Optics — Math, Color, Noise, Dispersion, and Mie Scattering Helpers

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

fn hash11(p: f32) -> f32 {
  var p3 = fract(p * 0.1031);
  p3 += dot(vec3f(p3), vec3f(p3 + 33.33));
  return fract((p3 + p3) * p3);
}

fn hash21(p: vec2f) -> f32 {
  var p3 = fract(vec3f(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn hash31(p3_in: vec3f) -> f32 {
  var p3 = fract(p3_in * 0.1031);
  p3 += dot(p3, p3.zyx + 31.32);
  return fract((p3.x + p3.y) * p3.z);
}

// Interleaved gradient noise for banding-free volumetric dithering
fn ign_dither(pixel: vec2f, frame_idx: f32) -> f32 {
  let p = pixel + vec2f(frame_idx * 5.588238, frame_idx * 3.141592);
  return fract(52.9829189 * fract(dot(p, vec2f(0.06711056, 0.00583715))));
}

fn rot2(p: vec2f, a: f32) -> vec2f {
  let c = cos(a);
  let s = sin(a);
  return vec2f(c * p.x - s * p.y, s * p.x + c * p.y);
}

fn hsl_to_rgb(h: f32, s: f32, l: f32) -> vec3f {
  let c = (1.0 - abs(2.0 * l - 1.0)) * s;
  let hp = fract(h) * 6.0;
  let x = c * (1.0 - abs(hp % 2.0 - 1.0));
  var rgb = vec3f(0.0);
  if (hp < 1.0) {
    rgb = vec3f(c, x, 0.0);
  } else if (hp < 2.0) {
    rgb = vec3f(x, c, 0.0);
  } else if (hp < 3.0) {
    rgb = vec3f(0.0, c, x);
  } else if (hp < 4.0) {
    rgb = vec3f(0.0, x, c);
  } else if (hp < 5.0) {
    rgb = vec3f(x, 0.0, c);
  } else {
    rgb = vec3f(c, 0.0, x);
  }
  return rgb + vec3f(l - 0.5 * c);
}

fn fresnel_schlick(cos_theta: f32, f0: f32) -> f32 {
  let m = clamp(1.0 - max(cos_theta, 0.0), 0.0, 1.0);
  let m2 = m * m;
  return f0 + (1.0 - f0) * (m2 * m2 * m);
}

// Artistic Henyey-Greenstein / Mie forward-scattering phase approximation
fn mie_phase(cos_theta: f32, g: f32) -> f32 {
  let g2 = g * g;
  let denom = max(1.0 + g2 - 2.0 * g * cos_theta, 0.08);
  return (1.0 - g2) / (4.0 * PI * pow(denom, 1.5));
}

// ACES-inspired filmic tonemap for HDR artistic glow
fn aces_tonemap(x: vec3f) -> vec3f {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3f(0.0), vec3f(1.0));
}

// Smooth trigonometric 3D curl-like vector field for silky particle motion
fn swirl_field(p: vec3f, t: f32) -> vec3f {
  let q = p * 0.012;
  let vx = sin(q.y * 1.7 + t * 0.9) * cos(q.z * 1.3 - t * 0.6);
  let vy = sin(q.z * 1.9 - t * 0.7) * cos(q.x * 1.5 + t * 0.8);
  let vz = sin(q.x * 1.6 + t * 0.5) * cos(q.y * 1.8 - t * 0.9);
  return vec3f(vx, vy, vz);
}

// Dielectric refraction / Total Internal Reflection (TIR) step for multi-bounce optics
struct DielectricStep {
  refracted: bool,
  entering: bool,
  dir: vec3f,
  fresnel: f32,
  face_normal: vec3f,
};

fn step_dielectric(rd: vec3f, outward_normal: vec3f, ior: f32) -> DielectricStep {
  let entering = dot(rd, outward_normal) < 0.0;
  let n = select(-outward_normal, outward_normal, entering);
  let eta = select(ior, 1.0 / ior, entering);
  let cos_i = clamp(dot(-rd, n), 0.0, 1.0);
  let r0 = (ior - 1.0) / (ior + 1.0);
  let fresnel = fresnel_schlick(cos_i, r0 * r0);
  let refr = refract(rd, n, eta);
  if (dot(refr, refr) < 0.0001) {
    // Total Internal Reflection (TIR)
    return DielectricStep(false, entering, reflect(rd, n), 1.0, n);
  }
  return DielectricStep(true, entering, normalize(refr), fresnel, n);
}
