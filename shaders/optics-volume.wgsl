// Lagopus Optics — 64x64x64 3D Radiance Volume Splat & 3D Diffusion Resolve Compute Shaders
// Maps world space [-340, 340]^3 into a 64^3 rgba16float 3D texture for O(1) 360-degree optical reflections!

const VOL_DIM: u32 = 64u;
const VOL_HALF_EXTENT: f32 = 340.0;

struct Particle {
  pos: vec4f,
  vel: vec4f,
};

@group(0) @binding(0) var<storage, read> particles_in: array<Particle>;
@group(0) @binding(1) var<storage, read_write> volume_accum: array<atomic<u32>>;
@group(0) @binding(2) var radiance_out: texture_storage_3d<rgba16float, write>;

fn hsl_fast(h: f32) -> vec3f {
  let k = vec3f(1.0, 2.0 / 3.0, 1.0 / 3.0);
  let p = abs(fract(vec3f(h) + k) * 6.0 - 3.0);
  return mix(vec3f(1.0), clamp(p - 1.0, vec3f(0.0), vec3f(1.0)), 0.85);
}

@compute @workgroup_size(64)
fn splat_volume_main(@builtin(global_invocation_id) gid: vec3u) {
  let idx = gid.x;
  let count = arrayLength(&particles_in);
  if (idx >= count) {
    return;
  }

  let pt = particles_in[idx];
  let norm_p = (pt.pos.xyz / VOL_HALF_EXTENT) * 0.5 + vec3f(0.5);
  if (any(norm_p < vec3f(0.0)) || any(norm_p >= vec3f(1.0))) {
    return;
  }

  let vc = vec3u(clamp(norm_p * f32(VOL_DIM), vec3f(0.0), vec3f(f32(VOL_DIM - 1u))));
  let flat_idx = (vc.z * VOL_DIM * VOL_DIM + vc.y * VOL_DIM + vc.x) * 4u;

  let speed = length(pt.vel.xyz);
  let col = hsl_fast(fract(pt.pos.w * 2.4 + speed * 0.002));
  let energy = 96.0 + clamp(speed * 0.6, 0.0, 160.0);

  atomicAdd(&volume_accum[flat_idx + 0u], u32(col.r * energy));
  atomicAdd(&volume_accum[flat_idx + 1u], u32(col.g * energy));
  atomicAdd(&volume_accum[flat_idx + 2u], u32(col.b * energy));
  atomicAdd(&volume_accum[flat_idx + 3u], 1u);
}

fn read_accum(c: vec3i) -> vec3f {
  let cc = clamp(c, vec3i(0), vec3i(i32(VOL_DIM) - 1));
  let idx = (u32(cc.z) * VOL_DIM * VOL_DIM + u32(cc.y) * VOL_DIM + u32(cc.x)) * 4u;
  let r = f32(atomicLoad(&volume_accum[idx + 0u])) / 256.0;
  let g = f32(atomicLoad(&volume_accum[idx + 1u])) / 256.0;
  let b = f32(atomicLoad(&volume_accum[idx + 2u])) / 256.0;
  return vec3f(r, g, b);
}

@compute @workgroup_size(4, 4, 4)
fn resolve_volume_main(@builtin(global_invocation_id) gid: vec3u) {
  if (gid.x >= VOL_DIM || gid.y >= VOL_DIM || gid.z >= VOL_DIM) {
    return;
  }
  let c = vec3i(gid);
  // 7-tap 3D diffusion kernel for smooth volumetric radiance glow
  let center = read_accum(c) * 0.40;
  let neighbors = (
    read_accum(c + vec3i(1, 0, 0)) + read_accum(c + vec3i(-1, 0, 0)) +
    read_accum(c + vec3i(0, 1, 0)) + read_accum(c + vec3i(0, -1, 0)) +
    read_accum(c + vec3i(0, 0, 1)) + read_accum(c + vec3i(0, 0, -1))
  ) * 0.10;

  let raw = (center + neighbors) * 0.18;
  // Soft HDR compression so dense clusters glow richly without saturating
  let hdr = raw / (vec3f(1.0) + raw * 0.35);
  textureStore(radiance_out, c, vec4f(hdr, 1.0));
}
