// Demo 6: Mesh Surface Nebula Flow (雕塑星云流)
// 48,000 GPU particles uniformly sampled onto any imported .glb/.obj/.stl mesh via 16-step CDF binary search,
// swirling tangentially across the sculpture contours and lifting off into luminous nebula wisps!

#import optics::frame
#import optics::params
#import optics::math
#import optics::sdf
#import optics::mesh

struct Particle {
  pos: vec4f, // xyz: world pos, w: phase / life
  vel: vec4f, // xyz: velocity, w: size
};

@group(1) @binding(0) var<storage, read> particles_in: array<Particle>;
@group(1) @binding(1) var<storage, read_write> particles_out: array<Particle>;
@group(2) @binding(0) var scene_sampler: sampler;
@group(2) @binding(1) var scene_tex: texture_2d<f32>;

// ============================================================================
// STAGE 0: GPU Mesh-Surface CDF Initialization
// ============================================================================
@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  let count = arrayLength(&particles_out);
  if (idx >= count) {
    return;
  }
  let fi = f32(idx);
  let u_cdf = hash11(fi * 0.6180339 + 0.13);
  let u1 = hash11(fi * 1.3247179 + 0.71);
  let u2 = hash11(fi * 1.7548776 + 1.93);
  let s = sample_mesh_surface(u_cdf, u1, u2, true);

  let phase = fract(fi / f32(count) + u1 * 0.3);
  let size = 1.6 + hash11(fi * 2.718) * 2.2;
  particles_out[idx] = Particle(vec4f(s.pos, phase), vec4f(s.normal * 18.0, size));
}

// ============================================================================
// STAGE 1: Compute Adhesion + Tangential Curl Drift + Periodic Re-Coalescence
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
  var phase = pt.pos.w;
  var vel = pt.vel.xyz;
  let size = pt.vel.w;

  let speed = p_speed();
  let t = frame.time * speed;
  let dt = clamp(frame.dt, 0.001, 0.033) * speed;

  // Deterministic anchor point on the rotating mesh surface for this particle
  let fi = f32(idx);
  let u_cdf = hash11(fi * 0.6180339 + 0.13);
  let u1 = hash11(fi * 1.3247179 + 0.71);
  let u2 = hash11(fi * 1.7548776 + 1.93);
  let anchor = sample_mesh_surface(u_cdf, u1, u2, true);

  // Breathing dispersion cycle: particles cling to the sculpture, then lift into swirling nebula
  let disperse = p_disperse();
  let wave = 0.5 + 0.5 * sin(t * 0.55 + phase * TAU);
  let lift_amount = disperse * pow(wave, 2.0);

  let curl = swirl_field(pos * 1.15, t * 0.85);
  let tangent_flow = cross(anchor.normal, curl);

  let target_pos = anchor.pos + anchor.normal * (lift_amount * 75.0) + curl * (lift_amount * 55.0);
  let pull = (target_pos - pos) * p_adhesion();
  let desired = pull + tangent_flow * (45.0 + lift_amount * 65.0) + vec3f(0.0, lift_amount * 22.0, 0.0);

  vel = mix(vel, desired, clamp(dt * 3.0, 0.0, 1.0));
  pos += vel * dt;

  particles_out[idx] = Particle(vec4f(pos, phase), vec4f(vel, size));
}

// ============================================================================
// STAGE 3: Offscreen HDR Nebula Particle Rendering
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
  let stretch = 1.15 + clamp(speed * 0.018, 0.0, 3.0);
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

  let hue = fract(0.76 - clamp(speed * 0.003, 0.0, 0.35) + 0.14 * sin(phase * 15.0 + frame.time * 0.3));
  out.color = hsl_to_rgb(hue, 0.92, 0.60) * 0.56;
  out.alpha = 0.15;
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) {
    discard;
  }
  let glow = exp(-d2 * 4.8) + exp(-d2 * 18.0) * 0.55;
  let a = glow * in.alpha;
  return vec4f(in.color * a, a);
}

// ============================================================================
// STAGE 4: Ghost Crystal Core + Mipmap Nebula Halo Composite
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
  let bg = mix(vec3f(0.010, 0.008, 0.024), vec3f(0.024, 0.018, 0.052), up);

  // Combine sharp particles (mip 0) + soft blooming nebula halo (mip 2 & 3)!
  let sharp = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;
  let bloom = textureSampleLevel(scene_tex, scene_sampler, in.uv, 2.2).rgb * 0.65
    + textureSampleLevel(scene_tex, scene_sampler, in.uv, 3.0).rgb * 0.45;
  let combined_p = (sharp + bloom * p_bloom()) / (vec3f(1.0) + (sharp + bloom) * 0.42);
  var col = bg + combined_p;

  // Subtle translucent ghost-crystal silhouette of the underlying sculpture
  let id_info = textureSampleLevel(mesh_id_tex, scene_sampler, in.uv, 0.0);
  if (id_info.a > 0.5) {
    let front_nd = textureSampleLevel(mesh_front_tex, scene_sampler, in.uv, 0.0);
    let n = normalize(front_nd.xyz + vec3f(0.0, 0.0001, 0.0));
    let ndotv = max(dot(n, -ray.dir), 0.0);
    let rim = pow(1.0 - ndotv, 3.0);
    let ghost_hue = fract(0.62 + rim * 0.35 + t * 0.05);
    col += hsl_to_rgb(ghost_hue, 0.85, 0.65) * rim * 0.55;
  }

  col = aces_tonemap(col);
  return vec4f(col, 1.0);
}
