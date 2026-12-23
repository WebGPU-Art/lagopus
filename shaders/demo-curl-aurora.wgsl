// Demo: Divergence-Free 3D Curl-Noise Fluid Aurora
// Category: FLUID (Curl-Noise Fluid Filaments)
// 65,536 GPU particles advected through a multi-octave solenoidal curl-noise velocity field (nabla x psi).

#import optics::frame
#import optics::params
#import optics::math
#import optics::sdf
#import optics::volume

struct Particle {
  pos: vec4f, // xyz: world pos, w: life/phase [0, 1)
  vel: vec4f, // xyz: curl velocity, w: ribbon hue seed
};

@group(1) @binding(0) var<storage, read> particles_in: array<Particle>;
@group(1) @binding(1) var<storage, read_write> particles_out: array<Particle>;
@group(2) @binding(0) var scene_sampler: sampler;
@group(2) @binding(1) var scene_tex: texture_2d<f32>;

// Smooth 3D trigonometric potential field psi(p, t) whose analytical curl is strictly divergence-free!
fn potential_psi(p: vec3f, t: f32) -> vec3f {
  let q = p * (0.0085 * p_turb_freq());
  let a = vec3f(
    sin(q.y * 1.7 + t * 0.55) + 0.5 * cos(q.z * 2.9 - t * 0.41),
    sin(q.z * 1.9 - t * 0.48) + 0.5 * cos(q.x * 2.7 + t * 0.52),
    sin(q.x * 1.6 + t * 0.61) + 0.5 * cos(q.y * 3.1 - t * 0.37)
  );
  let q2 = q * 2.15 + vec3f(1.7, -2.3, 0.9);
  let b = vec3f(
    cos(q2.y * 1.4 - q2.z * 1.1 + t * 0.7),
    cos(q2.z * 1.5 - q2.x * 1.2 - t * 0.6),
    cos(q2.x * 1.3 - q2.y * 1.4 + t * 0.8)
  ) * 0.42;
  return a + b;
}

fn curl_velocity(p: vec3f, t: f32) -> vec3f {
  let eps = 2.5;
  let dx = vec3f(eps, 0.0, 0.0);
  let dy = vec3f(0.0, eps, 0.0);
  let dz = vec3f(0.0, 0.0, eps);

  let dpsi_dy = (potential_psi(p + dy, t) - potential_psi(p - dy, t)) / (2.0 * eps);
  let dpsi_dz = (potential_psi(p + dz, t) - potential_psi(p - dz, t)) / (2.0 * eps);
  let dpsi_dx = (potential_psi(p + dx, t) - potential_psi(p - dx, t)) / (2.0 * eps);

  let c = vec3f(
    dpsi_dy.z - dpsi_dz.y,
    dpsi_dz.x - dpsi_dx.z,
    dpsi_dx.y - dpsi_dy.x
  );
  return c * (5200.0 * p_curl_amp());
}

fn respawn_aurora(idx: u32, salt: f32) -> Particle {
  let fi = f32(idx) + salt * 113.7;
  // Spawn along two wide undulating curtain ribbons in 3D space
  let ribbon = select(-1.0, 1.0, hash11(fi * 0.91) > 0.5);
  let u = hash11(fi * 1.73) * 2.0 - 1.0;
  let v = hash11(fi * 2.89) * 2.0 - 1.0;
  let x = u * 270.0;
  let z = sin(u * 2.6 + ribbon * 1.2) * 95.0 + ribbon * 65.0 + (hash11(fi * 4.13) - 0.5) * 48.0;
  let y = v * 145.0;
  let life = hash11(fi * 5.67);
  let hue_seed = hash11(fi * 7.21);
  return Particle(vec4f(x, y, z, life), vec4f(0.0, 18.0, 0.0, hue_seed));
}

@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_out)) { return; }
  particles_out[idx] = respawn_aurora(idx, 0.0);
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  let t = frame.time * 0.42 * p_speed();

  let p = pt.pos.xyz;
  let v_curl = curl_velocity(p, t);
  // Gentle harmonic confinement keeps the fluid aurora framed gracefully
  let confine = -p * 0.085;
  let v = mix(pt.vel.xyz, v_curl + confine, clamp(dt * 4.5, 0.05, 0.45));
  let next_p = p + v * dt;
  let next_life = pt.pos.w + dt * 0.14;

  if (next_life >= 1.0 || length(next_p) > 360.0) {
    var fresh = respawn_aurora(idx, fract(frame.time * 0.37));
    fresh.pos.w = 0.0;
    particles_out[idx] = fresh;
    return;
  }

  pt.pos = vec4f(next_p, next_life);
  pt.vel = vec4f(v, pt.vel.w);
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
  let p0 = pt.pos.xyz;
  let v = pt.vel.xyz;
  let vlen = max(length(v), 0.01);
  let streak_dir = v / vlen;
  let streak_len = clamp(vlen * 0.22 * p_streak(), 5.0, 34.0);
  let p1 = p0 - streak_dir * streak_len;

  let eye_pos = frame.camera_position - frame.cone_back_scale * frame.look_distance * frame.forward;
  let side = normalize(cross(normalize(p0 - eye_pos), streak_dir) + frame.rightward * 0.001);

  let corners = array<vec2f, 6>(
    vec2f(-1.0, 0.0), vec2f(1.0, 0.0), vec2f(-1.0, 1.0),
    vec2f(-1.0, 1.0), vec2f(1.0, 0.0), vec2f(1.0, 1.0)
  );
  let c = corners[vid % 6u];
  let w = 1.65;
  let wp = select(p1, p0, c.y > 0.5) + side * (c.x * w);
  let proj = project_point(wp);
  if (!proj.visible) {
    out.position = vec4f(2.0, 2.0, 2.0, 1.0);
    out.local_uv = vec2f(0.0);
    out.color = vec3f(0.0);
    return out;
  }

  out.position = vec4f(proj.ndc, 1.0);
  out.local_uv = vec2f(c.x, c.y * 2.0 - 1.0);

  // Ethereal Aurora Borealis palette: bioluminescent emerald-teal -> arctic cyan -> twilight violet
  let life = pt.pos.w;
  let env = sin(clamp(life, 0.0, 1.0) * PI);
  let y_grad = clamp((p0.y + 180.0) / 360.0, 0.0, 1.0);
  let emerald = vec3f(0.12, 0.92, 0.62);
  let cyan = vec3f(0.16, 0.72, 1.0);
  let violet = vec3f(0.68, 0.32, 0.96);
  let aurora = mix(mix(emerald, cyan, smoothstep(0.15, 0.58, y_grad)), violet, smoothstep(0.55, 0.95, y_grad));
  let speed_boost = clamp(vlen * 0.008, 0.55, 1.35);
  out.color = aurora * (0.22 * env * speed_boost);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) { discard; }
  let g = exp(-d2 * 3.8);
  return vec4f(in.color * g, g * 0.42);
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
  let bg = mix(vec3f(0.006, 0.014, 0.026), vec3f(0.016, 0.028, 0.058), up);
  let crisp = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;
  let halo = textureSampleLevel(scene_tex, scene_sampler, in.uv, 2.0).rgb;
  let col = bg + crisp * 0.95 + halo * 0.45;
  return vec4f(aces_tonemap(col), 1.0);
}
