// Lagopus Optics — Fast 4-tap Box/Tent HDR Mipmap Downsample Pass

@group(0) @binding(0) var src_sampler: sampler;
@group(0) @binding(1) var src_tex: texture_2d<f32>;

struct QuadOut {
  @builtin(position) position: vec4f,
  @location(0) uv: vec2f,
};

@vertex
fn mip_vert(@builtin(vertex_index) vid: u32) -> QuadOut {
  var pos = array<vec2f, 3>(
    vec2f(-1.0, -1.0),
    vec2f(3.0, -1.0),
    vec2f(-1.0, 3.0)
  );
  let p = pos[vid];
  var out: QuadOut;
  out.position = vec4f(p, 0.0, 1.0);
  out.uv = vec2f(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
  return out;
}

@fragment
fn mip_frag(in: QuadOut) -> @location(0) vec4f {
  let dims = vec2f(textureDimensions(src_tex));
  let texel = 1.0 / max(dims, vec2f(1.0));
  let c0 = textureSampleLevel(src_tex, src_sampler, in.uv + vec2f(-texel.x, -texel.y), 0.0);
  let c1 = textureSampleLevel(src_tex, src_sampler, in.uv + vec2f( texel.x, -texel.y), 0.0);
  let c2 = textureSampleLevel(src_tex, src_sampler, in.uv + vec2f(-texel.x,  texel.y), 0.0);
  let c3 = textureSampleLevel(src_tex, src_sampler, in.uv + vec2f( texel.x,  texel.y), 0.0);
  return (c0 + c1 + c2 + c3) * 0.25;
}
