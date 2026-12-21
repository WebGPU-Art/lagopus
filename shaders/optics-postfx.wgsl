// Lagopus Optics — Stage 5: 2D Temporal Feedback + Cosine Palette + Film Post-FX Stack
// Inputs:
//   @group(0) @binding(0): post_sampler
//   @group(0) @binding(1): current_hdr_tex (Stage 4 output)
//   @group(0) @binding(2): prev_feedback_tex (Previous frame feedback ping-pong)
//   @group(0) @binding(3): PostFxUniforms

struct PostFxUniforms {
  feedback: f32,      // 0.0 .. 0.94 temporal trail persistence
  grain: f32,         // 0.0 .. 0.15 film grain strength
  lens_ca: f32,       // 0.0 .. 2.5 radial chromatic aberration
  vignette: f32,      // 0.0 .. 1.0 vignette darkening
  palette_mode: f32,  // 0: off, 1: sunset, 2: abyss, 3: cathedral, 4: prism
  time: f32,
  frame_index: f32,
  _pad: f32,
};

@group(0) @binding(0) var post_sampler: sampler;
@group(0) @binding(1) var current_hdr_tex: texture_2d<f32>;
@group(0) @binding(2) var prev_feedback_tex: texture_2d<f32>;
@group(0) @binding(3) var<uniform> fx: PostFxUniforms;

struct QuadOut {
  @builtin(position) position: vec4f,
  @location(0) uv: vec2f,
};

@vertex
fn post_vert(@builtin(vertex_index) vid: u32) -> QuadOut {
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

fn hash_grain(p: vec2f, t: f32) -> f32 {
  var p3 = fract(vec3f(p.xyx) * 0.1031 + t * 0.07);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z) - 0.5;
}

// Inigo Quilez 4-vector Cosine Palette
fn cosine_palette(t: f32, a: vec3f, b: vec3f, c: vec3f, d: vec3f) -> vec3f {
  return a + b * cos(6.2831853 * (c * t + d));
}

fn apply_palette(col: vec3f, mode: i32) -> vec3f {
  if (mode <= 0) {
    return col;
  }
  let luma = dot(col, vec3f(0.299, 0.587, 0.114));
  let t = clamp(luma * 1.15, 0.0, 1.0);
  var pal = col;
  if (mode == 1) {
    // Cyber Sunset (deep indigo -> magenta -> warm gold)
    pal = cosine_palette(t, vec3f(0.52, 0.36, 0.50), vec3f(0.48, 0.44, 0.42), vec3f(1.0, 0.9, 0.8), vec3f(0.15, 0.38, 0.58));
  } else if (mode == 2) {
    // Bioluminescent Abyss (navy -> teal -> electric cyan-emerald)
    pal = cosine_palette(t, vec3f(0.25, 0.48, 0.56), vec3f(0.28, 0.45, 0.42), vec3f(0.85, 1.0, 0.9), vec3f(0.55, 0.22, 0.12));
  } else if (mode == 3) {
    // Golden Cathedral (obsidian -> bronze -> warm ivory)
    pal = cosine_palette(t, vec3f(0.55, 0.42, 0.28), vec3f(0.45, 0.38, 0.26), vec3f(0.8, 0.75, 0.65), vec3f(0.02, 0.12, 0.25));
  } else {
    // Iridescent Prism (full spectral jewel gradient)
    pal = cosine_palette(t + 0.12 * sin(fx.time * 0.2), vec3f(0.5, 0.5, 0.5), vec3f(0.5, 0.5, 0.5), vec3f(1.0, 1.0, 1.0), vec3f(0.0, 0.33, 0.67));
  }
  let styled = max(pal, vec3f(0.0)) * (luma * 1.65);
  return mix(col, styled, 0.68);
}

// Pass 5A: Temporal Feedback Blend -> writes to next feedback texture
@fragment
fn feedback_frag(in: QuadOut) -> @location(0) vec4f {
  let curr = textureSampleLevel(current_hdr_tex, post_sampler, in.uv, 0.0).rgb;
  if (fx.feedback <= 0.005) {
    return vec4f(curr, 1.0);
  }

  // Subtle radial zoom + tiny swirl echo on previous frame for painterly trails
  let centered = in.uv - vec2f(0.5);
  let angle = 0.0035 * fx.feedback;
  let ca = cos(angle);
  let sa = sin(angle);
  let spun = vec2f(ca * centered.x - sa * centered.y, sa * centered.x + ca * centered.y);
  let prev_uv = clamp(spun * (1.0 - 0.004 * fx.feedback) + vec2f(0.5), vec2f(0.001), vec2f(0.999));
  let prev = textureSampleLevel(prev_feedback_tex, post_sampler, prev_uv, 0.0).rgb;

  // Keep bright highlights crisp while letting trails glow softly
  let blended = max(curr, prev * fx.feedback) * 0.62 + mix(curr, prev, fx.feedback * 0.85) * 0.38;
  return vec4f(blended, 1.0);
}

// Pass 5B: Final Film Post-FX Composite -> writes to Swapchain Canvas
@fragment
fn post_frag(in: QuadOut) -> @location(0) vec4f {
  let centered = in.uv - vec2f(0.5);
  let r2 = dot(centered, centered);

  // Radial lens chromatic aberration (restrained for tack-sharp 4K micro-detail)
  let ca_shift = centered * (fx.lens_ca * 0.0028 * (0.30 + r2 * 2.0));
  let uv_r = clamp(in.uv + ca_shift, vec2f(0.001), vec2f(0.999));
  let uv_g = in.uv;
  let uv_b = clamp(in.uv - ca_shift, vec2f(0.001), vec2f(0.999));

  let col_r = textureSampleLevel(current_hdr_tex, post_sampler, uv_r, 0.0).r;
  let col_g = textureSampleLevel(current_hdr_tex, post_sampler, uv_g, 0.0).g;
  let col_b = textureSampleLevel(current_hdr_tex, post_sampler, uv_b, 0.0).b;
  var col = vec3f(col_r, col_g, col_b);

  // Optional Cosine Palette color grading
  col = apply_palette(col, i32(fx.palette_mode + 0.5));

  // Smooth vignette
  let vig = 1.0 - r2 * (1.35 * fx.vignette);
  col *= clamp(vig, 0.25, 1.0);

  // Fine animated film grain (eliminates dark-gradient banding)
  if (fx.grain > 0.001) {
    let g = hash_grain(in.position.xy, fx.frame_index);
    col += vec3f(g * fx.grain);
  }

  return vec4f(clamp(col, vec3f(0.0), vec3f(1.0)), 1.0);
}
