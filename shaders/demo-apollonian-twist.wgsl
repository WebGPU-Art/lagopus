// Demo: 3D Twisted Apollonian Sphere Packing (explain-apollonian-twist inspired)
// Category: PACKING (Apollonian Sphere Packing)
// Helically twisted infinite kissing-sphere foam with thin-film mother-of-pearl iridescence.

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
  let a = hash11(fi * 1.31) * TAU;
  let y = (hash11(fi * 2.17) - 0.5) * 360.0;
  let r = 85.0 + hash11(fi * 3.43) * 165.0;
  particles_out[idx] = Particle(
    vec4f(r * cos(a), y, r * sin(a), hash11(fi * 4.79)),
    vec4f(-sin(a) * 18.0, 8.0, cos(a) * 18.0, 1.0 + hash11(fi * 6.23) * 1.8)
  );
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  let t = frame.time * 0.5 * p_speed();
  let p = pt.pos.xyz;
  let twist_v = vec3f(-p.z, 26.0 * sin(t + p.y * 0.015), p.x) * 0.16;
  var next_p = p + (twist_v + swirl_field(p, t) * 20.0) * dt;
  if (abs(next_p.y) > 260.0 || length(next_p.xz) > 290.0) {
    let fi = f32(idx) + fract(frame.time) * 13.0;
    let a = hash11(fi * 1.91) * TAU;
    let r = 100.0 + hash11(fi * 2.63) * 150.0;
    next_p = vec3f(r * cos(a), -220.0 + hash11(fi * 3.19) * 440.0, r * sin(a));
  }
  pt.pos = vec4f(next_p, pt.pos.w);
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
  let dist = max(proj.r + frame.cone_back_scale, 0.25);
  let sz = (0.0038 * pt.vel.w) / dist;
  out.position = vec4f(proj.ndc.xy + vec2f(c.x * sz * frame.viewport_ratio, c.y * sz), proj.ndc.z, 1.0);
  out.local_uv = c;
  out.color = hsl_to_rgb(fract(0.84 + pt.pos.w * 0.28), 0.72, 0.64) * 0.58;
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) { discard; }
  let g = exp(-d2 * 4.8);
  return vec4f(in.color * g, g * 0.45);
}

struct ApolHit {
  dist: f32,
  trap: f32,
};

fn apollonian_de(p_world: vec3f) -> ApolHit {
  let scale_w = 155.0;
  let t = frame.time * 0.22 * p_speed();
  var q = p_world / scale_w;

  // Global gentle rotation + helical twist along Y axis
  let r0 = rot2(q.xz, t * 0.42 + q.y * p_twist());
  q = vec3f(r0.x, q.y, r0.y);

  let bound = length(q) - 1.56;
  if (bound > 0.35) {
    return ApolHit(bound * scale_w, 1.0);
  }

  var p = q * 1.12;
  var s: f32 = 1.0;
  var trap: f32 = 1e5;
  let fold_scale = p_fold_scale();

  for (var i = 0u; i < 8u; i++) {
    p = -1.0 + 2.0 * fract(0.5 * p + 0.5);
    let r2 = max(dot(p, p), 1e-4);
    let k = fold_scale / r2;
    p *= k;
    s *= k;
    trap = min(trap, r2);
  }

  let raw_d = 0.26 * abs(p.y) / max(s, 1.0);
  let carved = max(bound, raw_d - p_thickness() * 0.012);
  return ApolHit(carved * scale_w, clamp(trap, 0.0, 1.5));
}

fn apollonian_normal(p: vec3f) -> vec3f {
  let e = vec2f(0.6, -0.6);
  return normalize(
    e.xyy * apollonian_de(p + e.xyy).dist +
    e.yyx * apollonian_de(p + e.yyx).dist +
    e.yxy * apollonian_de(p + e.yxy).dist +
    e.xxx * apollonian_de(p + e.xxx).dist
  );
}

// Thin-film interference rainbow (mother-of-pearl / opal sheen)
fn thin_film(cos_theta: f32, thickness: f32) -> vec3f {
  let phase = thickness * (1.0 - 0.65 * cos_theta) * TAU;
  return 0.52 + 0.48 * cos(phase + vec3f(0.0, 2.094, 4.188));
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
  let bg = mix(vec3f(0.025, 0.014, 0.036), vec3f(0.065, 0.038, 0.092), up);
  let particles = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;

  var t: f32 = 35.0;
  var hit = false;
  var last = ApolHit(999.0, 1.0);
  var glow: f32 = 0.0;

  for (var s = 0u; s < 92u; s++) {
    let p = ray.origin + ray.dir * t;
    last = apollonian_de(p);
    glow += exp(-abs(last.dist) * 0.075) * 0.011;
    if (last.dist < 0.42) {
      hit = true;
      break;
    }
    t += clamp(last.dist * 0.78, 0.45, 36.0);
    if (t > 1650.0) { break; }
  }

  var col = bg + vec3f(0.68, 0.36, 0.82) * glow * 0.45;
  if (hit) {
    let p = ray.origin + ray.dir * t;
    let n = apollonian_normal(p);
    let v = -ray.dir;
    let l1 = normalize(vec3f(0.55, 0.78, 0.52));
    let l2 = normalize(vec3f(-0.72, -0.30, 0.62));

    let cos_nv = max(dot(n, v), 0.0);
    let fres = fresnel_schlick(cos_nv, 0.12);
    let diff1 = max(dot(n, l1), 0.0);
    let diff2 = max(dot(n, l2), 0.0);
    let spec = pow(max(dot(n, normalize(l1 + v)), 0.0), 64.0);

    let ao = clamp(
      0.32 + 0.38 * (apollonian_de(p + n * 5.0).dist / 5.0)
           + 0.30 * (apollonian_de(p + n * 14.0).dist / 14.0),
      0.16, 1.0
    );

    let film = thin_film(cos_nv, 1.35 + last.trap * 1.45 * p_iridescence());
    let pearl = mix(vec3f(0.18, 0.14, 0.28), vec3f(0.88, 0.78, 0.92), smoothstep(0.15, 0.85, last.trap));
    let base = mix(pearl, film, 0.48 * p_iridescence());

    let lit = base * (0.20 + 0.82 * diff1 + 0.36 * diff2) * ao
            + vec3f(1.0, 0.95, 0.90) * spec * 0.85
            + film * fres * 0.75;
    let fog = exp(-max(t - 420.0, 0.0) * 0.00085);
    col = mix(bg, lit, fog);
  }

  col += particles * 0.72;
  return vec4f(aces_tonemap(col), 1.0);
}
