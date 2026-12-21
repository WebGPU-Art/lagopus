// Demo 8: 3D Luminous Particle Ribbon Trails + 3D Radiance Volume Reflections (立体光丝)
// 2,048 continuous 3D ribbons x 24 history segments = 49,152 GPU-simulated trail nodes
// + central dispersive crystal sphere reflecting true 360-degree 3D Radiance Volume!

#import optics::frame
#import optics::params
#import optics::math
#import optics::sdf
#import optics::volume

const SEGMENTS: u32 = 24u;

struct Particle {
  pos: vec4f, // xyz: world pos, w: ribbon phase
  vel: vec4f, // xyz: velocity, w: ribbon width
};

@group(1) @binding(0) var<storage, read> particles_in: array<Particle>;
@group(1) @binding(1) var<storage, read_write> particles_out: array<Particle>;
@group(2) @binding(0) var scene_sampler: sampler;
@group(2) @binding(1) var scene_tex: texture_2d<f32>;

// ============================================================================
// STAGE 0: GPU Ribbon Ring-Buffer Initialization
// ============================================================================
@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  let count = arrayLength(&particles_out);
  if (idx >= count) {
    return;
  }
  let rid = idx / SEGMENTS;
  let seg = idx % SEGMENTS;
  let fr = f32(rid);
  let phase = fr / f32(max(1u, count / SEGMENTS));

  let a = hash11(fr * 0.713 + 0.2) * TAU - f32(seg) * 0.035;
  let elev = (hash11(fr * 1.437 + 1.1) - 0.5) * 180.0;
  let r = 115.0 + hash11(fr * 2.191 + 2.9) * 155.0;
  let pos = vec3f(cos(a) * r, elev + sin(a * 2.0 + phase * TAU) * 35.0, sin(a) * r);
  let vel = vec3f(-sin(a) * 110.0, cos(a * 2.0) * 30.0, cos(a) * 110.0);
  let width = 1.6 + hash11(fr * 3.17) * 2.0;

  particles_out[idx] = Particle(vec4f(pos, phase), vec4f(vel, width));
}

// ============================================================================
// STAGE 1: Compute 3D Ribbon Head Vortex + History Trail Propagation
// ============================================================================
@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  let count = arrayLength(&particles_in);
  if (idx >= count) {
    return;
  }

  let seg = idx % SEGMENTS;
  let pt = particles_in[idx];
  var pos = pt.pos.xyz;
  let phase = pt.pos.w;
  var vel = pt.vel.xyz;
  let width = pt.vel.w;

  let speed = p_speed();
  let t = frame.time * speed;
  let dt = clamp(frame.dt, 0.001, 0.033) * speed;

  if (seg == 0u) {
    // Ribbon head: 3D/4D knotted orbital stream weaving around the central crystal
    let r = max(length(pos), 1.0);
    let dir = pos / r;
    let xz_len = max(length(pos.xz), 1.0);
    let spin = vec3f(-pos.z / xz_len, 0.0, pos.x / xz_len);

    let target_r = 128.0 + 135.0 * fract(phase * 4.7) + 28.0 * sin(t * 0.7 + phase * TAU);
    let wave_y = sin(atan2(pos.z, pos.x) * 3.0 + t * 0.85 + phase * TAU) * 110.0;
    let swirl = swirl_field(pos * 0.9, t * 0.85) * (58.0 * p_turbulence());

    let desired = spin * 135.0
      + (target_r - r) * dir * 1.6
      + vec3f(0.0, (wave_y - pos.y) * 1.25, 0.0)
      + swirl;

    vel = mix(vel, desired, clamp(dt * 3.2, 0.0, 1.0));
    pos += vel * dt;

    // Deflect around central crystal sphere (radius 74)
    let r_now = length(pos);
    if (r_now < 78.0 && r_now > 0.001) {
      let n = pos / r_now;
      pos = n * 78.0;
      vel = reflect(vel, n) * 0.9;
    }
    particles_out[idx] = Particle(vec4f(pos, phase), vec4f(vel, width));
  } else {
    // Trail segment smoothly follows its predecessor in 3D space
    let prev = particles_in[idx - 1u];
    let follow = clamp(dt * 28.0, 0.25, 0.92);
    let next_pos = mix(pos, prev.pos.xyz, follow);
    let seg_vel = (prev.pos.xyz - pos) / max(dt, 0.005);
    particles_out[idx] = Particle(vec4f(next_pos, phase), vec4f(seg_vel, width));
  }
}

// ============================================================================
// STAGE 3: Continuous 3D Ribbon Quad Rendering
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
  let seg = iid % SEGMENTS;
  if (seg == 0u) {
    out.position = vec4f(2.0, 2.0, 2.0, 1.0);
    out.local_uv = vec2f(0.0);
    out.color = vec3f(0.0);
    out.alpha = 0.0;
    return out;
  }

  let p0 = particles_in[iid - 1u].pos.xyz;
  let pt = particles_in[iid];
  let p1 = pt.pos.xyz;
  let seg_vec = p0 - p1;
  let seg_len = length(seg_vec);
  if (seg_len < 0.01 || seg_len > 140.0) {
    out.position = vec4f(2.0, 2.0, 2.0, 1.0);
    out.local_uv = vec2f(0.0);
    out.color = vec3f(0.0);
    out.alpha = 0.0;
    return out;
  }

  let t_head = 1.0 - f32(seg) / f32(SEGMENTS);
  let w = pt.vel.w * p_ribbon_width() * (0.25 + 0.95 * t_head);
  let dir = seg_vec / seg_len;
  let side = normalize(cross(frame.forward, dir) + frame.rightward * 0.001);

  // Quad connecting p1 (tail end of segment) to p0 (head end of segment)
  let corners = array<vec2f, 6>(
    vec2f(-1.0, 0.0), vec2f(1.0, 0.0), vec2f(-1.0, 1.0),
    vec2f(-1.0, 1.0), vec2f(1.0, 0.0), vec2f(1.0, 1.0)
  );
  let c = corners[vid % 6u];
  let base_p = mix(p1, p0, c.y);
  let world_p = base_p + side * (c.x * w);

  let proj = project_point(world_p);
  if (!proj.visible) {
    out.position = vec4f(2.0, 2.0, 2.0, 1.0);
    out.local_uv = vec2f(0.0);
    out.color = vec3f(0.0);
    out.alpha = 0.0;
    return out;
  }

  out.position = vec4f(proj.ndc, 1.0);
  out.local_uv = vec2f(c.x, c.y);

  let phase = pt.pos.w;
  let hue = fract(0.50 + phase * 0.45 + t_head * 0.14 + frame.time * 0.05);
  let head_boost = mix(0.45, 1.35, pow(t_head, 2.0));
  out.color = hsl_to_rgb(hue, 0.92, 0.60) * head_boost;
  out.alpha = (0.08 + 0.34 * pow(t_head, 1.5));
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  // Smooth glowing filament cross-section across ribbon width
  let core = exp(-in.local_uv.x * in.local_uv.x * 5.0);
  let a = core * in.alpha;
  return vec4f(in.color * a, a);
}

// ============================================================================
// STAGE 4: Central Crystal + 3D Radiance Volume 360-Degree Reflections
// ============================================================================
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
  let t = frame.time * p_speed();
  let ray = compute_camera_ray(in.ndc);

  let up = clamp(ray.dir.y * 0.5 + 0.5, 0.0, 1.0);
  let bg = mix(vec3f(0.008, 0.012, 0.028), vec3f(0.020, 0.032, 0.068), up);

  let sharp = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;
  let halo = textureSampleLevel(scene_tex, scene_sampler, in.uv, 2.0).rgb * 0.55;
  let ribbons = (sharp + halo) / (vec3f(1.0) + (sharp + halo) * 0.45);
  var col = bg + ribbons;

  // Central refractive crystal sphere sampling BOTH screen ribbons AND 360-deg 3D Radiance Volume!
  let hs = intersect_sphere(ray.origin, ray.dir, vec3f(0.0), 74.0);
  if (hs.hit && hs.t_near > 0.5) {
    let hp = ray.origin + ray.dir * hs.t_near;
    let n = normalize(hp);
    let view_dir = -ray.dir;
    let ndotv = max(dot(n, view_dir), 0.0);
    let fresnel = fresnel_schlick(ndotv, 0.06);

    let ior = p_ior();
    let disp = p_dispersion();
    let r_dir = refract(ray.dir, n, 1.0 / max(1.02, ior - disp * 0.09));
    let g_dir = refract(ray.dir, n, 1.0 / max(1.02, ior));
    let b_dir = refract(ray.dir, n, 1.0 / max(1.02, ior + disp * 0.11));

    let refr_r = march_radiance_volume(hp, r_dir, 300.0).r
      + textureSampleLevel(scene_tex, scene_sampler, clamp(world_to_uv(hp + r_dir * 160.0), vec2f(0.002), vec2f(0.998)), 0.4).r * 0.55;
    let refr_g = march_radiance_volume(hp, g_dir, 300.0).g
      + textureSampleLevel(scene_tex, scene_sampler, clamp(world_to_uv(hp + g_dir * 160.0), vec2f(0.002), vec2f(0.998)), 0.4).g * 0.55;
    let refr_b = march_radiance_volume(hp, b_dir, 300.0).b
      + textureSampleLevel(scene_tex, scene_sampler, clamp(world_to_uv(hp + b_dir * 160.0), vec2f(0.002), vec2f(0.998)), 0.4).b * 0.55;
    let refr = vec3f(refr_r, refr_g, refr_b);
    let soft_refr = refr / (vec3f(1.0) + refr * 0.45) * 1.45;

    // 360-degree 3D Radiance Volume mirror reflection (sees ribbons even behind the camera!)
    let refl_dir = reflect(ray.dir, n);
    let refl_vol = march_radiance_volume(hp, refl_dir, 320.0) * 1.35;

    let rim = hsl_to_rgb(fract(0.56 + (1.0 - ndotv) * 0.4 + t * 0.06), 0.9, 0.65) * pow(1.0 - ndotv, 2.5) * 1.1;
    let spec = pow(max(dot(n, normalize(vec3f(0.45, 0.8, 0.4) + view_dir)), 0.0), 80.0);

    col = mix(vec3f(0.02, 0.035, 0.08) + soft_refr, refl_vol, clamp(fresnel * 0.82, 0.0, 0.92))
      + rim + vec3f(spec) + ribbons * 0.22;
  }

  col = aces_tonemap(col);
  return vec4f(col, 1.0);
}
