// Demo: Quantum Hydrogen Atomic Orbitals (electron-cloud-visual inspired)
// Category: QUANTUM (Quantum Mechanics)
// 65,536 GPU Metropolis-sampled |psi_{n,l,m}(r, theta, phi)|^2 electron cloud morphing across 3d / 4f / 5g orbitals.

#import optics::frame
#import optics::params
#import optics::math
#import optics::sdf
#import optics::volume

struct Particle {
  pos: vec4f, // xyz: world pos, w: signed wavefunction amplitude
  vel: vec4f, // xyz: orbital drift, w: seed
};

@group(1) @binding(0) var<storage, read> particles_in: array<Particle>;
@group(1) @binding(1) var<storage, read_write> particles_out: array<Particle>;
@group(2) @binding(0) var scene_sampler: sampler;
@group(2) @binding(1) var scene_tex: texture_2d<f32>;

// Real hydrogenic orbital wavefunction psi(x,y,z) for 4 iconic high-angular-momentum states:
// 0: 3d_{z^2} (donut + dual polar lobes)
// 1: 4f_{z^3} (triple equatorial rings + polar spindles)
// 2: 4f_{xyz} (8-lobe cubic octupole)
// 3: 5g_{z^4} (complex multi-ring harmonic flower)
fn eval_psi(p_norm: vec3f, mode_f: f32) -> f32 {
  let r = max(length(p_norm), 0.001);
  let x = p_norm.x / r;
  let y = p_norm.y / r;
  let z = p_norm.z / r;
  let r2 = r * r;

  // Radial envelopes scaled so probability peaks sit nicely around r ~ 0.6..1.35
  let psi0 = r2 * exp(-r * 2.15) * (3.0 * y * y - 1.0);
  let psi1 = (r * r2) * exp(-r * 2.55) * y * (5.0 * y * y - 3.0);
  let psi2 = (r * r2) * exp(-r * 2.55) * (x * y * z) * 5.2;
  let psi3 = (r2 * r2) * exp(-r * 3.05) * (35.0 * y * y * y * y - 30.0 * y * y + 3.0) * 0.42
           + (r2 * r2) * exp(-r * 3.05) * (x * x - z * z) * (7.0 * y * y - 1.0) * 0.55;

  let m = clamp(mode_f, 0.0, 3.0);
  if (m < 1.0) {
    return mix(psi0, psi1, m);
  } else if (m < 2.0) {
    return mix(psi1, psi2, m - 1.0);
  }
  return mix(psi2, psi3, m - 2.0);
}

fn effective_mode() -> f32 {
  let manual = p_orbital_mode();
  if (p_auto_morph() > 0.5) {
    return 1.5 + 1.5 * sin(frame.time * 0.24 * p_speed());
  }
  return manual;
}

@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_out)) { return; }
  let fi = f32(idx);
  let seed = hash11(fi * 0.731);
  var p = vec3f(
    hash11(fi * 1.19) * 2.0 - 1.0,
    hash11(fi * 2.41) * 2.0 - 1.0,
    hash11(fi * 3.83) * 2.0 - 1.0
  ) * 1.35;

  // Quick 14-step Metropolis burn-in so the cloud starts sculpted right on the orbital lobes
  let mode = effective_mode();
  var curr_psi = eval_psi(p, mode);
  var curr_prob = curr_psi * curr_psi + 1e-7;
  for (var k = 0u; k < 14u; k++) {
    let s = fi * 13.7 + f32(k) * 7.31;
    let cand = p + (vec3f(hash11(s + 0.1), hash11(s + 1.7), hash11(s + 3.9)) - vec3f(0.5)) * 0.65;
    let c_psi = eval_psi(cand, mode);
    let c_prob = c_psi * c_psi + 1e-7;
    if (length(cand) < 2.35 && (c_prob >= curr_prob || hash11(s + 5.3) < c_prob / curr_prob)) {
      p = cand;
      curr_psi = c_psi;
      curr_prob = c_prob;
    }
  }
  particles_out[idx] = Particle(vec4f(p * 170.0, curr_psi), vec4f(0.0, 0.0, 0.0, seed));
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let mode = effective_mode();
  let speed = p_speed();
  let t = frame.time;

  var p_norm = pt.pos.xyz / 170.0;
  // Gentle quantum phase precession around Y axis
  let rot_step = clamp(frame.dt, 0.001, 0.04) * 0.32 * speed;
  let r_xz = rot2(p_norm.xz, rot_step);
  p_norm = vec3f(r_xz.x, p_norm.y, r_xz.y);

  var curr_psi = eval_psi(p_norm, mode);
  var curr_prob = curr_psi * curr_psi + 1e-8;

  // Gate Metropolis-Hastings evolution on positive speed so speed = 0.0 cleanly freezes the orbital cloud
  if (speed > 0.001) {
    for (var step = 0u; step < 2u; step++) {
      let h_base = f32(idx) * 0.137 + fract(t * 17.3) * 97.1 + f32(step) * 31.7;
      let jitter = (vec3f(hash11(h_base + 0.13), hash11(h_base + 1.71), hash11(h_base + 3.29)) - vec3f(0.5)) * 0.24;
      let cand = p_norm + jitter;
      let c_psi = eval_psi(cand, mode);
      let c_prob = c_psi * c_psi + 1e-8;
      if (length(cand) < 2.35 && (c_prob >= curr_prob || hash11(h_base + 5.91) < c_prob / curr_prob)) {
        p_norm = cand;
        curr_psi = c_psi;
        curr_prob = c_prob;
      }
    }
  }

  pt.pos = vec4f(p_norm * 170.0, curr_psi);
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
  let sz = (0.0044 * p_cloud_size()) / dist;
  out.position = vec4f(proj.ndc.xy + vec2f(c.x * sz * frame.viewport_ratio, c.y * sz), proj.ndc.z, 1.0);
  out.local_uv = c;

  // Color positive wavefunction phase (+psi) electric cyan-sapphire & negative (-psi) warm coral-gold!
  let psi = pt.pos.w;
  let pos_col = mix(vec3f(0.14, 0.52, 0.98), vec3f(0.32, 0.96, 0.98), pt.vel.w);
  let neg_col = mix(vec3f(0.95, 0.36, 0.56), vec3f(1.0, 0.78, 0.34), pt.vel.w);
  let phase_col = select(neg_col, pos_col, psi >= 0.0);
  let amp = clamp(abs(psi) * 14.0, 0.35, 1.85);
  out.color = phase_col * (0.42 * amp * p_glow());
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) { discard; }
  let g = exp(-d2 * 4.6);
  return vec4f(in.color * g, g * 0.45);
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
  let bg = mix(vec3f(0.008, 0.010, 0.022), vec3f(0.018, 0.024, 0.052), up);

  // Glowing atomic nucleus at the origin
  let to_c = -ray.origin;
  let proj_t = max(dot(to_c, ray.dir), 0.0);
  let closest = length(ray.origin + ray.dir * proj_t);
  let nucleus = exp(-closest * 0.14) * vec3f(1.0, 0.94, 0.84) * 1.45
              + exp(-closest * 0.028) * vec3f(0.32, 0.62, 1.0) * 0.25;

  let crisp = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;
  let halo = textureSampleLevel(scene_tex, scene_sampler, in.uv, 2.0).rgb;
  let col = bg + nucleus + crisp * 0.95 + halo * 0.42;
  return vec4f(aces_tonemap(col), 1.0);
}
