// Demo: Modified Apollonian Infinite Cathedral Flythrough (Shadertoy-inspired Artistic 3D Fractal)
// Category: APOL-VR (VR180-Optimized Infinite Spatial Fractal)
// Combines modified Apollonian sphere-inversion, artistic sinusoidal domain twist, a carved central nave
// for comfortable 90fps VR180 flight, gilded bronze-obsidian architecture, and glowing orbit-trap conduits.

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
  let a = hash11(fi * 1.37) * TAU;
  let r = 28.0 + hash11(fi * 2.71) * 145.0;
  let z = 300.0 - hash11(fi * 3.91) * 1400.0;
  particles_out[idx] = Particle(
    vec4f(r * cos(a), r * sin(a), z, hash11(fi * 5.13)),
    vec4f(0.0, 0.0, 48.0 + hash11(fi * 6.41) * 65.0, 0.9 + hash11(fi * 7.83) * 1.6)
  );
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  var p = pt.pos.xyz;
  // Gentle forward ember drift toward the viewer matching the infinite cathedral glide
  p.z += pt.vel.z * dt;
  let sw = rot2(p.xy, dt * 0.12);
  p.x = sw.x;
  p.y = sw.y;
  if (p.z > 420.0) {
    let fi = f32(idx) + fract(frame.time) * 29.0;
    let a = hash11(fi * 1.63) * TAU;
    let r = 32.0 + hash11(fi * 2.89) * 140.0;
    p = vec3f(r * cos(a), r * sin(a), -1100.0 + hash11(fi * 4.17) * 200.0);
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
  out.color = mix(vec3f(1.0, 0.72, 0.28), vec3f(0.24, 0.88, 1.0), pt.pos.w) * 0.55;
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) { discard; }
  let g = exp(-d2 * 4.5);
  return vec4f(in.color * g, g * 0.45);
}

// Gentle winding cathedral nave centerline so the VR180 viewer glides comfortably without hitting walls
fn nave_path(z: f32) -> vec2f {
  return vec2f(sin(z * 0.32) * 0.34, cos(z * 0.24) * 0.22);
}

struct ApolCathedralHit {
  dist: f32,
  trap_rail: f32,
  trap_arch: f32,
};

fn apol_cathedral_de(p_world: vec3f) -> ApolCathedralHit {
  let world_scale = 230.0;
  let fly_z = frame.time * 0.32 * p_speed();
  var q = p_world / world_scale;
  q.z -= fly_z;

  // Offset around the smooth cathedral centerline & apply gentle architectural twist
  let center = nave_path(q.z);
  let rel_xy = q.xy - center;
  let tunnel_r = length(rel_xy);
  let twist_ang = q.z * 0.14 * p_twist();
  let tw = rot2(rel_xy, twist_ang);
  var p = vec3f(tw.x, tw.y, q.z);

  // Modified Apollonian folding loop with artistic box/offset modulation (Shadertoy hybrid style)
  let fold_k = p_fold_scale();
  let morph = 0.08 * sin(frame.time * 0.25 * p_speed()) * p_morph();
  var s: f32 = 1.0;
  var trap_rail: f32 = 1e5;
  var trap_arch: f32 = 1e5;

  for (var i = 0u; i < 8u; i++) {
    // Periodic lattice fold
    p = -1.0 + 2.0 * fract(0.5 * p + 0.5);
    // Subtle artistic offset breaks strict symmetry into gothic-sci-fi ribs
    p.x += morph;
    let r2 = dot(p, p);
    let k = fold_k / clamp(r2, 0.14, 1.05);
    p *= k;
    s *= k;
    // Orbit traps for glowing cyan conduits & gilded arches
    trap_rail = min(trap_rail, abs(p.x) + abs(p.y));
    trap_arch = min(trap_arch, r2);
  }

  // Hybrid cross-vault + Apollonian lace distance estimator
  let d_lace = (length(p.xz) - 0.18) / max(s, 1.0);
  let d_rib = (min(length(p.xy), length(p.yz)) - 0.14) / max(s, 1.0);
  let raw_d = min(d_lace, d_rib * 1.15) * 0.72;

  // Smoothly carve the central VR180 nave corridor (radius ~0.46) so walls frame the entire 180° view
  let carve = 0.46 - tunnel_r;
  let final_d = max(raw_d, carve);

  return ApolCathedralHit(
    final_d * world_scale,
    clamp(trap_rail, 0.0, 2.0),
    clamp(trap_arch, 0.0, 2.0)
  );
}

fn apol_cathedral_normal(p: vec3f) -> vec3f {
  let e = vec2f(0.85, -0.85);
  return normalize(
    e.xyy * apol_cathedral_de(p + e.xyy).dist +
    e.yyx * apol_cathedral_de(p + e.yyx).dist +
    e.yxy * apol_cathedral_de(p + e.yxy).dist +
    e.xxx * apol_cathedral_de(p + e.xxx).dist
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

  // Deep atmospheric sanctuary fog color
  let fog_col = vec3f(0.014, 0.024, 0.048);

  var t: f32 = 12.0;
  var hit = false;
  var last = ApolCathedralHit(999.0, 1.0, 1.0);
  var conduit_glow: f32 = 0.0;

  for (var s = 0u; s < 96u; s++) {
    let p = ray.origin + ray.dir * t;
    last = apol_cathedral_de(p);
    // Volumetric glow along the glowing fractal creases
    conduit_glow += exp(-abs(last.dist) * 0.065) * (0.008 + 0.016 * exp(-last.trap_rail * 3.5));
    if (last.dist < 0.55) {
      hit = true;
      break;
    }
    t += clamp(last.dist * 0.80, 0.65, 42.0);
    if (t > 1850.0) { break; }
  }

  var col = fog_col + vec3f(0.18, 0.62, 0.92) * conduit_glow * 0.45 * p_glow();
  if (hit) {
    let p = ray.origin + ray.dir * t;
    let n = apol_cathedral_normal(p);
    let v = -ray.dir;

    // Dual moving nave lantern lights ahead of the viewer
    let l1 = normalize(vec3f(0.45, 0.68, 0.58));
    let l2 = normalize(vec3f(-0.65, -0.35, 0.68));
    let diff1 = max(dot(n, l1), 0.0);
    let diff2 = max(dot(n, l2), 0.0);
    let spec = pow(max(dot(n, normalize(l1 + v)), 0.0), 48.0);
    let fres = fresnel_schlick(max(dot(n, v), 0.0), 0.12);

    let ao = clamp(
      0.28 + 0.38 * (apol_cathedral_de(p + n * 6.0).dist / 6.0)
           + 0.34 * (apol_cathedral_de(p + n * 18.0).dist / 18.0),
      0.12, 1.0
    );

    // Gilded bronze + dark slate-obsidian architecture + glowing cyan/gold fractal seams
    let obsidian = vec3f(0.09, 0.11, 0.16);
    let bronze = vec3f(0.76, 0.56, 0.30);
    let alabaster = vec3f(0.84, 0.86, 0.90);
    let arch_t = smoothstep(0.18, 0.88, last.trap_arch);
    let base = mix(mix(obsidian, bronze, arch_t), alabaster, smoothstep(0.65, 1.0, arch_t) * 0.5);

    // Emissive energy rail running inside tight Apollonian folds
    let rail_mask = exp(-last.trap_rail * 4.5);
    let rail_col = mix(vec3f(0.18, 0.85, 1.0), vec3f(1.0, 0.72, 0.25), sin(p.z * 0.008 + frame.time * 0.5) * 0.5 + 0.5);

    let lit = base * (0.18 + 0.88 * diff1 + 0.36 * diff2) * ao
            + vec3f(1.0, 0.90, 0.74) * spec * 0.72
            + mix(vec3f(0.28, 0.72, 1.0), vec3f(1.0, 0.76, 0.38), arch_t) * fres * 0.55
            + rail_col * rail_mask * (0.95 * p_glow());

    let fog = exp(-max(t - 180.0, 0.0) * 0.00125);
    col = mix(fog_col, lit, fog) + vec3f(0.16, 0.56, 0.88) * conduit_glow * 0.28 * p_glow();
  }

  col += particles * 0.72;
  return vec4f(aces_tonemap(col), 1.0);
}
