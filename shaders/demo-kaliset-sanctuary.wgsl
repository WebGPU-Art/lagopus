// Demo: Kali's 3D KaliSet Alien Sanctuary Flythrough (Shadertoy-inspired Artistic Formula)
// Category: KALISET (Hand-Crafted Folding Megastructure)
// Uses Kali's famous experimental folding iteration p = abs(p)/dot(p,p) - c with dual-plane 3D rotations
// to sculpt infinite alien crystal-circuit temples surrounding the viewer in VR180.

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
  let r = 35.0 + hash11(fi * 2.53) * 155.0;
  let z = 320.0 - hash11(fi * 3.81) * 1400.0;
  particles_out[idx] = Particle(
    vec4f(r * cos(a), r * sin(a), z, hash11(fi * 4.97)),
    vec4f(0.0, 0.0, 42.0 + hash11(fi * 6.13) * 58.0, 0.9 + hash11(fi * 7.29) * 1.6)
  );
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  var p = pt.pos.xyz;
  p.z += pt.vel.z * dt;
  if (p.z > 420.0) {
    let fi = f32(idx) + fract(frame.time) * 19.0;
    let a = hash11(fi * 1.71) * TAU;
    let r = 35.0 + hash11(fi * 2.93) * 150.0;
    p = vec3f(r * cos(a), r * sin(a), -1080.0 + hash11(fi * 3.47) * 180.0);
  }
  pt.pos = vec4f(p, pt.pos.w);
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
  out.color = mix(vec3f(0.95, 0.45, 0.78), vec3f(0.32, 0.92, 0.98), pt.pos.w) * 0.55;
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) { discard; }
  let g = exp(-d2 * 4.5);
  return vec4f(in.color * g, g * 0.45);
}

struct KaliHit {
  dist: f32,
  trap_seam: f32,
  trap_facet: f32,
};

fn kaliset_de(p_world: vec3f) -> KaliHit {
  let world_scale = 240.0;
  let t = frame.time * 0.28 * p_speed();
  var q = p_world / world_scale;
  q.z -= t;

  let path_xy = vec2f(sin(q.z * 0.26) * 0.28, cos(q.z * 0.21) * 0.18);
  let tunnel_r = length(q.xy - path_xy);

  // Domain repetition creates an endless alien megastructure canyon in all 3 axes
  let cell = 2.4;
  var p = vec3f(
    (q.x - cell * round(q.x / cell)),
    (q.y - cell * round(q.y / cell)),
    (q.z - cell * round(q.z / cell))
  );

  let julia_c = vec3f(
    p_kali_x() + 0.04 * sin(t * 0.5),
    p_kali_y() + 0.04 * cos(t * 0.4),
    p_kali_z()
  );
  let rot_a = p_fold_angle() + 0.08 * sin(t * 0.35);

  var scale: f32 = 1.0;
  var trap_seam: f32 = 1e5;
  var trap_facet: f32 = 0.0;

  for (var i = 0u; i < 9u; i++) {
    p = abs(p);
    let r2 = clamp(dot(p, p), 0.14, 1.35);
    let inv = 1.0 / r2;
    p = p * inv - julia_c;
    scale *= inv;

    // Dual-plane 3D rotation gives KaliSet its iconic crystalline circuit-cathedral facets
    let r_xy = rot2(p.xy, rot_a);
    p.x = r_xy.x;
    p.y = r_xy.y;
    let r_yz = rot2(p.yz, rot_a * 0.62);
    p.y = r_yz.x;
    p.z = r_yz.y;

    trap_seam = min(trap_seam, min(abs(p.x), min(abs(p.y), abs(p.z))));
    trap_facet += exp(-abs(p.x - p.y) * 4.0) * 0.14;
  }

  let raw_d = (length(p) - 0.32) / max(scale, 1.0);
  // Carve comfortable central VR180 corridor
  let carve = 0.50 - tunnel_r;
  let final_d = max(raw_d * 0.72, carve);

  return KaliHit(
    final_d * world_scale,
    clamp(trap_seam, 0.0, 1.5),
    clamp(trap_facet, 0.0, 1.2)
  );
}

fn kaliset_normal(p: vec3f) -> vec3f {
  let e = vec2f(0.85, -0.85);
  return normalize(
    e.xyy * kaliset_de(p + e.xyy).dist +
    e.yyx * kaliset_de(p + e.yyx).dist +
    e.yxy * kaliset_de(p + e.yxy).dist +
    e.xxx * kaliset_de(p + e.xxx).dist
  );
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
  let fog_col = vec3f(0.018, 0.012, 0.038);

  var t: f32 = 12.0;
  var hit = false;
  var last = KaliHit(999.0, 1.0, 0.0);
  var seam_glow: f32 = 0.0;

  for (var s = 0u; s < 96u; s++) {
    let p = ray.origin + ray.dir * t;
    last = kaliset_de(p);
    seam_glow += exp(-abs(last.dist) * 0.06) * (0.007 + 0.018 * exp(-last.trap_seam * 6.0));
    if (last.dist < 0.55) {
      hit = true;
      break;
    }
    t += clamp(last.dist * 0.78, 0.65, 42.0);
    if (t > 1850.0) { break; }
  }

  var col = fog_col + vec3f(0.55, 0.28, 0.92) * seam_glow * 0.42 * p_glow();
  if (hit) {
    let p = ray.origin + ray.dir * t;
    let n = kaliset_normal(p);
    let v = -ray.dir;

    let l1 = normalize(vec3f(0.55, 0.72, 0.48));
    let l2 = normalize(vec3f(-0.68, -0.25, 0.68));
    let diff1 = max(dot(n, l1), 0.0);
    let diff2 = max(dot(n, l2), 0.0);
    let spec = pow(max(dot(n, normalize(l1 + v)), 0.0), 64.0);
    let fres = fresnel_schlick(max(dot(n, v), 0.0), 0.16);

    let ao = clamp(
      0.26 + 0.40 * (kaliset_de(p + n * 6.0).dist / 6.0)
           + 0.34 * (kaliset_de(p + n * 18.0).dist / 18.0),
      0.12, 1.0
    );

    // Chrome-indigo monoliths + iridescent rose-violet & electric-cyan circuit veins
    let slate = vec3f(0.10, 0.12, 0.22);
    let silver = vec3f(0.74, 0.80, 0.92);
    let amethyst = vec3f(0.58, 0.32, 0.88);
    let base = mix(mix(slate, amethyst, clamp(last.trap_facet, 0.0, 1.0)), silver, fres * 0.45);

    let seam_mask = exp(-last.trap_seam * 7.5);
    let seam_col = mix(vec3f(0.24, 0.92, 1.0), vec3f(1.0, 0.56, 0.32), smoothstep(0.2, 0.9, last.trap_facet));

    let lit = base * (0.18 + 0.86 * diff1 + 0.38 * diff2) * ao
            + vec3f(0.95, 0.96, 1.0) * spec * 0.82
            + mix(vec3f(0.32, 0.82, 1.0), vec3f(0.95, 0.48, 0.82), last.trap_facet) * fres * 0.65
            + seam_col * seam_mask * (1.05 * p_glow());

    let fog = exp(-max(t - 180.0, 0.0) * 0.00125);
    col = mix(fog_col, lit, fog) + vec3f(0.45, 0.26, 0.85) * seam_glow * 0.26 * p_glow();
  }

  col += particles * 0.72;
  return vec4f(aces_tonemap(col), 1.0);
}
