// Demo 5: Refractive Crystal Sculpture (晶雕色散)
// Dual-Face Thickness G-Buffer refractive crystal (default procedural TorusKnot + drag/drop .glb/.obj/.stl)
// + 36,000 orbiting iridescent particles + 4-level HDR Mipmap frosted refraction + Beer-Lambert absorption!

#import optics::frame
#import optics::params
#import optics::math
#import optics::sdf
#import optics::mesh

struct Particle {
  pos: vec4f, // xyz: world pos, w: phase
  vel: vec4f, // xyz: velocity, w: size
};

@group(1) @binding(0) var<storage, read> particles_in: array<Particle>;
@group(1) @binding(1) var<storage, read_write> particles_out: array<Particle>;
@group(2) @binding(0) var scene_sampler: sampler;
@group(2) @binding(1) var scene_tex: texture_2d<f32>;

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
  let u = hash11(fi * 0.731 + 1.1);
  let v = hash11(fi * 1.193 + 2.7);
  let w = hash11(fi * 1.971 + 4.3);

  let angle = u * TAU;
  let r = 145.0 + sqrt(v) * 210.0;
  let y = (w - 0.5) * 240.0;
  let pos = vec3f(cos(angle) * r, y, sin(angle) * r);
  let vel = vec3f(-sin(angle) * 65.0, (v - 0.5) * 20.0, cos(angle) * 65.0);
  let size = 1.9 + hash11(fi * 2.31) * 2.6;

  particles_out[idx] = Particle(vec4f(pos, phase), vec4f(vel, size));
}

// ============================================================================
// STAGE 1: Compute Orbital Particle Halo around the Sculpture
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

  let speed = p_speed();
  let t = frame.time * speed;
  let dt = clamp(frame.dt, 0.001, 0.033) * speed;

  let dist = max(length(pos), 1.0);
  let dir = pos / dist;
  let xz_len = max(length(pos.xz), 1.0);
  let spin = vec3f(-pos.z / xz_len, 0.0, pos.x / xz_len);

  let target_r = 165.0 + 165.0 * fract(phase * 5.3);
  let wave_y = sin(atan2(pos.z, pos.x) * 3.0 + t * 0.7 + phase * TAU) * 95.0;
  let desired = spin * 82.0
    + (target_r - dist) * dir * 1.15
    + vec3f(0.0, (wave_y - pos.y) * 0.9, 0.0)
    + swirl_field(pos * 0.85, t * 0.65) * 38.0;

  vel = mix(vel, desired, clamp(dt * 2.2, 0.0, 1.0));
  pos += vel * dt;

  particles_out[idx] = Particle(vec4f(pos, phase), vec4f(vel, size));
}

// ============================================================================
// STAGE 3: Offscreen HDR Particle Rendering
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
  let stretch = 1.2 + clamp(speed * 0.022, 0.0, 3.2);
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

  let hue = fract(0.54 + 0.32 * sin(phase * 13.0 + frame.time * 0.25) + pos.y * 0.0012);
  out.color = hsl_to_rgb(hue, 0.90, 0.60) * 0.68;
  out.alpha = 0.19;
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) {
    discard;
  }
  let glow = exp(-d2 * 4.5) + exp(-d2 * 16.0) * 0.6;
  let a = glow * in.alpha;
  return vec4f(in.color * a, a);
}

// ============================================================================
// STAGE 4: Dual-Face Crystal Mesh Refraction Composite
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

  let up = clamp(ray.dir.y * 0.5 + 0.5, 0.0, 1.0);
  let bg = mix(vec3f(0.012, 0.014, 0.032), vec3f(0.025, 0.042, 0.088), up);
  let raw_particles = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;
  let soft_particles = raw_particles / (vec3f(1.0) + raw_particles * 0.45);
  var col = bg + soft_particles;

  // Shade imported / procedural Mesh with dual-face thickness refraction, TIR & frosted mipmap!
  let absorb = vec3f(0.45, 0.18, 0.06) * p_absorption();
  let mesh_hit = shade_refractive_mesh(
    in.uv,
    ray.origin,
    ray.dir,
    p_ior(),
    p_dispersion(),
    p_roughness(),
    absorb,
    t
  );

  if (mesh_hit.hit) {
    col = mesh_hit.color + soft_particles * 0.18;
  }

  col = aces_tonemap(col);
  return vec4f(col, 1.0);
}
