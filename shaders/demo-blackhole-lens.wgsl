// Demo: General-Relativity Gravitational Lensing Black Hole (relativity-theory-visual inspired)
// Category: RELATIV (General Relativity)
// Curved Schwarzschild geodesic ray integration, relativistic Doppler-beamed accretion disk, photon ring & lensed starfield.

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
  let a = hash11(fi * 1.19) * TAU;
  let r = 108.0 + pow(hash11(fi * 2.71), 1.35) * 235.0;
  let y = (hash11(fi * 3.89) - 0.5) * (8.0 + (r - 105.0) * 0.06);
  let p = vec3f(r * cos(a), y, r * sin(a));
  particles_out[idx] = Particle(vec4f(p, hash11(fi * 5.03)), vec4f(r, a, y, 0.9 + hash11(fi * 6.41) * 1.6));
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  let r = max(pt.vel.x, 108.0);
  // Keplerian differential orbital angular velocity omega ~ r^(-3/2)
  let omega = 480.0 / pow(r, 1.38);
  let next_a = pt.vel.y + omega * dt;
  let y = pt.vel.z + sin(next_a * 3.0 + frame.time) * 0.25;
  let tilt = 0.24;
  let raw = vec3f(r * cos(next_a), y, r * sin(next_a));
  let tilted_yz = rot2(raw.yz, tilt);
  pt.pos = vec4f(raw.x, tilted_yz.x, tilted_yz.y, pt.pos.w);
  pt.vel = vec4f(r, next_a, pt.vel.z, pt.vel.w);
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

  let r_norm = clamp((pt.vel.x - 108.0) / 235.0, 0.0, 1.0);
  // Relativistic hot inner blue-white -> golden amber -> deep crimson outer sparks
  let inner = vec3f(0.76, 0.90, 1.0);
  let mid = vec3f(1.0, 0.68, 0.26);
  let outer = vec3f(0.75, 0.24, 0.14);
  let col = mix(mix(inner, mid, smoothstep(0.0, 0.45, r_norm)), outer, smoothstep(0.45, 1.0, r_norm));
  out.color = col * 0.42;
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) { discard; }
  let g = exp(-d2 * 4.8);
  return vec4f(in.color * g, g * 0.45);
}

// Procedural deep-space lensed starfield + milky-way nebula ribbon
fn starfield(dir: vec3f) -> vec3f {
  let u = atan2(dir.z, dir.x) / TAU + 0.5;
  let v = asin(clamp(dir.y, -1.0, 1.0)) / PI + 0.5;
  let band = exp(-pow(abs(dir.y * 0.85 + dir.x * 0.35 - 0.08) * 3.8, 2.0));
  let neb_n = 0.5 + 0.5 * sin(dir.x * 7.0 + dir.z * 5.0) * cos(dir.y * 9.0 - dir.x * 4.0);
  var col = vec3f(0.006, 0.008, 0.018)
          + vec3f(0.055, 0.085, 0.165) * band * (0.45 + 0.55 * neb_n)
          + vec3f(0.09, 0.045, 0.08) * band * (1.0 - neb_n) * 0.55;

  // Crisp multi-scale stars
  let g1 = floor(vec2f(u * 260.0, v * 130.0));
  let f1 = fract(vec2f(u * 260.0, v * 130.0)) - vec2f(0.5);
  let h1 = hash21(g1);
  if (h1 > 0.968) {
    let star = exp(-dot(f1, f1) * 44.0) * smoothstep(0.968, 1.0, h1) * 1.85;
    let tint = mix(vec3f(0.75, 0.88, 1.0), vec3f(1.0, 0.86, 0.65), hash21(g1 + vec2f(17.3, 9.1)));
    col += tint * star;
  }
  return col;
}

// Swirling turbulent accretion disk emission with relativistic Doppler beaming
fn sample_disk(p: vec3f, rd: vec3f, rs: f32, t: f32) -> vec3f {
  // Tilt accretion disk slightly so viewer sees dramatic Einstein-lensed upper & lower arches
  let tilt = -0.24;
  let q_yz = rot2(p.yz, tilt);
  let q = vec3f(p.x, q_yz.x, q_yz.y);

  let r = length(q.xz);
  let r_in = rs * 1.62;
  let r_out = rs * 5.4;
  if (r < r_in || r > r_out) { return vec3f(0.0); }

  let h_thick = 3.5 + (r - r_in) * 0.045;
  let vert = exp(-(q.y * q.y) / max(h_thick * h_thick, 1.0));
  if (vert < 0.02) { return vec3f(0.0); }

  let ang = atan2(q.z, q.x);
  let r_norm = clamp((r - r_in) / (r_out - r_in), 0.0, 1.0);
  // Spiral differential Keplerian shear bands
  let spiral1 = 0.5 + 0.5 * sin(ang * 3.0 - r * 0.055 + t * 2.2);
  let spiral2 = 0.5 + 0.5 * sin(ang * 7.0 - r * 0.115 + t * 3.4);
  let rings = 0.55 + 0.45 * sin(r * 0.14 - t * 1.4);
  let density = vert * smoothstep(0.0, 0.09, r_norm) * smoothstep(1.0, 0.12, r_norm)
              * (0.45 + 0.35 * spiral1 + 0.25 * spiral2) * rings;

  // Relativistic Doppler beaming: approaching side (tangent aligned with -rd) shifts hotter & brighter!
  let vel_dir = normalize(vec3f(-q.z, 0.0, q.x));
  let doppler = clamp(dot(vel_dir, -rd) * p_doppler(), -0.85, 0.85);
  let beam = pow(1.0 + doppler * 0.55, 2.2);

  let hot = vec3f(0.88, 0.95, 1.0);
  let gold = vec3f(1.0, 0.66, 0.24);
  let ember = vec3f(0.78, 0.18, 0.08);
  let temp_t = clamp(r_norm - doppler * 0.22, 0.0, 1.0);
  let col = mix(mix(hot, gold, smoothstep(0.0, 0.42, temp_t)), ember, smoothstep(0.42, 1.0, temp_t));
  return col * (density * beam * p_disk_glow() * 0.24);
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

  let rs = 62.0 * p_mass();
  let t_sec = frame.time * 0.65 * p_speed();
  var p = ray.origin;
  var rd = ray.dir;

  var accum = vec3f(0.0);
  var absorbed = false;
  var min_r: f32 = 1e6;

  // Geodesic ray integration: a = -1.5 * rs * h^2 * p / |p|^5 (exact null-geodesic Schwarzschild bending!)
  for (var s = 0u; s < 108u; s++) {
    let r = length(p);
    min_r = min(min_r, r);
    if (r < rs * 1.02) {
      absorbed = true;
      break;
    }
    if (r > 1900.0 && dot(p, rd) > 0.0) {
      break;
    }

    let step_len = clamp(r * 0.062, 2.2, 42.0);
    // Gravitational deflection toward the singularity
    let inv_r = 1.0 / max(r, 1.0);
    let h_vec = cross(p, rd);
    let h2 = dot(h_vec, h_vec);
    let accel = -1.5 * rs * h2 * p * (inv_r * inv_r * inv_r * inv_r * inv_r);
    rd = normalize(rd + accel * step_len);
    p += rd * step_len;

    accum += sample_disk(p, rd, rs, t_sec) * (step_len * 0.065);
  }

  // Razor-thin luminous photon sphere ring right around r = 1.5 * rs
  let photon_ring = exp(-abs(min_r - rs * 1.52) * 0.22) * vec3f(1.0, 0.84, 0.54) * 0.55;
  var col = accum + photon_ring;
  if (!absorbed) {
    col += starfield(rd);
  }
  col += particles * 0.65;
  return vec4f(aces_tonemap(col), 1.0);
}
