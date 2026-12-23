// Demo: Schoen Gyroid Triply-Periodic Minimal Surface Cathedral (TPMS)
// Category: MINIMAL (Minimal Surface)
// Dual-layer carved celadon-jade & warm-copper Gyroid labyrinth with subsurface glow and spores.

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
  let th = hash11(fi * 1.13) * TAU;
  let ph = acos(clamp(hash11(fi * 2.27) * 2.0 - 1.0, -1.0, 1.0));
  let r = 65.0 + hash11(fi * 3.59) * 185.0;
  let p = vec3f(r * sin(ph) * cos(th), r * cos(ph), r * sin(ph) * sin(th));
  particles_out[idx] = Particle(vec4f(p, hash11(fi * 4.81)), vec4f(0.0, 0.0, 0.0, 1.0 + hash11(fi * 6.37) * 2.0));
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  let t = frame.time * 0.4 * p_speed();
  var p = pt.pos.xyz;
  let v = swirl_field(p * 0.8, t) * 24.0 + vec3f(0.0, 6.0 * sin(t + pt.pos.w * TAU), 0.0);
  p += v * dt;
  if (length(p) > 275.0) {
    p = normalize(p) * 90.0;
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
  let sz = (0.0038 * pt.vel.w) / dist;
  out.position = vec4f(proj.ndc.xy + vec2f(c.x * sz * frame.viewport_ratio, c.y * sz), proj.ndc.z, 1.0);
  out.local_uv = c;
  out.color = mix(vec3f(0.32, 0.92, 0.72), vec3f(1.0, 0.78, 0.42), pt.pos.w) * 0.55;
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) { discard; }
  let g = exp(-d2 * 4.2);
  return vec4f(in.color * g, g * 0.45);
}

fn gyroid_val(p: vec3f, freq: f32) -> f32 {
  let q = p * freq;
  return dot(sin(q), cos(q.zxy));
}

fn gyroid_sdf(p_world: vec3f) -> vec2f {
  let t = frame.time * 0.18 * p_speed();
  var q = p_world;
  let r0 = rot2(q.xz, t * 0.45);
  q = vec3f(r0.x, q.y, r0.y);
  let r1 = rot2(q.yz, t * 0.25);
  q = vec3f(q.x, r1.x, r1.y);

  // Sculpted outer orb + hollow inner sanctuary
  let outer_r = 215.0;
  let shell_box = length(q) - outer_r;
  if (shell_box > 45.0) {
    return vec2f(shell_box, 0.0);
  }

  let freq = 0.042 * p_freq();
  let g1 = gyroid_val(q + vec3f(0.0, t * 18.0, 0.0), freq);
  let g2 = gyroid_val(q * 1.95 - vec3f(t * 14.0, 0.0, 0.0), freq * 1.65);

  let wall = (abs(g1 + g2 * 0.28 * p_filigree()) - p_wall_thick() * 0.24) / (freq * 1.38);
  let d = max(shell_box, wall);
  return vec2f(d, clamp(0.5 + 0.5 * g2, 0.0, 1.0));
}

fn gyroid_normal(p: vec3f) -> vec3f {
  let e = vec2f(0.75, -0.75);
  return normalize(
    e.xyy * gyroid_sdf(p + e.xyy).x +
    e.yyx * gyroid_sdf(p + e.yyx).x +
    e.yxy * gyroid_sdf(p + e.yxy).x +
    e.xxx * gyroid_sdf(p + e.xxx).x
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
  let up = clamp(ray.dir.y * 0.5 + 0.5, 0.0, 1.0);
  let bg = mix(vec3f(0.010, 0.024, 0.026), vec3f(0.028, 0.062, 0.068), up);
  let particles = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;

  var t: f32 = 30.0;
  var hit = false;
  var res = vec2f(999.0, 0.0);
  var sss_accum: f32 = 0.0;

  for (var s = 0u; s < 96u; s++) {
    let p = ray.origin + ray.dir * t;
    res = gyroid_sdf(p);
    sss_accum += exp(-abs(res.x) * 0.06) * 0.010;
    if (res.x < 0.45) {
      hit = true;
      break;
    }
    t += clamp(res.x * 0.72, 0.5, 34.0);
    if (t > 1650.0) { break; }
  }

  var col = bg + vec3f(0.16, 0.62, 0.54) * sss_accum * 0.48;
  if (hit) {
    let p = ray.origin + ray.dir * t;
    let n = gyroid_normal(p);
    let v = -ray.dir;
    let l1 = normalize(vec3f(0.65, 0.75, 0.45));
    let l2 = normalize(vec3f(-0.70, -0.35, 0.60));

    let diff1 = max(dot(n, l1), 0.0);
    let diff2 = max(dot(n, l2), 0.0);
    let spec = pow(max(dot(n, normalize(l1 + v)), 0.0), 56.0);
    let fres = fresnel_schlick(max(dot(n, v), 0.0), 0.06);

    // Subsurface scattering estimate by probing interior along light direction
    let sss = clamp(gyroid_sdf(p + l1 * 16.0).x / 16.0, 0.0, 1.0) * p_subsurface();
    let ao = clamp(0.30 + 0.40 * (gyroid_sdf(p + n * 6.0).x / 6.0) + 0.30 * (gyroid_sdf(p + n * 16.0).x / 16.0), 0.16, 1.0);

    // Celadon jade + translucent turquoise + antique gold ridge highlights
    let jade = vec3f(0.12, 0.56, 0.48);
    let opal = vec3f(0.56, 0.88, 0.80);
    let copper = vec3f(0.88, 0.62, 0.34);
    let base = mix(mix(jade, opal, res.y), copper, smoothstep(0.62, 0.95, fres));

    let lit = base * (0.20 + 0.82 * diff1 + 0.32 * diff2) * ao
            + vec3f(0.35, 0.95, 0.78) * sss * 0.52
            + vec3f(1.0, 0.94, 0.82) * spec * 0.72
            + vec3f(0.68, 0.96, 0.90) * fres * 0.45;
    let fog = exp(-max(t - 420.0, 0.0) * 0.00085);
    col = mix(bg, lit, fog);
  }

  col += particles * 0.80;
  return vec4f(aces_tonemap(col), 1.0);
}
