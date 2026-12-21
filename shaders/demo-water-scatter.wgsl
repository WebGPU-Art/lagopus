// Demo 1: Scattering & Refractive Water Surface (散射水面)
// 32,768 GPU-simulated caustic/bioluminescent particles + chromatic dispersive water plane + Fresnel reflections

#import optics::frame
#import optics::params
#import optics::math
#import optics::sdf

struct Particle {
  pos: vec4f,  // xyz: world pos, w: phase / layer (0..1)
  vel: vec4f,  // xyz: velocity, w: size
};

@group(1) @binding(0) var<storage, read> particles_in: array<Particle>;
@group(1) @binding(1) var<storage, read_write> particles_out: array<Particle>;
@group(2) @binding(0) var scene_sampler: sampler;
@group(2) @binding(1) var scene_tex: texture_2d<f32>;

// Multi-octave artistic water heightfield (shared by compute particles & optics surface!)
fn water_height(xz: vec2f, t: f32) -> f32 {
  let amp = p_wave_amp();
  let p = xz * 0.011;
  var h = 0.0;
  h += sin(p.x * 1.4 + p.y * 0.6 + t * 1.35) * 1.0;
  h += sin(p.x * -0.9 + p.y * 1.6 - t * 1.10) * 0.72;
  h += cos(length(p - vec2f(0.4 * sin(t * 0.3), 0.4 * cos(t * 0.25))) * 2.8 - t * 2.1) * 0.55;
  let q = rot2(p, 0.72) * 2.3;
  h += sin(q.x + sin(q.y + t * 0.9) * 0.8 + t * 1.8) * 0.32;
  let q2 = rot2(p, -1.15) * 4.4;
  h += sin(q2.x - t * 2.6) * cos(q2.y + t * 2.1) * 0.14;
  return h * amp - 45.0;
}

fn water_normal(xz: vec2f, t: f32) -> vec3f {
  let eps = 1.6;
  let hL = water_height(xz - vec2f(eps, 0.0), t);
  let hR = water_height(xz + vec2f(eps, 0.0), t);
  let hD = water_height(xz - vec2f(0.0, eps), t);
  let hU = water_height(xz + vec2f(0.0, eps), t);
  return normalize(vec3f(hL - hR, 2.0 * eps, hD - hU));
}

// ============================================================================
// STAGE 0: GPU Particle Self-Initialization
// ============================================================================
@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  let count = arrayLength(&particles_out);
  if (idx >= count) {
    return;
  }
  let fi = f32(idx);
  let phase = fi / f32(count);
  let u = hash11(fi * 0.713 + 0.5);
  let v = hash11(fi * 1.291 + 1.7);
  let w = hash11(fi * 2.137 + 3.1);
  let angle = u * TAU;
  let r = sqrt(v) * 390.0;
  let y = select(-20.0 + w * 175.0, -65.0 - w * 130.0, phase < 0.72);
  let pos = vec3f(cos(angle) * r, y, sin(angle) * r);
  let vel = vec3f(-sin(angle) * 28.0, (w - 0.5) * 10.0, cos(angle) * 28.0);
  let size = select(1.8 + hash11(fi * 3.1) * 2.6, 2.4 + hash11(fi * 3.1) * 3.4, phase < 0.72);
  particles_out[idx] = Particle(vec4f(pos, phase), vec4f(vel, size));
}

// ============================================================================
// PASS 1: Compute Particle Simulation
// ============================================================================
@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  let count = arrayLength(&particles_in);
  if (idx >= count) {
    return;
  }

  let p_in = particles_in[idx];
  var pos = p_in.pos.xyz;
  let phase = p_in.pos.w;
  var vel = p_in.vel.xyz;
  let size = p_in.vel.w;

  let t = frame.time * p_speed();
  let dt = clamp(frame.dt, 0.001, 0.033) * p_speed();

  // Dual-layer artistic flow: underwater caustic currents + floating mist sparks
  let wh = water_height(pos.xz, t);
  let radial = vec2f(pos.x, pos.z);
  let r_len = max(length(radial), 1.0);
  let tangent = vec3f(-radial.y / r_len, 0.0, radial.x / r_len);
  let swirl = swirl_field(pos * 0.85, t * 0.7);

  if (phase < 0.72) {
    // Underwater bioluminescent caustic streams
    let target_y = wh - 24.0 - 110.0 * fract(phase * 7.31);
    let lift = (target_y - pos.y) * 0.9;
    let force = tangent * (34.0 + 22.0 * sin(t * 0.6 + phase * TAU))
      + swirl * 42.0
      + vec3f(0.0, lift, 0.0);
    vel = mix(vel, force, clamp(dt * 2.4, 0.0, 1.0));
    pos += vel * dt;

    // Gentle meniscus bounce if rising into water surface
    if (pos.y > wh - 4.0) {
      let n = water_normal(pos.xz, t);
      pos.y = wh - 4.0;
      vel = reflect(vel, -n) * 0.7;
    }
  } else {
    // Floating luminous mist & rising droplets above water
    let target_y = wh + 18.0 + 170.0 * fract(phase * 13.7);
    let force = tangent * 18.0 + swirl * 32.0 + vec3f(0.0, (target_y - pos.y) * 0.55, 0.0);
    vel = mix(vel, force, clamp(dt * 1.8, 0.0, 1.0));
    pos += vel * dt;
  }

  // Soft cylindrical boundary wrap so particles stay lush in view
  if (r_len > 420.0) {
    let pull = normalize(vec3f(-pos.x, 0.0, -pos.z));
    pos += pull * (r_len - 420.0) * 0.35;
    vel += pull * 20.0;
  }

  particles_out[idx] = Particle(vec4f(pos, phase), vec4f(vel, size));
}

// ============================================================================
// PASS 2: Offscreen Particle HDR Rendering
// ============================================================================
struct ParticleVertOut {
  @builtin(position) position: vec4f,
  @location(0) local_uv: vec2f,
  @location(1) color: vec3f,
  @location(2) alpha: f32,
};

@vertex
fn particle_vert(
  @builtin(vertex_index) vid: u32,
  @builtin(instance_index) iid: u32,
) -> ParticleVertOut {
  var out: ParticleVertOut;
  let corners = array<vec2f, 6>(
    vec2f(-1.0, -1.0), vec2f(1.0, -1.0), vec2f(-1.0, 1.0),
    vec2f(-1.0, 1.0), vec2f(1.0, -1.0), vec2f(1.0, 1.0)
  );
  let corner = corners[vid % 6u];
  let pt = particles_in[iid];
  let pos = pt.pos.xyz;
  let phase = pt.pos.w;
  let vel = pt.vel.xyz;
  let size = pt.vel.w;

  let speed = length(vel);
  let stretch = 1.0 + clamp(speed * 0.018, 0.0, 2.4);
  let v_dir = select(frame.upward, normalize(vel), speed > 0.5);
  let side = normalize(cross(frame.forward, v_dir) + frame.rightward * 0.001);
  let world_p = pos + side * (corner.x * size) + v_dir * (corner.y * size * stretch);

  let proj = project_point(world_p);
  if (!proj.visible) {
    out.position = vec4f(2.0, 2.0, 2.0, 1.0);
    out.local_uv = vec2f(0.0);
    out.color = vec3f(0.0);
    out.alpha = 0.0;
    return out;
  }

  out.position = vec4f(proj.ndc, 1.0);
  out.local_uv = corner;

  let t = frame.time * 0.35;
  if (phase < 0.72) {
    // Deep cyan, aquamarine, electric turquoise & violet-gold caustic sparks
    let hue = fract(0.50 + 0.16 * sin(phase * 19.0 + t) + 0.08 * (pos.y * 0.005));
    out.color = hsl_to_rgb(hue, 0.88, 0.58) * 0.65;
    out.alpha = 0.20;
  } else {
    // Warm pearl / amber / rose fireflies floating above the surface
    let hue = fract(0.08 + 0.14 * sin(phase * 31.0 - t));
    out.color = hsl_to_rgb(hue, 0.85, 0.68) * 0.58;
    out.alpha = 0.18;
  }
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) {
    discard;
  }
  let glow = exp(-d2 * 4.2);
  let core = exp(-d2 * 16.0) * 0.7;
  let intensity = (glow + core) * in.alpha;
  return vec4f(in.color * intensity, intensity);
}

// ============================================================================
// PASS 3: Optics Composite — Dispersive Refractive Water + Fresnel + Caustics
// ============================================================================
struct FullscreenOut {
  @builtin(position) position: vec4f,
  @location(0) ndc: vec2f,
  @location(1) uv: vec2f,
};

@vertex
fn optics_vert(@builtin(vertex_index) vid: u32) -> FullscreenOut {
  var pos = array<vec2f, 3>(
    vec2f(-1.0, -1.0),
    vec2f(3.0, -1.0),
    vec2f(-1.0, 3.0)
  );
  let p = pos[vid];
  var out: FullscreenOut;
  out.position = vec4f(p, 0.0, 1.0);
  out.ndc = p;
  out.uv = vec2f(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
  return out;
}

fn sky_gradient(rd: vec3f, t: f32) -> vec3f {
  let up = clamp(rd.y * 0.5 + 0.5, 0.0, 1.0);
  let deep = vec3f(0.015, 0.025, 0.06);
  let mid = vec3f(0.03, 0.08, 0.16);
  let horizon = vec3f(0.08, 0.19, 0.28);
  var col = mix(deep, mid, smoothstep(0.0, 0.55, up));
  col += horizon * pow(1.0 - abs(rd.y), 5.0) * 0.55;
  // Artistic iridescent celestial arc in reflections
  let sun_dir = normalize(vec3f(0.45 * cos(t * 0.18), 0.38, -0.78));
  let spec = pow(max(dot(rd, sun_dir), 0.0), 32.0);
  col += vec3f(0.95, 0.72, 0.45) * spec * 0.9;
  let rim = pow(max(dot(rd, normalize(vec3f(-0.5, 0.25, 0.7))), 0.0), 14.0);
  col += vec3f(0.25, 0.75, 0.95) * rim * 0.35;
  return col;
}

// Analytical caustic web pattern
fn caustic_pattern(xz: vec2f, t: f32) -> f32 {
  let p = xz * 0.022;
  let n1 = water_normal(xz, t);
  let n2 = water_normal(xz + vec2f(4.5, 4.5), t);
  let curl_div = length(n1.xz - n2.xz);
  let wave_ridge = pow(clamp(curl_div * 4.2, 0.0, 1.0), 2.2);
  let shimmer = 0.5 + 0.5 * sin(p.x * 3.1 + sin(p.y * 2.7 + t) - t * 1.4);
  return wave_ridge * (0.65 + 0.55 * shimmer);
}

@fragment
fn optics_frag(in: FullscreenOut) -> @location(0) vec4f {
  let t = frame.time * p_speed();
  let ray = compute_camera_ray(in.ndc);
  let base_particles = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;
  var col = sky_gradient(ray.dir, t) + base_particles;

  // Raymarch undulating water surface (analytic plane seed + refinement)
  var hit_water = false;
  var hit_p = vec3f(0.0);
  var hit_t = 0.0;

  // March if ray can intersect the water band y in [-95, 10]
  if (abs(ray.dir.y) > 0.005 || (ray.origin.y > -95.0 && ray.origin.y < 10.0)) {
    var t_march = max(ray.eye_offset * 0.2, 10.0);
    // Jump close to water band if camera is well above or below
    if (ray.origin.y > 10.0 && ray.dir.y < -0.005) {
      t_march = max(t_march, (10.0 - ray.origin.y) / ray.dir.y);
    } else if (ray.origin.y < -95.0 && ray.dir.y > 0.005) {
      t_march = max(t_march, (-95.0 - ray.origin.y) / ray.dir.y);
    }

    var prev_diff = 0.0;
    var has_prev = false;
    for (var i = 0u; i < 44u; i++) {
      let p = ray.origin + ray.dir * t_march;
      if (t_march > 2400.0 || length(p.xz) > 950.0) {
        break;
      }
      let h = water_height(p.xz, t);
      let diff = p.y - h;
      if (has_prev && ((prev_diff > 0.0 && diff <= 0.0) || (prev_diff < 0.0 && diff >= 0.0))) {
        // Linear refinement
        let frac = abs(prev_diff) / max(abs(prev_diff) + abs(diff), 0.0001);
        let step_size = max(6.0, t_march * 0.025);
        hit_t = t_march - step_size * (1.0 - frac);
        hit_p = ray.origin + ray.dir * hit_t;
        hit_water = true;
        break;
      }
      prev_diff = diff;
      has_prev = true;
      let step_size = max(6.0, abs(diff) * 0.55 + t_march * 0.02);
      t_march += step_size;
    }
  }

  if (hit_water) {
    var n = water_normal(hit_p.xz, t);
    let view_dir = -ray.dir;
    if (dot(n, view_dir) < 0.0) {
      n = -n;
    }

    let ndotv = max(dot(n, view_dir), 0.0);
    let fresnel = fresnel_schlick(ndotv, 0.04);

    // Chromatic dispersion refraction sampling the 32k offscreen particle field!
    let disp = p_dispersion();
    let refr_offset = vec2f(dot(n, frame.rightward), -dot(n, frame.upward));
    let dist_fade = 1.0 / (1.0 + hit_t * 0.0007);
    let uv_r = clamp(in.uv + refr_offset * (0.048 + disp * 0.022) * dist_fade, vec2f(0.002), vec2f(0.998));
    let uv_g = clamp(in.uv + refr_offset * 0.048 * dist_fade, vec2f(0.002), vec2f(0.998));
    let uv_b = clamp(in.uv + refr_offset * (0.048 - disp * 0.024) * dist_fade, vec2f(0.002), vec2f(0.998));

    let refr_r = textureSampleLevel(scene_tex, scene_sampler, uv_r, 0.0).r;
    let refr_g = textureSampleLevel(scene_tex, scene_sampler, uv_g, 0.0).g;
    let refr_b = textureSampleLevel(scene_tex, scene_sampler, uv_b, 0.0).b;
    let refracted_particles = vec3f(refr_r, refr_g, refr_b) * 1.25;

    // Deep water tint + scattered caustic filaments
    let caustic = caustic_pattern(hit_p.xz, t) * p_caustics();
    let water_body = vec3f(0.012, 0.075, 0.13) + vec3f(0.14, 0.58, 0.72) * caustic;

    // Mirror reflection of sky + flipped screen-space particle reflection
    let refl_dir = reflect(ray.dir, n);
    let refl_sky = sky_gradient(refl_dir, t);
    let refl_uv = clamp(in.uv - refr_offset * 0.14 * dist_fade + vec2f(0.0, -0.06), vec2f(0.002), vec2f(0.998));
    let refl_particles = textureSampleLevel(scene_tex, scene_sampler, refl_uv, 0.0).rgb * 0.85;

    // Specular glints from dual lights
    let l1 = normalize(vec3f(0.45 * cos(t * 0.18), 0.42, -0.78));
    let h1 = normalize(l1 + view_dir);
    let spec1 = pow(max(dot(n, h1), 0.0), 96.0) * vec3f(1.2, 0.92, 0.65);

    let l2 = normalize(vec3f(-0.6, 0.35, 0.65));
    let h2 = normalize(l2 + view_dir);
    let spec2 = pow(max(dot(n, h2), 0.0), 48.0) * vec3f(0.35, 0.88, 1.1) * 0.7;

    let surface_col = mix(
      water_body + refracted_particles,
      refl_sky + refl_particles,
      clamp(fresnel * 0.92 + 0.08, 0.0, 1.0)
    ) + spec1 + spec2;

    // Smooth radial edge fade into cosmic horizon
    let edge_fade = smoothstep(920.0, 380.0, length(hit_p.xz));
    col = mix(col, surface_col + base_particles * 0.35, edge_fade);
  }

  col = aces_tonemap(col);
  return vec4f(col, 1.0);
}
