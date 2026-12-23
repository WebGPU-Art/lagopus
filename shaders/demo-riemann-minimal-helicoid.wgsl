// Demo: 4D Bonnet Minimal-Surface Calyx & Venetian Filigree (Higher-Genus Minimal Geometry)
// Category: HIGHDIM (Bonnet Associate Minimal Surface Family + 4D Triply-Periodic Harmonic Lacework)
// Morphs smoothly along a 4D Bonnet-inspired harmonic phase between Schwarz-D, Gyroid, and Costa-Scherk
// minimal catenoid bridges, carved with dual-scale Venetian glass lacework and subsurface emerald-amber glow!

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
  let a = hash11(fi * 1.29) * TAU;
  let b = acos(clamp(hash11(fi * 2.47) * 2.0 - 1.0, -1.0, 1.0));
  let r = 75.0 + hash11(fi * 3.71) * 235.0;
  let p = vec3f(r * sin(b) * cos(a), r * cos(b), r * sin(b) * sin(a));
  particles_out[idx] = Particle(
    vec4f(p, hash11(fi * 5.21)),
    vec4f(0.0, 0.0, 0.0, 0.85 + hash11(fi * 6.63) * 1.5)
  );
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  let t = frame.time * 0.28 * p_speed();
  var p = pt.pos.xyz;
  let curl = swirl_field(p * 1.25, t) * 38.0;
  let orbit = normalize(cross(vec3f(0.0, 1.0, 0.2), p + vec3f(0.01))) * 22.0;
  p += (curl + orbit) * dt;
  if (length(p) > 340.0) {
    let fi = f32(idx) + fract(frame.time) * 31.0;
    let a = hash11(fi * 1.67) * TAU;
    let b = acos(clamp(hash11(fi * 2.83) * 2.0 - 1.0, -1.0, 1.0));
    let r = 80.0 + hash11(fi * 4.13) * 210.0;
    p = vec3f(r * sin(b) * cos(a), r * cos(b), r * sin(b) * sin(a));
  }
  pt.pos = vec4f(p, pt.pos.w);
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
  out.color = mix(vec3f(0.32, 0.96, 0.78), vec3f(1.0, 0.80, 0.42), pt.pos.w);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let r2 = dot(in.local_uv, in.local_uv);
  if (r2 > 1.0) { discard; }
  let a = exp(-r2 * 4.2) * 0.48;
  return vec4f(in.color * a, a);
}

// 4D Bonnet-associate minimal surface field: smoothly interpolates Gyroid (sin*cos) and Schwarz-D (sin*sin*sin + cos*cos*cos)
// modulated by Costa-like catenoidal radial necks!
fn bonnet_minimal_field(p: vec3f, beta: f32) -> vec2f {
  let q = p * (1.85 * p_genus());
  // Gyroid conjugate pair: G (beta = 0) <-> Schwarz-Diamond D (beta = PI/2) — true associate TPMS pair!
  let g_term = dot(sin(q), cos(q.yzx));
  let d_term = sin(q.x) * sin(q.y) * sin(q.z) + cos(q.x) * cos(q.y) * cos(q.z);
  let tpms = cos(beta) * g_term + sin(beta) * d_term;

  // Higher-harmonic secondary Venetian filigree wave
  let q2 = q * 2.4;
  let fil = dot(sin(q2), cos(q2.zxy));
  return vec2f(tpms, fil);
}

fn map_riemann_calyx(p_in: vec3f, t: f32) -> vec3f {
  var p = p_in;
  let rxz = rot2(p.xz, t * 0.15);
  p = vec3f(rxz.x, p.y, rxz.y);
  let rxy = rot2(p.xy, sin(t * 0.12) * 0.28);
  p = vec3f(rxy.x, rxy.y, p.z);

  let rad = length(p);
  if (rad > 2.55) {
    return vec3f(rad - 2.30, 0.0, 0.0);
  }

  // Spherical inversion / conformal calyx bloom warp near the core
  let warp = 1.0 + 0.42 / (0.35 + rad * rad);
  let pw = p * warp;

  let beta = t * 0.32 * p_bonnet();
  let f = bonnet_minimal_field(pw, beta);
  let scale_grad = 1.85 * p_genus() * warp * 1.45;

  // Thin minimal-surface sheet
  let sheet = (abs(f.x) - 0.095) / scale_grad;
  // Perforate sheet with delicate Venetian filigree pores while keeping golden structural ribs intact!
  let pore = (0.38 - abs(f.y)) / (scale_grad * 2.2);
  let lace_sheet = max(sheet, pore);

  // Raised golden border ribs around every filigree pore
  let rib_ring = (length(vec2f(f.x, abs(f.y) - 0.38)) - 0.11) / (scale_grad * 1.5);

  // Sculpted lotus/calyx outer envelope
  let petal_ang = atan2(p.z, p.x);
  let calyx_env = rad - (1.98 + 0.16 * cos(petal_ang * 6.0) * (1.0 - abs(p.y) * 0.4));

  let is_rib = select(0.0, 1.0, rib_ring < lace_sheet);
  let d = max(min(lace_sheet, rib_ring), calyx_env);
  return vec3f(d, is_rib, f.y);
}

fn calc_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.0024, -0.0024);
  return normalize(
    e.xyy * map_riemann_calyx(p + e.xyy, t).x +
    e.yyx * map_riemann_calyx(p + e.yyx, t).x +
    e.yxy * map_riemann_calyx(p + e.yxy, t).x +
    e.xxx * map_riemann_calyx(p + e.xxx, t).x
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

  let ro = ray.origin * 0.0056;
  let rd = ray.dir;

  var dist = 0.15;
  var hit = false;
  var h = vec3f(0.0);
  var glow = vec3f(0.0);
  var steps = 0;

  for (var i = 0; i < 108; i++) {
    steps = i;
    let p = ro + rd * dist;
    let res = map_riemann_calyx(p, t);
    let g = exp(-abs(res.x) * 28.0) * 0.0085;
    glow += mix(vec3f(0.18, 0.88, 0.72), vec3f(1.0, 0.76, 0.36), res.y) * g;
    if (res.x < 0.0015) {
      hit = true;
      h = res;
      break;
    }
    if (dist > 10.5) { break; }
    dist += max(res.x * 0.68, 0.0025);
  }

  let bg = mix(vec3f(0.008, 0.016, 0.024), vec3f(0.018, 0.038, 0.052), clamp(rd.y * 0.5 + 0.5, 0.0, 1.0));
  var col = bg + glow * p_glow();

  if (hit) {
    let p = ro + rd * dist;
    let n = calc_normal(p, t);
    let l1 = normalize(vec3f(0.50, 0.84, 0.44));
    let l2 = normalize(vec3f(-0.55, -0.30, 0.75));
    let diff = max(dot(n, l1), 0.0) * 0.90 + max(dot(n, l2), 0.0) * 0.38;
    let sss = pow(max(dot(-n, l1), 0.0), 1.7) * 0.48;
    let spec = pow(max(dot(reflect(-l1, n), -rd), 0.0), 46.0);
    let fres = pow(1.0 - max(dot(n, -rd), 0.0), 2.8);
    let ao = exp(-f32(steps) * 0.018);

    // Translucent imperial emerald-jade glass body + gilded champagne filigree rim inlays
    let jade = mix(vec3f(0.10, 0.56, 0.52), vec3f(0.32, 0.84, 0.76), clamp(sss + 0.3, 0.0, 1.0));
    let gold = vec3f(0.96, 0.76, 0.38);
    let albedo = mix(jade, gold, h.y);
    let irid = hsl_to_rgb(fract(0.45 + fres * 0.55 + h.z * 0.15), 0.82, 0.64) * p_iridescence() * 0.55;

    let lit = albedo * (0.25 + diff + sss * (1.0 - h.y * 0.6)) * ao
      + irid * fres
      + vec3f(1.0, 0.97, 0.88) * (spec * 1.05 + fres * 0.35);
    col = mix(bg, lit, exp(-dist * 0.055)) + glow * p_glow() * 0.75;
  }

  return vec4f(max(col + particles, vec3f(0.0)), 1.0);
}
