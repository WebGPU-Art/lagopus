// Demo: 4D Clifford Flat Torus Foliation & Loxodromic Lacework (S^3 -> R^3 Stereographic Inversion)
// Category: HIGHDIM (4D Clifford Tori + Villarceau Loxodrome Filigree on 3-Sphere S^3)
// Nested 4D Clifford tori turning continuously inside-out under 4D double-isoclinic Clifford flow,
// sculpted into museum-grade perforated rose-gold & opalescent porcelain lacework!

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
  let u = hash11(fi * 1.23) * TAU;
  let v = hash11(fi * 2.51) * TAU;
  let eta = 0.25 + hash11(fi * 3.73) * 1.08;
  let q4 = vec4f(cos(u) * cos(eta), sin(u) * cos(eta), cos(v) * sin(eta), sin(v) * sin(eta));
  let p3 = (q4.xyz / max(1.22 - q4.w, 0.24)) * 165.0;
  particles_out[idx] = Particle(
    vec4f(p3, hash11(fi * 5.19)),
    vec4f(u, v, eta, 0.9 + hash11(fi * 6.67) * 1.5)
  );
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  // Move particles along (3, 5) Villarceau loxodromic geodesics on their 4D Clifford torus!
  let u = pt.vel.x + dt * 0.42 * p_rot4d();
  let v = pt.vel.y + dt * 0.26 * p_rot4d();
  let eta = pt.vel.z;
  var q4 = vec4f(cos(u) * cos(eta), sin(u) * cos(eta), cos(v) * sin(eta), sin(v) * sin(eta));
  let rot_xw = rot2(vec2f(q4.x, q4.w), frame.time * 0.18 * p_speed() * p_rot4d());
  q4 = vec4f(rot_xw.x, q4.y, q4.z, rot_xw.y);
  let p3 = (q4.xyz / max(1.24 - q4.w, 0.25)) * 170.0;
  pt.pos = vec4f(p3, pt.pos.w);
  pt.vel = vec4f(u, v, eta, pt.vel.w);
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
  out.color = hsl_to_rgb(fract(pt.vel.z * 0.55 + 0.52), 0.85, 0.68);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.3) * 0.48;
  return vec4f(in.color * a, a);
}

// Returns vec3f(dist, shell_eta, rib_mask)
fn map_clifford(p_in: vec3f, t: f32) -> vec3f {
  var p = p_in;
  let rxz = rot2(p.xz, t * 0.14);
  p = vec3f(rxz.x, p.y, rxz.y);

  let r2 = dot(p, p);
  if (r2 > 12.5) {
    return vec3f(sqrt(r2) - 3.1, 0.0, 0.0);
  }

  // Inverse stereographic lift R^3 -> S^3
  let inv_d = 1.0 / (1.0 + r2);
  var q = vec4f(2.0 * p * inv_d, (r2 - 1.0) * inv_d);

  // 4D inversion-rotation turning nested Clifford tori inside out!
  let a1 = t * 0.24 * p_rot4d();
  let a2 = t * 0.17 * p_rot4d();
  let rxw = rot2(vec2f(q.x, q.w), a1);
  let ryw = rot2(vec2f(rxw.y, q.y), a2);
  q = vec4f(rxw.x, ryw.y, q.z, ryw.x);

  // Hopf toroidal coordinates on S^3: eta in [0, PI/2], theta1, theta2 in [-PI, PI]
  let r_xy = length(q.xy);
  let r_zw = length(q.zw);
  let eta = atan2(r_zw, max(r_xy, 1e-5));
  let th1 = atan2(q.y, q.x);
  let th2 = atan2(q.w, q.z);

  // Nested Clifford torus shells spaced across eta in [0.22, 1.35]
  let n_shells = round(clamp(p_shells(), 2.0, 5.0)) * 2.0;
  let shell_wave = cos(eta * n_shells * 2.0);
  let conf = 0.5 * (1.0 + r2);
  let shell_d = (abs(shell_wave) - 0.20) / (n_shells * 2.0) * conf;

  // Loxodromic Villarceau filigree lacework perforated into every torus shell!
  let lox1 = sin(5.0 * th1 + 3.0 * th2 + t * 0.35);
  let lox2 = sin(3.0 * th1 - 5.0 * th2 - t * 0.28);
  let lace = abs(lox1 * lox2);
  let pore = (0.34 * p_filigree() - lace) * 0.085 * clamp(conf, 0.45, 2.4);

  // Cutaway viewing window so the nested inner shells are richly visible!
  let window_cut = (sin(th1 + t * 0.15) - 0.58) * 0.22 * conf;

  let bound = sqrt(r2) - 2.85;
  let d = max(max(shell_d, max(pore, window_cut)), bound);
  let rib = smoothstep(0.32, 0.48, lace);
  return vec3f(d, eta / (PI * 0.5), rib);
}

fn calc_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.0024, -0.0024);
  return normalize(
    e.xyy * map_clifford(p + e.xyy, t).x +
    e.yyx * map_clifford(p + e.yyx, t).x +
    e.yxy * map_clifford(p + e.yxy, t).x +
    e.xxx * map_clifford(p + e.xxx, t).x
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

  let ro = ray.origin * 0.0052;
  let rd = ray.dir;

  var dist = 0.12;
  var hit = false;
  var h = vec3f(0.0);
  var glow = vec3f(0.0);
  var steps = 0;

  for (var i = 0; i < 108; i++) {
    steps = i;
    let p = ro + rd * dist;
    let res = map_clifford(p, t);
    let g = exp(-abs(res.x) * 26.0) * 0.009;
    glow += hsl_to_rgb(fract(0.55 + res.y * 0.5), 0.85, 0.62) * g;
    if (res.x < 0.0015) {
      hit = true;
      h = res;
      break;
    }
    if (dist > 10.5) { break; }
    dist += max(res.x * 0.66, 0.0025);
  }

  let bg = mix(vec3f(0.010, 0.012, 0.028), vec3f(0.024, 0.028, 0.058), clamp(rd.y * 0.5 + 0.5, 0.0, 1.0));
  var col = bg + glow * p_glow();

  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t);
    let l1 = normalize(vec3f(0.55, 0.82, 0.42));
    let l2 = normalize(vec3f(-0.6, -0.2, 0.75));
    let diff = max(dot(n, l1), 0.0) * 0.92 + max(dot(n, l2), 0.0) * 0.38;
    let sss = pow(max(dot(-n, l1), 0.0), 1.8) * 0.35;
    let spec = pow(max(dot(reflect(-l1, n), -rd), 0.0), 42.0);
    let fres = pow(1.0 - max(dot(n, -rd), 0.0), 2.8);
    let ao = exp(-f32(steps) * 0.018);

    // Nested shells transition from deep sapphire-teal (outer) -> ivory porcelain -> champagne rose-gold (core)
    let shell_col = hsl_to_rgb(fract(0.52 + h.y * 0.48), 0.68, 0.60);
    let gold_trim = vec3f(0.96, 0.76, 0.44);
    let albedo = mix(gold_trim, shell_col, h.z);
    let irid = hsl_to_rgb(fract(h.y + fres * 0.5 + 0.1), 0.85, 0.65);

    let lit = albedo * (0.26 + diff + sss) * ao + irid * fres * 0.65 + vec3f(1.0, 0.96, 0.88) * spec * 0.95;
    col = mix(bg, lit, exp(-dist * 0.055)) + glow * p_glow() * 0.72;
  }

  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
