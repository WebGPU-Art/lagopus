// Demo 4: Multi-Bounce Refraction & Reflection Chamber (折反万象腔)
// 40,000 orbital particles + 6 dielectric crystal spheres (entry/TIR/exit + 3-wavelength dispersion)
// enclosed inside a 14-face cuboctahedral mirror cavity with up to 10 real optical bounces!

#import optics::frame
#import optics::params
#import optics::math
#import optics::sdf
#import optics::volume

struct Particle {
  pos: vec4f, // xyz: world pos, w: phase
  vel: vec4f, // xyz: velocity, w: size
};

@group(1) @binding(0) var<storage, read> particles_in: array<Particle>;
@group(1) @binding(1) var<storage, read_write> particles_out: array<Particle>;
@group(2) @binding(0) var scene_sampler: sampler;
@group(2) @binding(1) var scene_tex: texture_2d<f32>;

struct CrystalSphere {
  center: vec3f,
  radius: f32,
  absorb: vec3f, // Beer-Lambert spectral absorption inside glass
  ior_bias: f32,
};

// 6 nested & orbiting dielectric crystal spheres (shared by particles & multi-bounce raytracer!)
fn get_crystal(idx: u32, t: f32) -> CrystalSphere {
  if (idx == 0u) {
    // Central grand diamond-sapphire crystal
    return CrystalSphere(
      vec3f(0.0, 12.0 * sin(t * 0.45), 0.0),
      78.0,
      vec3f(0.0022, 0.0014, 0.0006),
      0.0
    );
  }
  let k = f32(idx - 1u);
  let base_a = k * (TAU / 5.0) + t * 0.36;
  let tilt = sin(t * 0.52 + k * 1.25);
  let orbit_r = 148.0 + 22.0 * cos(t * 0.65 + k * 2.0);
  let c = vec3f(
    cos(base_a) * orbit_r,
    72.0 * tilt,
    sin(base_a) * orbit_r
  );
  let r = 38.0 + 8.0 * sin(k * 2.1 + t * 0.4);
  // Dichroic crystal tints (amber, emerald, sapphire, amethyst, rose)
  let tint_rgb = hsl_to_rgb(fract(k * 0.21 + 0.08), 0.75, 0.55);
  let absorb = (vec3f(1.0) - tint_rgb) * 0.0065;
  return CrystalSphere(c, r, absorb, (k - 2.0) * 0.03);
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
  let band = floor(phase * 3.0);
  let ang = fract(phase * 3.0) * TAU;
  let v = hash11(fi * 1.137 + 0.7);
  let w = hash11(fi * 1.913 + 2.3);
  let r = 120.0 + 75.0 * sin(ang * 2.0 + band * 2.094) + (v - 0.5) * 32.0;
  let pos = vec3f(cos(ang) * r, 95.0 * sin(ang * 1.5 + band * 2.094) + (w - 0.5) * 28.0, sin(ang) * r);
  let vel = vec3f(-sin(ang) * 70.0, (v - 0.5) * 35.0, cos(ang) * 70.0);
  particles_out[idx] = Particle(vec4f(pos, phase), vec4f(vel, 1.8 + hash11(fi * 2.7) * 2.4));
}

// ============================================================================
// PASS 1: Compute Orbital Ribbon Particles inside the Mirror Chamber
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

  // 3 intertwined Hopf/Lissajous orbital ribbons weaving through the crystals
  let band = floor(phase * 3.0);
  let u = fract(phase * 3.0) * TAU + t * (0.55 + band * 0.12);
  let target_r = 120.0 + 75.0 * sin(u * 2.0 + band * 2.094);
  let target_p = vec3f(
    cos(u) * target_r,
    95.0 * sin(u * 1.5 + band * 2.094 + t * 0.3),
    sin(u) * target_r
  );

  let pull = (target_p - pos) * 1.35;
  let curl = swirl_field(pos * 0.9, t * 0.75) * 48.0;
  vel = mix(vel, pull + curl, clamp(dt * 2.4, 0.0, 1.0));
  pos += vel * dt;

  // Elastic deflection off the 6 dielectric crystals
  for (var i = 0u; i < 6u; i++) {
    let cr = get_crystal(i, t);
    let to_p = pos - cr.center;
    let d = length(to_p);
    if (d < cr.radius + 4.0 && d > 0.001) {
      let n = to_p / d;
      pos = cr.center + n * (cr.radius + 4.0);
      vel = reflect(vel, n) * 0.85;
    }
  }

  // Keep inside mirror chamber radius (~300)
  let r_all = length(pos);
  if (r_all > 295.0) {
    let n = pos / r_all;
    pos = n * 295.0;
    vel = reflect(vel, -n) * 0.85;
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
  let v_dir = select(frame.upward, vel / speed, speed > 0.5);
  let side = normalize(cross(frame.forward, v_dir) + frame.rightward * 0.001);
  let stretch = 1.2 + clamp(speed * 0.022, 0.0, 3.6);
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

  let band = floor(phase * 3.0);
  let t = frame.time * 0.2;
  let hue = fract(0.52 + band * 0.27 + 0.08 * sin(phase * 17.0 + t));
  out.color = hsl_to_rgb(hue, 0.90, 0.58) * 0.58;
  out.alpha = 0.16;
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) {
    discard;
  }
  let glow = exp(-d2 * 4.5);
  let core = exp(-d2 * 16.0) * 0.65;
  let a = (glow + core) * in.alpha;
  return vec4f(in.color * a, a);
}

// ============================================================================
// PASS 3: Multi-Bounce Dielectric Refraction + TIR + 14-Face Mirror Chamber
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

// Evaluate mirror-chamber wall bevel glow & deep-bounce fractal portal aura
fn chamber_wall_glow(hit_p: vec3f, n: vec3f, facet_id: u32, bounce: u32, t: f32) -> vec3f {
  // Geometric seam highlight near edges of the cuboctahedral facets
  let p_abs = abs(hit_p) / 360.0;
  let edge_x = abs(p_abs.x - p_abs.y);
  let edge_y = abs(p_abs.y - p_abs.z);
  let edge_z = abs(p_abs.z - p_abs.x);
  let edge = exp(-min(edge_x, min(edge_y, edge_z)) * 22.0);
  let facet_hue = fract(f32(facet_id) * 0.071 + t * 0.03 + f32(bounce) * 0.06);
  var glow = hsl_to_rgb(facet_hue, 0.78, 0.55) * edge * 0.28;

  // Deep-bounce selective mirror-world: after 2+ bounces, reveal 4D Apollonian interference!
  if (bounce >= 2u) {
    let ap = apollonian_aura(hit_p * 0.55, t);
    let aura = exp(-ap.x * 4.5) * (0.35 + 0.65 * sin(ap.y * 10.0 + t * 1.4));
    let aura_hue = fract(0.56 + f32(bounce) * 0.11 + ap.y * 0.35);
    glow += hsl_to_rgb(aura_hue, 0.88, 0.60) * aura * 0.42;
  }
  return glow;
}

// Trace a full multi-bounce optical path (refraction + TIR + mirror chamber reflections)
// for a single spectral channel (ior_val). Returns accumulated RGB along this path.
fn trace_optical_path(
  ro_in: vec3f,
  rd_in: vec3f,
  ior_val: f32,
  max_bounces: u32,
  t: f32
) -> vec3f {
  var ro = ro_in;
  var rd = rd_in;
  var throughput = vec3f(1.0);
  var accum = vec3f(0.0);
  var refr_depth = 0u;
  var mirror_bounces = 0u;

  for (var step = 0u; step < max_bounces; step++) {
    var best_t = 1e9;
    var hit_kind = 0; // 0: none, 1: crystal sphere, 2: outer mirror chamber
    var hit_idx = 0u;
    var hit_n = vec3f(0.0, 1.0, 0.0);
    var hit_crystal = get_crystal(0u, t);

    // 1) Test all 6 dielectric crystal spheres (both entry t_near and exit t_far for inside rays!)
    for (var i = 0u; i < 6u; i++) {
      let cr = get_crystal(i, t);
      let hs = intersect_sphere(ro, rd, cr.center, cr.radius);
      if (hs.hit) {
        let cand_t = select(hs.t_far, hs.t_near, hs.t_near > 0.35);
        if (cand_t > 0.35 && cand_t < best_t) {
          best_t = cand_t;
          hit_kind = 1;
          hit_idx = i;
          hit_crystal = cr;
          let hp = ro + rd * cand_t;
          hit_n = normalize(hp - cr.center); // outward normal
        }
      }
    }

    // 2) Test enclosing 14-face cuboctahedral mirror chamber (radius 360)
    let cav = intersect_mirror_cavity(ro, rd, 360.0);
    if (cav.hit && cav.t < best_t) {
      best_t = cav.t;
      hit_kind = 2;
      hit_idx = cav.facet_id;
      hit_n = cav.inward_normal;
    }

    if (hit_kind == 0) {
      break;
    }

    let hit_p = ro + rd * best_t;

    if (hit_kind == 1) {
      // Dielectric Crystal Interaction: Entry Refraction / Internal TIR / Exit Refraction!
      let dstep = step_dielectric(rd, hit_n, ior_val + hit_crystal.ior_bias);

      if (!dstep.entering) {
        // Ray traveled inside the crystal -> apply Beer-Lambert spectral crystal absorption
        let atten = exp(-hit_crystal.absorb * best_t);
        throughput *= atten;
      }

      // Specular highlight & Fresnel rim contribution at crystal interface
      let view_dir = -rd;
      let l1 = normalize(vec3f(0.45, 0.78, 0.42));
      let spec = pow(max(dot(dstep.face_normal, normalize(l1 + view_dir)), 0.0), 96.0);
      let rim_hue = fract(0.54 + f32(hit_idx) * 0.16 + f32(refr_depth) * 0.12 + t * 0.05);
      let rim = hsl_to_rgb(rim_hue, 0.88, 0.62) * pow(1.0 - max(dot(dstep.face_normal, view_dir), 0.0), 3.0);

      // Combine screen-space particles with true 360-degree 3D Radiance Volume march!
      let sample_uv = clamp(world_to_uv(hit_p + dstep.dir * 160.0), vec2f(0.002), vec2f(0.998));
      let raw_p = textureSampleLevel(scene_tex, scene_sampler, sample_uv, 0.0).rgb;
      let vol_p = march_radiance_volume(hit_p, dstep.dir, 260.0);
      let soft_p = (raw_p / (vec3f(1.0) + raw_p * 0.55)) * 0.65 + vol_p * 0.85;

      if (dstep.refracted) {
        // Transmit into/out of crystal, plus subtle Fresnel glint
        accum += throughput * (rim * 0.32 + vec3f(spec * 0.85) + soft_p * 0.24);
        throughput *= mix(vec3f(0.94), vec3f(0.86, 0.92, 1.0), dstep.fresnel);
        ro = hit_p + dstep.dir * 0.6;
        rd = dstep.dir;
        refr_depth += 1u;
      } else {
        // Total Internal Reflection (TIR)! Sparkling trapped internal bounce!
        accum += throughput * (rim * 0.45 + vec3f(spec * 0.6) + soft_p * 0.35);
        throughput *= vec3f(0.92, 0.95, 1.0);
        ro = hit_p + dstep.face_normal * 0.6;
        rd = dstep.dir;
        refr_depth += 1u;
      }
    } else {
      // Hit 14-face Cuboctahedral Mirror Chamber Wall: sample true 3D Radiance Volume along reflected ray!
      let refl_dir = reflect(rd, hit_n);
      let sample_uv = clamp(world_to_uv(hit_p + refl_dir * 220.0), vec2f(0.002), vec2f(0.998));
      let raw_p = textureSampleLevel(scene_tex, scene_sampler, sample_uv, 0.0).rgb;
      let vol_p = march_radiance_volume(hit_p, refl_dir, 360.0);
      let soft_p = (raw_p / (vec3f(1.0) + raw_p * 0.6)) * 0.55 + vol_p * 0.95;

      let wall_emit = chamber_wall_glow(hit_p, hit_n, hit_idx, mirror_bounces, t);
      // Slight tint shift per mirror bounce creates rich depth layering
      let mirror_reflectivity = select(vec3f(0.74, 0.78, 0.86), vec3f(0.68, 0.75, 0.84), mirror_bounces > 3u);
      accum += throughput * (wall_emit + soft_p * 0.36);
      throughput *= mirror_reflectivity;

      ro = hit_p + hit_n * 0.6;
      rd = refl_dir;
      mirror_bounces += 1u;
    }

    if (max(throughput.r, max(throughput.g, throughput.b)) < 0.035) {
      break;
    }
  }

  return accum;
}

@fragment
fn optics_frag(in: FullscreenOut) -> @location(0) vec4f {
  let t = frame.time * p_speed();
  let base_ior = p_ior();
  let disp = p_dispersion();
  let max_bounces = u32(clamp(p_bounces(), 4.0, 12.0));

  let ray = compute_camera_ray(in.ndc);
  let raw_particles = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;
  let direct_particles = raw_particles / (vec3f(1.0) + raw_particles * 0.45);

  // Check if primary ray hits any crystal first to enable full 3-wavelength dispersion tracing
  var hits_crystal = false;
  for (var i = 0u; i < 6u; i++) {
    let cr = get_crystal(i, t);
    let hs = intersect_sphere(ray.origin, ray.dir, cr.center, cr.radius);
    if (hs.hit && hs.t_near > 0.35) {
      hits_crystal = true;
      break;
    }
  }

  var col = vec3f(0.0);
  if (hits_crystal) {
    // True 3-wavelength chromatic multi-bounce tracing (R, G, B diverge through crystals & mirrors!)
    let col_r = trace_optical_path(ray.origin, ray.dir, base_ior - disp * 0.09, max_bounces, t).r;
    let col_g = trace_optical_path(ray.origin, ray.dir, base_ior, max_bounces, t).g;
    let col_b = trace_optical_path(ray.origin, ray.dir, base_ior + disp * 0.11, max_bounces, t).b;
    col = vec3f(col_r, col_g, col_b) + direct_particles * 0.25;
  } else {
    // Multi-bounce mirror chamber reflections (up to 10 bounces, can still enter crystals after bouncing!)
    let chamber_col = trace_optical_path(ray.origin, ray.dir, base_ior, max_bounces, t);
    col = vec3f(0.010, 0.014, 0.032) + chamber_col + direct_particles * 0.72;
  }

  col = aces_tonemap(col);
  return vec4f(col, 1.0);
}
