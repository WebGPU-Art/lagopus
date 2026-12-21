// Demo 3: Volumetric Tyndall Light Beams & Illuminated Chladni Motes (丁达尔光束)
// 40,000 dust/Chladni motes + 3 volumetric Tyndall light cones with Gobo shadows + refractive occluding prism

#import optics::frame
#import optics::params
#import optics::math
#import optics::sdf

struct Particle {
  pos: vec4f, // xyz: world pos, w: phase
  vel: vec4f, // xyz: velocity, w: size
};

@group(1) @binding(0) var<storage, read> particles_in: array<Particle>;
@group(1) @binding(1) var<storage, read_write> particles_out: array<Particle>;
@group(2) @binding(0) var scene_sampler: sampler;
@group(2) @binding(1) var scene_tex: texture_2d<f32>;

struct LightBeam {
  apex: vec3f,
  dir: vec3f,
  cos_angle: f32,
  color: vec3f,
};

fn get_beam(idx: u32, t: f32) -> LightBeam {
  if (idx == 0u) {
    // Primary warm golden cathedral shaft
    let apex = vec3f(-160.0 + 45.0 * sin(t * 0.35), 290.0, -90.0);
    let aim_pos = vec3f(20.0 * cos(t * 0.28), -60.0, 20.0 * sin(t * 0.25));
    return LightBeam(apex, normalize(aim_pos - apex), 0.945, vec3f(1.0, 0.76, 0.42));
  } else if (idx == 1u) {
    // Cool cyan-turquoise prism shaft
    let apex = vec3f(180.0 + 40.0 * cos(t * 0.31), 260.0, -60.0);
    let aim_pos = vec3f(-30.0 * sin(t * 0.22), -45.0, 15.0);
    return LightBeam(apex, normalize(aim_pos - apex), 0.952, vec3f(0.28, 0.85, 1.0));
  } else {
    // Ethereal magenta-violet cross-beam
    let apex = vec3f(25.0 * sin(t * 0.24), 310.0, 175.0);
    let aim_pos = vec3f(0.0, -35.0, -40.0);
    return LightBeam(apex, normalize(aim_pos - apex), 0.958, vec3f(0.88, 0.36, 0.95));
  }
}

// Rotating central crystal octahedron prism (occludes Tyndall beams & refracts motes!)
fn prism_sdf(p: vec3f, t: f32) -> f32 {
  var q = p - vec3f(0.0, 15.0 + 18.0 * sin(t * 0.7), 0.0);
  let xz = rot2(q.xz, t * 0.45);
  q = vec3f(xz.x, q.y, xz.y);
  let xy = rot2(q.xy, t * 0.31);
  q = vec3f(xy.x, xy.y, q.z);
  return sd_octahedron(q, p_prism_size());
}

fn prism_normal(p: vec3f, t: f32) -> vec3f {
  let e = vec2f(0.8, -0.8);
  return normalize(
    e.xyy * prism_sdf(p + e.xyy, t) +
    e.yyx * prism_sdf(p + e.yyx, t) +
    e.yxy * prism_sdf(p + e.yxy, t) +
    e.xxx * prism_sdf(p + e.xxx, t)
  );
}

// Evaluate analytic volumetric light cone density + procedural Gobo slits + prism shadow!
fn eval_beam_at(p: vec3f, beam: LightBeam, t: f32) -> f32 {
  let to_p = p - beam.apex;
  let dist = length(to_p);
  if (dist < 10.0 || dist > 860.0) {
    return 0.0;
  }
  let dir_p = to_p / dist;
  let align = dot(dir_p, beam.dir);
  let cone = smoothstep(beam.cos_angle - 0.025, beam.cos_angle + 0.035, align);
  if (cone <= 0.001) {
    return 0.0;
  }

  // Distance attenuation
  let atten = 1.0 / (1.0 + dist * dist * 0.0000045);

  // Procedural Gobo window slits (creates crisp Tyndall god-ray striations!)
  let perp = dir_p - beam.dir * align;
  let gobo_a = sin(perp.x * 58.0 + t * 0.45) * cos(perp.z * 52.0 - t * 0.35);
  let gobo_b = sin((perp.x + perp.z) * 34.0 + t * 0.2);
  let gobo = smoothstep(-0.35, 0.55, gobo_a * 0.65 + gobo_b * 0.35);

  // Soft volumetric shadow cast by the central crystal prism!
  let prism_c = vec3f(0.0, 15.0 + 18.0 * sin(t * 0.7), 0.0);
  let to_prism = prism_c - beam.apex;
  let proj = dot(to_prism, dir_p);
  var shadow = 1.0;
  if (proj > 0.0 && proj < dist) {
    let closest = beam.apex + dir_p * proj;
    let d_prism = length(closest - prism_c);
    shadow = smoothstep(p_prism_size() * 0.52, p_prism_size() * 0.92, d_prism);
  }

  return cone * atten * (0.35 + 0.65 * gobo) * shadow;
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
  let u = hash11(fi * 0.677 + 0.9);
  let v = hash11(fi * 1.433 + 2.3);
  let w = hash11(fi * 2.113 + 3.7);
  let angle = u * TAU;
  let r = sqrt(v) * 330.0;
  let pos = vec3f(cos(angle) * r, (w - 0.5) * 450.0, sin(angle) * r);
  let vel = vec3f((u - 0.5) * 16.0, 6.0 + v * 10.0, (w - 0.5) * 16.0);
  particles_out[idx] = Particle(vec4f(pos, phase), vec4f(vel, 1.8 + hash11(fi * 3.3) * 3.0));
}

// ============================================================================
// PASS 1: Compute Atmospheric Chladni Dust Mote Simulation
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

  // Chladni harmonic standing-wave nodal attraction + gentle thermal swirl
  let k = 0.014;
  let wave = cos(pos.x * k * 2.0 + t * 0.25) * cos(pos.z * k * 2.0)
    + cos(pos.y * k * 1.5 - t * 0.18) * sin(pos.x * k);
  let grad = vec3f(
    -sin(pos.x * k * 2.0 + t * 0.25) * cos(pos.z * k * 2.0),
    -sin(pos.y * k * 1.5 - t * 0.18) * sin(pos.x * k),
    -cos(pos.x * k * 2.0 + t * 0.25) * sin(pos.z * k * 2.0)
  );
  let chladni_force = -wave * grad * 38.0;
  let swirl = swirl_field(pos * 0.75, t * 0.55) * 28.0;

  // Slow upward thermal drift
  let desired = chladni_force + swirl + vec3f(0.0, 9.0 + 6.0 * sin(phase * TAU + t), 0.0);
  vel = mix(vel, desired, clamp(dt * 2.0, 0.0, 1.0));
  pos += vel * dt;

  // Keep motes inside a rich cathedral volume
  if (pos.y > 260.0) { pos.y = -220.0; }
  if (pos.y < -230.0) { pos.y = 250.0; }
  let r_xz = length(pos.xz);
  if (r_xz > 360.0) {
    pos.x *= 350.0 / r_xz;
    pos.z *= 350.0 / r_xz;
    vel.x *= -0.5;
    vel.z *= -0.5;
  }

  particles_out[idx] = Particle(vec4f(pos, phase), vec4f(vel, size));
}

// ============================================================================
// PASS 2: Offscreen Particle HDR Rendering (Beam-aware Mie-illuminated motes!)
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
  let size = pt.vel.w;

  let t = frame.time * p_speed();

  // Evaluate how strongly this mote is lit by the 3 volumetric Tyndall beams!
  var beam_light = vec3f(0.0);
  var total_lit = 0.0;
  let view_dir = normalize(pos - frame.camera_position);
  for (var b = 0u; b < 3u; b++) {
    let beam = get_beam(b, t);
    let d = eval_beam_at(pos, beam, t);
    let mie = 0.5 + 2.8 * mie_phase(dot(view_dir, beam.dir), 0.62);
    beam_light += beam.color * d * mie;
    total_lit += d;
  }

  // Motes expand slightly & flare up brilliantly when crossing a Tyndall shaft
  let dynamic_size = size * (0.85 + clamp(total_lit * 1.4, 0.0, 1.8));
  let world_p = pos + frame.rightward * (corner.x * dynamic_size) + frame.upward * (corner.y * dynamic_size);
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

  let ambient_dust = vec3f(0.09, 0.12, 0.24) * (0.4 + 0.6 * sin(phase * 47.0 + t * 2.0));
  out.color = ambient_dust + beam_light * p_dust_glow() * 2.6;
  out.alpha = clamp(0.18 + total_lit * 0.85, 0.15, 0.95);
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) {
    discard;
  }
  let glow = exp(-d2 * 5.0);
  let a = glow * in.alpha;
  return vec4f(in.color * a, a);
}

// ============================================================================
// PASS 3: Optics Composite — Volumetric Tyndall Raymarch + Refractive Prism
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

@fragment
fn optics_frag(in: FullscreenOut) -> @location(0) vec4f {
  let t = frame.time * p_speed();
  let ray = compute_camera_ray(in.ndc);
  let base_particles = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;

  // Deep atmospheric cathedral backdrop
  let up = clamp(ray.dir.y * 0.5 + 0.5, 0.0, 1.0);
  var col = mix(vec3f(0.010, 0.012, 0.025), vec3f(0.022, 0.028, 0.055), up) + base_particles;

  // 1) Raymarch the central refractive crystal octahedron prism
  var prism_hit = false;
  var prism_t = 1e9;
  var t_p = max(ray.eye_offset * 0.15, 10.0);
  for (var i = 0u; i < 48u; i++) {
    let p = ray.origin + ray.dir * t_p;
    let d = prism_sdf(p, t);
    if (d < 0.4) {
      prism_hit = true;
      prism_t = t_p;
      break;
    }
    t_p += d;
    if (t_p > 1800.0) {
      break;
    }
  }

  if (prism_hit) {
    let hp = ray.origin + ray.dir * prism_t;
    let n = prism_normal(hp, t);
    let view_dir = -ray.dir;
    let ndotv = max(dot(n, view_dir), 0.0);
    let fresnel = fresnel_schlick(ndotv, 0.08);

    // Chromatic prism refraction of the lit dust motes behind it
    let offset = vec2f(dot(n, frame.rightward), -dot(n, frame.upward));
    let r = textureSampleLevel(scene_tex, scene_sampler, clamp(in.uv + offset * 0.095, vec2f(0.002), vec2f(0.998)), 0.0).r;
    let g = textureSampleLevel(scene_tex, scene_sampler, clamp(in.uv + offset * 0.070, vec2f(0.002), vec2f(0.998)), 0.0).g;
    let b = textureSampleLevel(scene_tex, scene_sampler, clamp(in.uv + offset * 0.045, vec2f(0.002), vec2f(0.998)), 0.0).b;
    let prism_refr = vec3f(r, g, b) * 1.65;

    let facet_hue = fract(0.12 + dot(n, vec3f(0.3, 0.6, 0.5)) * 0.6 + t * 0.06);
    let facet_glow = hsl_to_rgb(facet_hue, 0.85, 0.65) * (0.28 + 0.95 * pow(1.0 - ndotv, 2.2));
    let spec = pow(max(dot(n, normalize(vec3f(0.3, 0.85, 0.4) + view_dir)), 0.0), 72.0);

    col = mix(prism_refr + vec3f(0.04, 0.05, 0.09), facet_glow, clamp(fresnel + 0.22, 0.0, 1.0)) + vec3f(spec);
  }

  // 2) Volumetric Tyndall Light Shafts (28 dithered steps stopped at prism surface!)
  let dither = ign_dither(in.position.xy, frame.frame_index);
  let t_start = max(ray.eye_offset * 0.25, 20.0);
  let t_end = min(prism_t, t_start + 1050.0);
  let steps = 28u;
  let step_len = (t_end - t_start) / f32(steps);

  var volumetric = vec3f(0.0);
  if (step_len > 0.1) {
    for (var i = 0u; i < steps; i++) {
      let t_sample = t_start + (f32(i) + dither) * step_len;
      let sample_p = ray.origin + ray.dir * t_sample;
      for (var b = 0u; b < 3u; b++) {
        let beam = get_beam(b, t);
        let density = eval_beam_at(sample_p, beam, t);
        if (density > 0.0005) {
          let phase_val = 0.45 + 2.2 * mie_phase(dot(ray.dir, beam.dir), 0.55);
          volumetric += beam.color * density * phase_val * step_len * 0.0038;
        }
      }
    }
  }

  col += volumetric * p_beam_power();
  col = aces_tonemap(col);
  return vec4f(col, 1.0);
}
