// Demo: Hybrid Mandelbox + Menger KIFS Infinite Vault Corridor (Shadertoy-inspired)
// Category: KIFS-VR (Hybrid Box-Fold & Menger Architecture)
// Combines Mandelbox box+sphere folding with Menger cross-vault cutouts and warm ivory-ceramic + gold lighting.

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
  let a = hash11(fi * 1.43) * TAU;
  let r = 30.0 + hash11(fi * 2.67) * 140.0;
  let z = 300.0 - hash11(fi * 3.83) * 1400.0;
  particles_out[idx] = Particle(
    vec4f(r * cos(a), r * sin(a), z, hash11(fi * 5.21)),
    vec4f(0.0, 0.0, 38.0 + hash11(fi * 6.53) * 52.0, 0.9 + hash11(fi * 7.91) * 1.5)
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
    let fi = f32(idx) + fract(frame.time) * 23.0;
    let a = hash11(fi * 1.59) * TAU;
    let r = 30.0 + hash11(fi * 2.81) * 140.0;
    p = vec3f(r * cos(a), r * sin(a), -1060.0 + hash11(fi * 4.09) * 180.0);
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
  let sz = (0.0034 * pt.vel.w) / dist;
  out.position = vec4f(proj.ndc.xy + vec2f(c.x * sz * frame.viewport_ratio, c.y * sz), proj.ndc.z, 1.0);
  out.local_uv = c;
  out.color = mix(vec3f(1.0, 0.84, 0.48), vec3f(0.65, 0.85, 1.0), pt.pos.w) * 0.52;
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) { discard; }
  let g = exp(-d2 * 4.6);
  return vec4f(in.color * g, g * 0.42);
}

struct VaultHit {
  dist: f32,
  trap_gold: f32,
  trap_core: f32,
};

fn mandelbox_vault_de(p_world: vec3f) -> VaultHit {
  let world_scale = 230.0;
  let t = frame.time * 0.26 * p_speed();
  var q = p_world / world_scale;
  q.z -= t;

  let path_xy = vec2f(sin(q.z * 0.22) * 0.24, cos(q.z * 0.18) * 0.16);
  let tunnel_r = length(q.xy - path_xy);

  // Repeat infinitely in Z and XY
  let rep = 3.2;
  var p = vec3f(
    q.x - rep * round(q.x / rep),
    q.y - rep * round(q.y / rep),
    q.z - rep * round(q.z / rep)
  );
  let c_orig = p;

  let box_scale = p_box_scale();
  let min_r2 = p_min_r2();
  let fixed_r2 = 1.0;
  let fold_limit = 1.0 + 0.08 * sin(t * 0.4) * p_morph();

  var dr: f32 = 1.0;
  var trap_gold: f32 = 1e5;
  var trap_core: f32 = 1e5;

  for (var i = 0u; i < 8u; i++) {
    // Mandelbox box fold
    p = clamp(p, vec3f(-fold_limit), vec3f(fold_limit)) * 2.0 - p;

    // Mandelbox sphere fold
    let r2 = dot(p, p);
    if (r2 < min_r2) {
      let tmp = fixed_r2 / max(min_r2, 0.05);
      p *= tmp;
      dr *= tmp;
    } else if (r2 < fixed_r2) {
      let tmp = fixed_r2 / max(r2, 0.05);
      p *= tmp;
      dr *= tmp;
    }

    // Menger KIFS symmetry sort on alternate iterations for grand cathedral columns
    if ((i % 2u) == 1u) {
      p = abs(p);
      if (p.x < p.y) { let s = p.x; p.x = p.y; p.y = s; }
      if (p.y < p.z) { let s = p.y; p.y = p.z; p.z = s; }
    }

    p = p * box_scale + c_orig;
    dr = dr * abs(box_scale) + 1.0;

    trap_gold = min(trap_gold, r2);
    trap_core = min(trap_core, length(p.xy));
  }

  let raw_d = (length(p) - 0.85) / max(abs(dr), 1.0);
  // Carve spacious central VR180 gallery
  let carve = 0.52 - tunnel_r;
  let final_d = max(raw_d * 0.78, carve);

  return VaultHit(
    final_d * world_scale,
    clamp(trap_gold, 0.0, 2.0),
    clamp(trap_core, 0.0, 2.0)
  );
}

fn mandelbox_vault_normal(p: vec3f) -> vec3f {
  let e = vec2f(0.85, -0.85);
  return normalize(
    e.xyy * mandelbox_vault_de(p + e.xyy).dist +
    e.yyx * mandelbox_vault_de(p + e.yyx).dist +
    e.yxy * mandelbox_vault_de(p + e.yxy).dist +
    e.xxx * mandelbox_vault_de(p + e.xxx).dist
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
  let fog_col = vec3f(0.024, 0.022, 0.032);

  var t: f32 = 12.0;
  var hit = false;
  var last = VaultHit(999.0, 1.0, 1.0);
  var shaft_glow: f32 = 0.0;

  for (var s = 0u; s < 96u; s++) {
    let p = ray.origin + ray.dir * t;
    last = mandelbox_vault_de(p);
    shaft_glow += exp(-abs(last.dist) * 0.055) * 0.008;
    if (last.dist < 0.55) {
      hit = true;
      break;
    }
    t += clamp(last.dist * 0.80, 0.65, 42.0);
    if (t > 1850.0) { break; }
  }

  var col = fog_col + vec3f(0.95, 0.72, 0.36) * shaft_glow * 0.36;
  if (hit) {
    let p = ray.origin + ray.dir * t;
    let n = mandelbox_vault_normal(p);
    let v = -ray.dir;

    let l1 = normalize(vec3f(0.52, 0.76, 0.45));
    let l2 = normalize(vec3f(-0.62, -0.30, 0.72));
    let diff1 = max(dot(n, l1), 0.0);
    let diff2 = max(dot(n, l2), 0.0);
    let spec = pow(max(dot(n, normalize(l1 + v)), 0.0), 54.0);
    let fres = fresnel_schlick(max(dot(n, v), 0.0), 0.10);

    let ao = clamp(
      0.26 + 0.40 * (mandelbox_vault_de(p + n * 6.0).dist / 6.0)
           + 0.34 * (mandelbox_vault_de(p + n * 18.0).dist / 18.0),
      0.12, 1.0
    );

    // Sculpted warm ivory-ceramic + brushed brass-gold + cool sapphire recessed bounce
    let ivory = vec3f(0.86, 0.84, 0.80);
    let brass = vec3f(0.88, 0.64, 0.28);
    let slate = vec3f(0.18, 0.22, 0.32);
    let gold_t = smoothstep(0.15, 0.85, last.trap_gold);
    let base = mix(mix(slate, brass, gold_t), ivory, smoothstep(0.45, 0.95, gold_t));

    let core_glow = exp(-last.trap_core * 3.8) * vec3f(1.0, 0.78, 0.38) * 0.75;
    let lit = base * (0.20 + 0.86 * diff1 + 0.34 * diff2) * ao
            + vec3f(1.0, 0.94, 0.82) * spec * 0.68
            + vec3f(0.48, 0.74, 1.0) * fres * 0.42
            + core_glow;

    let fog = exp(-max(t - 180.0, 0.0) * 0.00125);
    col = mix(fog_col, lit, fog) + vec3f(0.92, 0.70, 0.36) * shaft_glow * 0.22;
  }

  col += particles * 0.68;
  return vec4f(aces_tonemap(col), 1.0);
}
