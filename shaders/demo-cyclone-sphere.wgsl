// Demo 2: Refractive Crystal Cyclone Sphere & Selective Mirror Satellites (气旋球)
// 48,000 swirling 3D/4D cyclone particles + dispersive crystal core + 3 selective-mirror satellites

#import optics::frame
#import optics::params
#import optics::math
#import optics::sdf

struct Particle {
  pos: vec4f, // xyz: world pos, w: phase / band
  vel: vec4f, // xyz: velocity, w: size
};

@group(1) @binding(0) var<storage, read> particles_in: array<Particle>;
@group(1) @binding(1) var<storage, read_write> particles_out: array<Particle>;
@group(2) @binding(0) var scene_sampler: sampler;
@group(2) @binding(1) var scene_tex: texture_2d<f32>;

// Orbiting satellite mirror centers (shared by particles & raytraced optics!)
fn satellite_center(idx: u32, t: f32) -> vec3f {
  let angle = t * 0.42 + f32(idx) * (TAU / 3.0);
  let r = 215.0 + 25.0 * sin(t * 0.7 + f32(idx) * 2.1);
  let y = 78.0 * sin(t * 0.55 + f32(idx) * 2.094);
  return vec3f(cos(angle) * r, y, sin(angle) * r);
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
  let u = hash11(fi * 0.733 + 0.3);
  let v = hash11(fi * 1.197 + 1.9);
  let w = hash11(fi * 1.871 + 4.1);
  let angle = u * TAU;
  if (phase < 0.35) {
    let phi = acos(clamp(2.0 * v - 1.0, -1.0, 1.0));
    let r = 24.0 + pow(w, 0.3333) * 62.0;
    let pos = vec3f(r * sin(phi) * cos(angle), r * cos(phi), r * sin(phi) * sin(angle));
    let vel = vec3f(-sin(angle) * 65.0, (w - 0.5) * 40.0, cos(angle) * 65.0);
    particles_out[idx] = Particle(vec4f(pos, phase), vec4f(vel, 1.9 + hash11(fi * 2.9) * 2.4));
  } else {
    let r = 128.0 + v * 170.0;
    let pos = vec3f(cos(angle) * r, (w - 0.5) * 140.0, sin(angle) * r);
    let vel = vec3f(-sin(angle) * 115.0, (v - 0.5) * 25.0, cos(angle) * 115.0);
    particles_out[idx] = Particle(vec4f(pos, phase), vec4f(vel, 1.6 + hash11(fi * 2.9) * 2.5));
  }
}

// ============================================================================
// PASS 1: Compute Cyclone Vortex & 4D Spiral Particle Simulation
// ============================================================================
@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  let count = arrayLength(&particles_in);
  if (idx >= count) {
    return;
  }

  let pt = particles_in[idx];
  var pos = pt.pos.xyz;
  let phase = pt.pos.w;
  var vel = pt.vel.xyz;
  let size = pt.vel.w;

  let t = frame.time * p_speed();
  let dt = clamp(frame.dt, 0.001, 0.033) * p_speed();
  let R = p_radius();

  let dist = max(length(pos), 1.0);
  let dir = pos / dist;

  // Dual-regime cyclone:
  // 1) Inner core (phase < 0.35): trapped inside the crystal sphere in a glowing 4D knot
  // 2) Outer cyclone (phase >= 0.35): sweeping spiral arms & polar vortex ribbons around sphere
  if (phase < 0.35) {
    let target_r = R * (0.28 + 0.56 * fract(phase * 11.3));
    let axis = normalize(vec3f(sin(t * 0.4), cos(t * 0.3), sin(t * 0.25 + 1.0)));
    let tang = normalize(cross(axis, dir) + vec3f(0.001, 0.01, 0.0));
    let shell_pull = (target_r - dist) * dir * 2.2;
    let knot = swirl_field(pos * 1.4, t * 1.2) * 38.0;
    let desired = tang * 85.0 + shell_pull + knot;
    vel = mix(vel, desired, clamp(dt * 3.0, 0.0, 1.0));
    pos += vel * dt;
    // Reflect off inner wall of crystal sphere
    let d_now = length(pos);
    if (d_now > R - 6.0) {
      let n = pos / d_now;
      pos = n * (R - 6.0);
      vel = reflect(vel, -n) * 0.85;
    }
  } else {
    // Equatorial cyclone bands + polar jet filaments
    let band = fract(phase * 5.0);
    let target_r = R * 1.28 + 150.0 * band;
    let lat_target = sin(atan2(pos.z, pos.x) * 2.0 + t * 0.9 + phase * TAU) * (55.0 + 60.0 * band);
    let xz_len = max(length(pos.xz), 1.0);
    let spin_dir = vec3f(-pos.z / xz_len, 0.0, pos.x / xz_len);

    // Stronger tangential spin closer to the crystal core (Keplerian cyclone feel)
    let spin_speed = 120.0 + 140.0 / (1.0 + dist * 0.008);
    let radial_force = (target_r - dist) * dir * 1.35;
    let vertical_force = vec3f(0.0, (lat_target - pos.y) * 1.2, 0.0);
    let curl = swirl_field(pos * 0.9, t * 0.85) * 44.0;

    let desired = spin_dir * spin_speed + radial_force + vertical_force + curl;
    vel = mix(vel, desired, clamp(dt * 2.4, 0.0, 1.0));
    pos += vel * dt;

    // Bounce off outer crystal sphere surface
    let d_now = length(pos);
    if (d_now < R + 4.0) {
      let n = pos / max(d_now, 0.001);
      pos = n * (R + 4.0);
      vel = reflect(vel, n) * 0.9 + spin_dir * 40.0;
    }
  }

  particles_out[idx] = Particle(vec4f(pos, phase), vec4f(vel, size));
}

// ============================================================================
// PASS 2: Offscreen Particle HDR Rendering (Velocity-stretched cyclone streaks)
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
  let v_dir = select(frame.upward, vel / speed, speed > 0.5);
  let side = normalize(cross(frame.forward, v_dir) + frame.rightward * 0.001);
  let stretch = 1.2 + clamp(speed * 0.025, 0.0, 4.5);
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

  let t = frame.time * 0.25;
  if (phase < 0.35) {
    // Inner crystal heart: magenta / electric violet / deep sapphire filaments (controlled HDR)
    let hue = fract(0.76 + 0.20 * sin(phase * 23.0 + t));
    out.color = hsl_to_rgb(hue, 0.92, 0.56) * 0.42;
    out.alpha = 0.075;
  } else {
    // Cyclone arms: sapphire -> cyan -> coral-gold by angular velocity
    let ang = atan2(pos.z, pos.x) / TAU;
    let hue = fract(0.55 + ang * 0.35 + 0.1 * sin(t + phase * 8.0));
    out.color = hsl_to_rgb(hue, 0.88, 0.55) * 0.62;
    out.alpha = 0.14;
  }
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) {
    discard;
  }
  let glow = exp(-d2 * 4.8);
  let core = exp(-d2 * 18.0) * 0.8;
  let a = (glow + core) * in.alpha;
  return vec4f(in.color * a, a);
}

// ============================================================================
// PASS 3: Optics Composite — Dispersive Crystal Sphere + Selective Mirror Satellites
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

fn cyclone_bg(rd: vec3f, t: f32) -> vec3f {
  let grad = clamp(rd.y * 0.5 + 0.5, 0.0, 1.0);
  var col = mix(vec3f(0.012, 0.010, 0.028), vec3f(0.025, 0.035, 0.075), grad);
  let band = pow(1.0 - abs(rd.y), 6.0);
  col += vec3f(0.07, 0.04, 0.14) * band;
  return col;
}

// Selective mirror-world evaluation: only visible when bounce >= 1!
fn sample_mirror_world(ro: vec3f, rd: vec3f, bounce: u32, t: f32) -> vec3f {
  // Intersect with an artistic 4D Apollonian fractal aura shell around origin
  let sample_p = ro + rd * 140.0;
  let ap = apollonian_aura(sample_p, t);
  let glow = exp(-ap.x * 3.8) * (0.45 + 0.55 * sin(ap.y * 12.0 + t * 2.0));
  let hue = fract(0.62 + f32(bounce) * 0.14 + ap.y * 0.4);
  return hsl_to_rgb(hue, 0.9, 0.62) * glow * 1.45;
}

@fragment
fn optics_frag(in: FullscreenOut) -> @location(0) vec4f {
  let t = frame.time * p_speed();
  let R = p_radius();
  let disp = p_dispersion();
  let max_bounces = u32(clamp(p_bounces(), 1.0, 6.0));

  let ray = compute_camera_ray(in.ndc);
  let base_particles = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;
  var col = cyclone_bg(ray.dir, t) + base_particles;

  // Trace multi-bounce optical interactions between:
  //   Object 0: Central Refractive Crystal Cyclone Sphere (radius R)
  //   Objects 1..3: Orbiting Selective Mirror Satellites (radius 36)
  var ro = ray.origin;
  var rd = ray.dir;
  var throughput = vec3f(1.0);
  var accum = vec3f(0.0);
  var hit_any = false;

  for (var bounce = 0u; bounce < max_bounces; bounce++) {
    var best_t = 1e9;
    var best_id = -1;
    var best_center = vec3f(0.0);
    var best_r = 0.0;

    // Check central crystal sphere
    let h0 = intersect_sphere(ro, rd, vec3f(0.0), R);
    if (h0.hit && h0.t_near > 0.5 && h0.t_near < best_t) {
      best_t = h0.t_near;
      best_id = 0;
      best_center = vec3f(0.0);
      best_r = R;
    }

    // Check 3 orbiting mirror satellites
    for (var s = 0u; s < 3u; s++) {
      let sc = satellite_center(s, t);
      let hs = intersect_sphere(ro, rd, sc, 36.0);
      if (hs.hit && hs.t_near > 0.5 && hs.t_near < best_t) {
        best_t = hs.t_near;
        best_id = i32(s) + 1;
        best_center = sc;
        best_r = 36.0;
      }
    }

    if (best_id < 0) {
      if (bounce > 0u) {
        accum += throughput * (cyclone_bg(rd, t) + sample_mirror_world(ro, rd, bounce, t));
      }
      break;
    }

    hit_any = true;
    let hit_p = ro + rd * best_t;
    let n = normalize(hit_p - best_center);
    let view_dir = -rd;
    let ndotv = max(dot(n, view_dir), 0.0);
    let fresnel = fresnel_schlick(ndotv, 0.06);

    if (best_id == 0) {
      // Central Refractive Crystal Sphere:
      // Chromatic dispersion bends the 48k particle scene texture through the sphere!
      let refr_r_dir = refract(rd, n, 1.0 / (1.36 + disp * 0.12));
      let refr_g_dir = refract(rd, n, 1.0 / 1.36);
      let refr_b_dir = refract(rd, n, 1.0 / (1.36 - disp * 0.12));

      let uv_r = clamp(world_to_uv(hit_p + refr_r_dir * (R * 1.45)), vec2f(0.002), vec2f(0.998));
      let uv_g = clamp(world_to_uv(hit_p + refr_g_dir * (R * 1.45)), vec2f(0.002), vec2f(0.998));
      let uv_b = clamp(world_to_uv(hit_p + refr_b_dir * (R * 1.45)), vec2f(0.002), vec2f(0.998));

      let p_r = textureSampleLevel(scene_tex, scene_sampler, uv_r, 0.0).r;
      let p_g = textureSampleLevel(scene_tex, scene_sampler, uv_g, 0.0).g;
      let p_b = textureSampleLevel(scene_tex, scene_sampler, uv_b, 0.0).b;
      let raw_refr = vec3f(p_r, p_g, p_b);
      // Soft HDR knee so internal crystal filaments & chromatic edges stay jewel-clear
      let refracted = raw_refr / (vec3f(1.0) + raw_refr * 0.65) * 1.35;

      // Iridescent thin-film rim glow on the crystal sphere
      let rim_hue = fract(0.58 + (1.0 - ndotv) * 0.45 + t * 0.08);
      let rim_glow = hsl_to_rgb(rim_hue, 0.9, 0.62) * pow(1.0 - ndotv, 2.6) * 1.25;

      // Specular highlight
      let l_dir = normalize(vec3f(0.5, 0.7, 0.5));
      let spec = pow(max(dot(n, normalize(l_dir + view_dir)), 0.0), 80.0) * vec3f(1.0, 0.95, 1.0);

      // Deep crystal interior tint + refracted filaments + rim
      let glass_tint = vec3f(0.025, 0.035, 0.095) * (0.4 + 0.6 * ndotv) + refracted;
      accum += throughput * (glass_tint * (1.0 - fresnel * 0.55) + rim_glow + spec);

      throughput *= fresnel * vec3f(0.85, 0.92, 1.0);
      ro = hit_p + n * 0.5;
      rd = reflect(rd, n);
    } else {
      // Orbiting Selective Mirror Satellite:
      // Reflects both the central crystal cyclone AND reveals hidden 4D Apollonian mirror aura!
      let mirror_tint = hsl_to_rgb(fract(0.08 + f32(best_id) * 0.28 + t * 0.05), 0.55, 0.82);
      let refl_dir = reflect(rd, n);
      let refl_uv = clamp(world_to_uv(hit_p + refl_dir * 260.0), vec2f(0.002), vec2f(0.998));
      let refl_particles = textureSampleLevel(scene_tex, scene_sampler, refl_uv, 0.0).rgb;

      let l_dir = normalize(vec3f(-0.4, 0.8, 0.45));
      let spec = pow(max(dot(n, normalize(l_dir + view_dir)), 0.0), 64.0);
      let rim = pow(1.0 - ndotv, 3.0) * mirror_tint * 0.8;

      accum += throughput * (refl_particles * mirror_tint * 0.65 + rim + vec3f(spec));
      throughput *= mirror_tint * 0.82;
      ro = hit_p + n * 0.5;
      rd = refl_dir;
    }

    if (max(throughput.r, max(throughput.g, throughput.b)) < 0.04) {
      break;
    }
  }

  if (hit_any) {
    col = accum + base_particles * 0.28;
  }

  col = aces_tonemap(col);
  return vec4f(col, 1.0);
}
