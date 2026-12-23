// Demo: Bioluminescent Deep-Ocean Abyss Sanctuary 360 (Full 360° x 180° VR360 Organic Showcase)
// Category: VR360-BIO (Omnidirectional Bioluminescent Underwater World)
// Viewer floats inside a 360° glowing coral-gyroid ocean dome with zenith sunlight caustics and drifting plankton.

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

fn viewer_eye_center() -> vec3f {
  return frame.camera_position - frame.cone_back_scale * frame.look_distance * frame.forward;
}

@compute @workgroup_size(64)
fn init_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_out)) { return; }
  let fi = f32(idx);
  let lon = hash11(fi * 1.27) * TAU;
  let lat = asin(clamp(hash11(fi * 2.61) * 2.0 - 1.0, -1.0, 1.0));
  let r = 110.0 + hash11(fi * 3.79) * 340.0;
  let rel = vec3f(r * cos(lat) * cos(lon), r * sin(lat), r * cos(lat) * sin(lon));
  particles_out[idx] = Particle(
    vec4f(viewer_eye_center() + rel, hash11(fi * 5.17)),
    vec4f(rel, 0.9 + hash11(fi * 6.89) * 1.8)
  );
}

@compute @workgroup_size(64)
fn compute_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  if (idx >= arrayLength(&particles_in)) { return; }
  var pt = particles_in[idx];
  let dt = clamp(frame.dt, 0.001, 0.04) * p_speed();
  let t = frame.time * 0.35 * p_speed();
  var rel = pt.vel.xyz;
  let drift = swirl_field(rel * 0.55, t) * 24.0 + vec3f(0.0, 10.0 * p_buoyancy(), 0.0);
  rel += drift * dt;
  if (length(rel) > 460.0 || rel.y > 380.0) {
    let fi = f32(idx) + fract(frame.time) * 17.0;
    let lon = hash11(fi * 1.83) * TAU;
    let r = 130.0 + hash11(fi * 2.91) * 280.0;
    rel = vec3f(r * cos(lon), -320.0 + hash11(fi * 3.41) * 220.0, r * sin(lon));
  }
  pt.pos = vec4f(viewer_eye_center() + rel, pt.pos.w);
  pt.vel = vec4f(rel, pt.vel.w);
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
  let dist = max(proj.r + frame.cone_back_scale, 0.35);
  let sz = (0.0040 * pt.vel.w) / dist;
  out.position = vec4f(proj.ndc.xy + vec2f(c.x * sz * frame.viewport_ratio, c.y * sz), proj.ndc.z, 1.0);
  out.local_uv = c;
  // Bioluminescent aquamarine + coral-violet plankton
  let c1 = vec3f(0.14, 0.96, 0.82);
  let c2 = vec3f(0.72, 0.42, 1.0);
  out.color = mix(c1, c2, pt.pos.w) * (0.55 * p_biolum());
  return out;
}

@fragment
fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {
  let d2 = dot(in.local_uv, in.local_uv);
  if (d2 > 1.0) { discard; }
  let g = exp(-d2 * 4.2);
  return vec4f(in.color * g, g * 0.45);
}

fn abyss_sdf(p_world: vec3f, eye: vec3f) -> vec2f {
  let q = p_world - eye;
  let t = frame.time * 0.22 * p_speed();
  let r = length(q);
  // Keep a clear 210-unit swimming bubble around the viewer in all 360° directions
  let bubble = 210.0 - r;
  let outer = r - 640.0;

  let f1 = 0.015 * p_coral_freq();
  let g1 = dot(sin(q * f1 + vec3f(0.0, -t * 0.6, 0.0)), cos(q.zxy * f1));
  let g2 = dot(sin(q * (f1 * 2.1) + vec3f(t * 0.4, 0.0, 0.0)), cos(q.yzx * (f1 * 2.1)));
  let coral = (abs(g1 + g2 * 0.32) - 0.22) / (f1 * 1.45);

  let d = max(max(coral, bubble), outer);
  return vec2f(d, clamp(0.5 + 0.5 * g2, 0.0, 1.0));
}

fn abyss_normal(p: vec3f, eye: vec3f) -> vec3f {
  let e = vec2f(1.2, -1.2);
  return normalize(
    e.xyy * abyss_sdf(p + e.xyy, eye).x +
    e.yyx * abyss_sdf(p + e.yyx, eye).x +
    e.yxy * abyss_sdf(p + e.yxy, eye).x +
    e.xxx * abyss_sdf(p + e.xxx, eye).x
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
  let eye = viewer_eye_center();
  let particles = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;

  // Deep ocean zenith-to-nadir gradient + shimmering surface caustic cone overhead (+Y)
  let up = clamp(ray.dir.y * 0.5 + 0.5, 0.0, 1.0);
  let zenith_beam = pow(max(ray.dir.y, 0.0), 4.0) * (0.65 + 0.35 * sin(atan2(ray.dir.z, ray.dir.x) * 8.0 + frame.time * 0.8));
  let bg = mix(vec3f(0.006, 0.016, 0.036), vec3f(0.025, 0.14, 0.24), up)
         + vec3f(0.24, 0.78, 0.92) * zenith_beam * 0.55;

  var t: f32 = 24.0;
  var hit = false;
  var res = vec2f(999.0, 0.0);
  var bio_glow: f32 = 0.0;

  for (var s = 0u; s < 88u; s++) {
    let p = ray.origin + ray.dir * t;
    res = abyss_sdf(p, eye);
    bio_glow += exp(-abs(res.x) * 0.045) * 0.008;
    if (res.x < 0.85) {
      hit = true;
      break;
    }
    t += clamp(res.x * 0.78, 1.0, 44.0);
    if (t > 920.0) { break; }
  }

  var col = bg + vec3f(0.10, 0.72, 0.78) * bio_glow * 0.45 * p_biolum();
  if (hit) {
    let p = ray.origin + ray.dir * t;
    let n = abyss_normal(p, eye);
    let v = -ray.dir;
    let sun = normalize(vec3f(0.15, 0.98, 0.12));
    let diff = 0.18 + 0.82 * max(dot(n, sun), 0.0);
    let fres = fresnel_schlick(max(dot(n, v), 0.0), 0.08);
    let spec = pow(max(dot(n, normalize(sun + v)), 0.0), 40.0);

    // Organic bioluminescent deep-teal coral + violet-magenta glowing polyps
    let teal = vec3f(0.06, 0.38, 0.46);
    let aqua = vec3f(0.16, 0.88, 0.82);
    let orchid = vec3f(0.68, 0.32, 0.92);
    let base = mix(teal, mix(aqua, orchid, smoothstep(0.55, 0.95, res.y)), res.y);
    let pulse = 0.5 + 0.5 * sin(length(p - eye) * 0.02 - frame.time * 1.2 + res.y * 5.0);
    let emissive = mix(aqua, orchid, res.y) * smoothstep(0.62, 0.95, res.y) * (0.55 * pulse * p_biolum());

    let lit = base * diff + vec3f(0.55, 0.96, 0.98) * (spec * 0.45 + fres * 0.52) + emissive;
    let fog = exp(-max(t - 180.0, 0.0) * 0.0022);
    col = mix(bg, lit, fog);
  }

  col += particles * 0.82;
  return vec4f(aces_tonemap(col), 1.0);
}
