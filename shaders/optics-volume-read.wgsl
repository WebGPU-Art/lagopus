// Lagopus Optics — 3D Radiance Volume Sampler (#import optics::volume)
// Allows any reflected or refracted ray to sample 360-degree 3D particle radiance in O(1) hardware trilinear!

@group(2) @binding(5) var radiance_volume_tex: texture_3d<f32>;

fn sample_radiance_volume(world_pos: vec3f) -> vec3f {
  let uvw = (world_pos / 340.0) * 0.5 + vec3f(0.5);
  if (any(uvw < vec3f(0.01)) || any(uvw > vec3f(0.99))) {
    return vec3f(0.0);
  }
  return textureSampleLevel(radiance_volume_tex, scene_sampler, uvw, 0.0).rgb;
}

// Fast 4-tap volumetric march along any reflected/refracted ray segment (true 360-deg off-screen reflections!)
fn march_radiance_volume(ro: vec3f, rd: vec3f, max_dist: f32) -> vec3f {
  let dist = clamp(max_dist, 20.0, 520.0);
  var acc = vec3f(0.0);
  acc += sample_radiance_volume(ro + rd * (dist * 0.18));
  acc += sample_radiance_volume(ro + rd * (dist * 0.42));
  acc += sample_radiance_volume(ro + rd * (dist * 0.68));
  acc += sample_radiance_volume(ro + rd * (dist * 0.90));
  return acc * 0.42;
}
