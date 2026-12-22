// Demo: 4D Quaternion Julia Set (Hypercomplex Raymarched Fractal)
// Category: HYPER4D (4D Hypercomplex Fractal)
// Analytical distance-estimated q_{n+1} = q_n^2 + c with porcelain/obsidian & molten-gold orbit traps.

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
  let th = hash11(fi * 1.41) * TAU;
  let ph = acos(clamp(hash11(fi * 2.53) * 2.0 - 1.0, -1.0, 1.0));
  let r = 135.0 + hash11(fi * 3.71) * 165.0;
  let p = vec3f(r * sin(ph) * cos(th), r * cos(ph), r * sin(ph) * sin(th));
  particles_out[idx] = Particle(vec4f(p, hash11(fi * 5.17)), vec4f(0.0, 0.0, 0.0, 1.0 + hash11(fi * 6.89) * 1.8));
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  let t = frame.time * 0.4 * p_speed();
  var p = pt.pos.xyz;
  let r_xz = rot2(p.xz, dt * 0.16);
  p = vec3f(r_xz.x, p.y, r_xz.y) + swirl_field(p * 0.65, t) * (16.0 * dt);
  if (length(p) > 320.0 || length(p) < 110.0) {
    p = normalize(p + vec3f(0.01)) * 185.0;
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
  let corners = array<vec2f, 6>(
    vec2f(-1.0, -1.0), vec2f(1.0, -1.0), vec2f(-1.0, 1.0),
    vec2f(-1.0, 1.0), vec2f(1.0, -1.0), vec2f(1.0, 1.0)
  );
  let c = corners[vid % 6u];
  let dist = max(proj.r + frame.cone_back_scale, 0.25);
  let sz = (0.0036 * pt.vel.w) / dist;
  out.position = vec4f(proj.ndc.xy + vec2f(c.x * sz * frame.viewport_ratio, c.y * sz), proj.ndc.z, 1.0);
  out.local_uv = c;
  out.color = mix(vec3f(0.95, 0.72, 0.32), vec3f(0.45, 0.78, 1.0), pt.pos.w) * 0.52;
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) { discard; }
  let g = exp(-d2 * 4.8);
  return vec4f(in.color * g, g * 0.45);
}

fn q_sq(q: vec4f) -> vec4f {
  return vec4f(
    q.x * q.x - dot(q.yzw, q.yzw),
    2.0 * q.x * q.yzw
  );
}

fn q_mul(a: vec4f, b: vec4f) -> vec4f {
  return vec4f(
    a.x * b.x - dot(a.yzw, b.yzw),
    a.x * b.yzw + b.x * a.yzw + cross(a.yzw, b.yzw)
  );
}

struct QJHit {
  dist: f32,
  trap_r: f32,
  trap_y: f32,
};

fn qjulia_de(p_world: vec3f) -> QJHit {
  let scale_w = 162.0;
  let t = frame.time * 0.28 * p_speed();
  var q3 = p_world / scale_w;
  let r_xz = rot2(q3.xz, t * 0.45);
  q3 = vec3f(r_xz.x, q3.y, r_xz.y);
  let r_xy = rot2(q3.xy, t * 0.22);
  q3 = vec3f(r_xy.x, r_xy.y, q3.z);

  let bound = length(q3) - 1.65;
  if (bound > 0.35) {
    return QJHit(bound * scale_w, 1.0, 0.5);
  }

  let morph = p_morph();
  let c = vec4f(
    -0.42 + 0.16 * cos(t * 0.72) * morph,
     0.58 + 0.14 * sin(t * 0.61) * morph,
     0.18 * sin(t * 0.53) * morph,
    -0.22 + 0.12 * cos(t * 0.89) * morph
  );

  var z = vec4f(q3, p_slice_w() * 0.45);
  var dz = vec4f(1.0, 0.0, 0.0, 0.0);
  var trap_r: f32 = 1e5;
  var trap_y: f32 = 1e5;

  for (var i = 0u; i < 11u; i++) {
    dz = 2.0 * q_mul(z, dz);
    z = q_sq(z) + c;
    let m2 = dot(z, z);
    trap_r = min(trap_r, m2);
    trap_y = min(trap_y, abs(z.y) + abs(z.w));
    if (m2 > 16.0) { break; }
  }

  let r = sqrt(max(dot(z, z), 1e-6));
  let dr = max(length(dz), 1e-4);
  let de = 0.5 * r * log(max(r, 1.0001)) / dr;
  return QJHit(de * scale_w, clamp(trap_r, 0.0, 1.5), clamp(trap_y, 0.0, 1.5));
}

fn qjulia_normal(p: vec3f) -> vec3f {
  let e = vec2f(0.55, -0.55);
  return normalize(
    e.xyy * qjulia_de(p + e.xyy).dist +
    e.yyx * qjulia_de(p + e.yyx).dist +
    e.yxy * qjulia_de(p + e.yxy).dist +
    e.xxx * qjulia_de(p + e.xxx).dist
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
  let bg = mix(vec3f(0.018, 0.014, 0.024), vec3f(0.048, 0.036, 0.064), up);
  let particles = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;

  var t: f32 = 30.0;
  var hit = false;
  var last = QJHit(999.0, 1.0, 0.5);
  var glow: f32 = 0.0;

  for (var s = 0u; s < 96u; s++) {
    let p = ray.origin + ray.dir * t;
    last = qjulia_de(p);
    glow += exp(-abs(last.dist) * 0.08) * 0.011;
    if (last.dist < 0.35) {
      hit = true;
      break;
    }
    t += clamp(last.dist * 0.85, 0.4, 38.0);
    if (t > 1650.0) { break; }
  }

  var col = bg + vec3f(0.85, 0.56, 0.28) * glow * 0.42;
  if (hit) {
    let p = ray.origin + ray.dir * t;
    let n = qjulia_normal(p);
    let v = -ray.dir;
    let l1 = normalize(vec3f(0.60, 0.78, 0.48));
    let l2 = normalize(vec3f(-0.75, -0.20, 0.62));

    let diff1 = max(dot(n, l1), 0.0);
    let diff2 = max(dot(n, l2), 0.0);
    let spec1 = pow(max(dot(n, normalize(l1 + v)), 0.0), 72.0);
    let fres = fresnel_schlick(max(dot(n, v), 0.0), 0.14);

    let ao = clamp(
      0.34 + 0.36 * (qjulia_de(p + n * 4.5).dist / 4.5)
           + 0.30 * (qjulia_de(p + n * 12.0).dist / 12.0),
      0.16, 1.0
    );

    // Sculptural obsidian-slate + ivory porcelain + molten gold veins
    let obsidian = vec3f(0.11, 0.13, 0.22);
    let ivory = vec3f(0.92, 0.89, 0.86);
    let gold = vec3f(0.96, 0.68, 0.28);
    let crimson = vec3f(0.76, 0.24, 0.36);

    let vein = smoothstep(0.08, 0.42, last.trap_y);
    let core = smoothstep(0.12, 0.85, last.trap_r);
    let base = mix(mix(gold, crimson, 1.0 - vein), mix(obsidian, ivory, core), 0.68);

    let lit = base * (0.20 + 0.86 * diff1 + 0.34 * diff2) * ao
            + vec3f(1.0, 0.92, 0.76) * spec1 * (0.90 * p_gloss())
            + mix(vec3f(0.98, 0.76, 0.40), vec3f(0.55, 0.82, 1.0), core) * fres * 0.72;
    let fog = exp(-max(t - 420.0, 0.0) * 0.00085);
    col = mix(bg, lit, fog);
  }

  col += particles * 0.72;
  return vec4f(aces_tonemap(col), 1.0);
}
