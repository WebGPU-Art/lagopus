// Demo: 3D Kleinian Group Limit Set (Jos Leys / Knighty Sphere-Inversion Architecture)
// Category: KLEIN (Kleinian / Mobius Group)
// Infinite nested hyperbolic domes & kissing arches with gilded-alabaster + cobalt iridescence.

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
  let th = hash11(fi * 1.17) * TAU;
  let ph = acos(clamp(hash11(fi * 2.31) * 2.0 - 1.0, -1.0, 1.0));
  let r = 110.0 + hash11(fi * 3.73) * 190.0;
  let p = vec3f(r * sin(ph) * cos(th), r * cos(ph) * 0.72, r * sin(ph) * sin(th));
  let v = vec3f(-sin(th), (hash11(fi * 4.91) - 0.5) * 0.35, cos(th)) * (14.0 + hash11(fi * 6.13) * 20.0);
  particles_out[idx] = Particle(vec4f(p, hash11(fi * 5.29)), vec4f(v, 1.2 + hash11(fi * 7.41) * 2.2));
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  let t = frame.time * 0.45 * p_speed();
  let p = pt.pos.xyz;
  let swirl = swirl_field(p * 0.7, t) * 26.0;
  let orbit = normalize(vec3f(-p.z, sin(t + pt.pos.w * TAU) * 18.0, p.x) + vec3f(0.001)) * 22.0;
  var next_p = p + (orbit + swirl) * dt;
  if (length(next_p) > 310.0 || length(next_p) < 75.0) {
    let fi = f32(idx) + fract(frame.time) * 17.0;
    let th = hash11(fi * 1.71) * TAU;
    let r = 135.0 + hash11(fi * 2.93) * 145.0;
    next_p = vec3f(r * cos(th), (hash11(fi * 3.37) - 0.5) * 180.0, r * sin(th));
  }
  pt.pos = vec4f(next_p, pt.pos.w);
  pt.vel = vec4f(orbit + swirl, pt.vel.w);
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
  let corners = array<vec2f, 6>(
    vec2f(-1.0, -1.0), vec2f(1.0, -1.0), vec2f(-1.0, 1.0),
    vec2f(-1.0, 1.0), vec2f(1.0, -1.0), vec2f(1.0, 1.0)
  );
  let c = corners[vid % 6u];
  let dist = max(proj.r + frame.cone_back_scale, 0.35);
  let sz = (0.0019 * pt.vel.w) / dist;
  out.position = vec4f(proj.ndc.xy + vec2f(c.x * sz * frame.viewport_ratio, c.y * sz), proj.ndc.z, 1.0);
  out.local_uv = c;
  let hue = fract(0.56 + pt.pos.w * 0.28 + sin(frame.time * 0.2 + pt.pos.w * 5.0) * 0.06);
  out.color = hsl_to_rgb(hue, 0.78, 0.60) * 0.14;
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) { discard; }
  let g = exp(-d2 * 4.5);
  return vec4f(in.color * g, g * 0.45);
}

// 3D Kleinian Group Distance Estimator (Jos Leys / Knighty)
struct KleinHit {
  dist: f32,
  trap: f32,
  iter: f32,
};

fn kleinian_de(p_world: vec3f) -> KleinHit {
  let scale_world = 148.0;
  let t = frame.time * 0.16 * p_speed();
  var q = p_world / scale_world;
  let r_xz = rot2(q.xz, t * 0.55);
  q = vec3f(r_xz.x, q.y, r_xz.y);
  let r_xy = rot2(q.xy, sin(t * 0.35) * 0.22);
  q = vec3f(r_xy.x, r_xy.y, q.z);

  // Bounding sphere to frame the Kleinian jewel cleanly in space
  let bound = length(q) - 1.52;
  if (bound > 0.35) {
    return KleinHit(bound * scale_world, 1.0, 0.0);
  }

  let box_x = p_box_size();
  let box_z = box_x * 0.96;
  let klein_r = p_klein_r() + 0.04 * sin(t * 0.9);
  let klein_i = p_klein_i() + 0.03 * cos(t * 0.7);
  let a = klein_r;
  let b = klein_i;
  let f = sign(b);

  var p = q + vec3f(0.0, 0.92, 0.0);
  var dr: f32 = 1.0;
  var trap: f32 = 1e5;
  var hit_iter: f32 = 0.0;

  for (var i = 0u; i < 10u; i++) {
    p.x = p.x + b / max(a, 0.2) * p.y;
    p.x = p.x - 2.0 * box_x * floor((p.x + box_x) / (2.0 * box_x));
    p.z = p.z - 2.0 * box_z * floor((p.z + box_z) / (2.0 * box_z));
    p.x = p.x - b / max(a, 0.2) * p.y;

    // Mobius inversion across the isometric Kleinian sphere
    let k_cut = 2.0 * a - 1.95 / max(a, 0.3) * (p.x * p.x + p.z * p.z) - 0.15;
    if (p.y >= a * 0.5 + f * (2.0 * a - 1.95) / 4.0 * sign(p.x + b * 0.5) * (1.0 - exp(-(7.2 - (1.95 - a) * 15.0) * abs(p.x + b * 0.5)))) {
      p = vec3f(-b, a, 0.0) - p;
    }

    let r2 = max(dot(p, p), 1e-4);
    let inv = 1.0 / r2;
    p = p * inv;
    dr = dr * inv;
    trap = min(trap, r2);
    hit_iter = f32(i);
    if (k_cut < -4.0) { break; }
  }

  let y_plane = min(p.y, a - p.y);
  let de = max(bound, (y_plane / max(dr, 1.0)) * 0.65);
  return KleinHit(de * scale_world, clamp(trap, 0.0, 2.0), hit_iter / 10.0);
}

fn kleinian_normal(p: vec3f) -> vec3f {
  let e = vec2f(0.65, -0.65);
  return normalize(
    e.xyy * kleinian_de(p + e.xyy).dist +
    e.yyx * kleinian_de(p + e.yyx).dist +
    e.yxy * kleinian_de(p + e.yxy).dist +
    e.xxx * kleinian_de(p + e.xxx).dist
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
  let up = clamp(ray.dir.y * 0.5 + 0.5, 0.0, 1.0);
  let bg = mix(vec3f(0.015, 0.022, 0.048), vec3f(0.055, 0.075, 0.135), up);
  let particles = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;

  var t: f32 = 40.0;
  var hit = false;
  var last = KleinHit(999.0, 1.0, 0.0);
  var glow: f32 = 0.0;

  for (var s = 0u; s < 96u; s++) {
    let p = ray.origin + ray.dir * t;
    last = kleinian_de(p);
    glow += exp(-abs(last.dist) * 0.08) * 0.012;
    if (last.dist < 0.45) {
      hit = true;
      break;
    }
    t += clamp(last.dist * 0.85, 0.5, 42.0);
    if (t > 1650.0) { break; }
  }

  var col = bg + vec3f(0.18, 0.45, 0.72) * glow * 0.55;
  if (hit) {
    let p = ray.origin + ray.dir * t;
    let n = kleinian_normal(p);
    let v = -ray.dir;
    let l1 = normalize(vec3f(0.62, 0.76, 0.48));
    let l2 = normalize(vec3f(-0.75, -0.25, 0.58));

    let diff1 = max(dot(n, l1), 0.0);
    let diff2 = max(dot(n, l2), 0.0);
    let h1 = normalize(l1 + v);
    let spec = pow(max(dot(n, h1), 0.0), 48.0);
    let fres = fresnel_schlick(max(dot(n, v), 0.0), 0.08);

    // Soft 3-tap AO
    let ao = clamp(
      0.35 + 0.25 * (kleinian_de(p + n * 4.5).dist / 4.5)
           + 0.25 * (kleinian_de(p + n * 12.0).dist / 12.0)
           + 0.15 * (kleinian_de(p + n * 24.0).dist / 24.0),
      0.18, 1.0
    );

    // Pearlescent porcelain + cobalt-sapphire + warm antique gold orbit-trap coloring
    let trap_t = clamp(last.trap * 1.15, 0.0, 1.0);
    let pal_shift = p_color_shift();
    let alabaster = vec3f(0.86, 0.89, 0.94);
    let sapphire = hsl_to_rgb(fract(0.60 + pal_shift), 0.68, 0.42);
    let gold = hsl_to_rgb(fract(0.11 + pal_shift * 0.5), 0.76, 0.56);
    let base = mix(mix(sapphire, gold, smoothstep(0.18, 0.65, trap_t)), alabaster, smoothstep(0.55, 0.95, trap_t));

    let lit = base * (0.22 + 0.85 * diff1 + 0.35 * diff2) * ao
            + vec3f(1.0, 0.92, 0.78) * spec * 0.65
            + mix(vec3f(0.32, 0.72, 1.0), vec3f(1.0, 0.78, 0.42), trap_t) * fres * 0.65;
    let fog = exp(-max(t - 420.0, 0.0) * 0.00085);
    col = mix(bg, lit, fog);
  }

  col += particles * select(0.52, 0.08, hit);
  return vec4f(aces_tonemap(col), 1.0);
}
