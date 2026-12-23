// Lagopus Optics — Stage 5: Temporal Feedback + Game-Engine 5-Level HDR Bloom + Film Post-FX Stack
// Implements AAA Game-Engine Physically-Based Bloom (Unreal Engine / Call of Duty Siggraph 2014):
//   1. bloom_prefilter_frag: 4-quad Karis-averaged firefly suppression + Quadratic Soft-Knee Brightness Threshold
//   2. bloom_downsample_frag: 13-Tap Energy-Preserving Box Downsample across 5 half-res mip levels
//   3. bloom_upsample_frag: 9-Tap Tent Filter Progressive Upsample + Anamorphic Horizontal Lens Glare (additive)
//   4. post_frag: Final HDR Bloom Composite + Lens CA + Cosine Palette + Vignette + Film Grain
//
// Inputs (@group(0)):
//   binding 0: post_sampler
//   binding 1: current_hdr_tex (source texture for current pass)
//   binding 2: aux_tex (prev_feedback_tex in Stage 5A; accumulated bloom_tex[0] in Stage 5B)
//   binding 3: PostFxUniforms

struct PostFxUniforms {
  feedback: f32,         // 0.0 .. 0.94 temporal trail persistence
  grain: f32,            // 0.0 .. 0.15 film grain strength
  lens_ca: f32,          // 0.0 .. 2.5 radial chromatic aberration
  vignette: f32,         // 0.0 .. 1.0 vignette darkening
  palette_mode: f32,     // 0: off, 1: sunset, 2: abyss, 3: cathedral, 4: prism
  time: f32,
  frame_index: f32,
  bloom_intensity: f32,  // 0.0 .. 2.0 game-engine bloom strength
  bloom_threshold: f32,  // 0.3 .. 1.4 luminance threshold (only ultra-bright hotspots glow!)
  bloom_radius: f32,     // 0.6 .. 2.2 tent-filter spread radius
  bloom_anamorphic: f32, // 0.0 .. 1.0 horizontal cinematic lens streak weight
  output_mode: f32,      // 0.0 = SDR + Blue-Noise IGN Dither, 1.0 = ITU-R BT.2100 Rec.2020 HLG HDR
};

@group(0) @binding(0) var post_sampler: sampler;
@group(0) @binding(1) var current_hdr_tex: texture_2d<f32>;
@group(0) @binding(2) var aux_tex: texture_2d<f32>;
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

// Jorge Jimenez Interleaved Gradient Noise (Blue-noise-like high-frequency spectrum)
// Converted to Triangular-PDF [-1, +1] per RGB channel to eliminate 8-bit/10-bit dark gradient banding
fn ign_sample(px: vec2f, seed: f32) -> f32 {
  let magic = vec3f(0.06711056, 0.00583715, 52.9829189);
  return fract(magic.z * fract(dot(px + seed * vec2f(5.588238, 3.398155), magic.xy)));
}

fn tpdf_dither_rgb(px: vec2f, frame_idx: f32) -> vec3f {
  let t = fract(frame_idx * 0.61803398875) * 64.0;
  let r = ign_sample(px, t + 0.0) + ign_sample(px + vec2f(17.0, 29.0), t + 0.5) - 1.0;
  let g = ign_sample(px, t + 11.0) + ign_sample(px + vec2f(31.0, 7.0), t + 11.5) - 1.0;
  let b = ign_sample(px, t + 23.0) + ign_sample(px + vec2f(13.0, 41.0), t + 23.5) - 1.0;
  return vec3f(r, g, b);
}

// C1-continuous scene-styled value -> linear Rec.709 light (preserves rich artistic midtones while keeping linear HDR highlights > 1.0)
fn scene_to_linear709_ch(x: f32) -> f32 {
  let s = max(x, 0.0);
  if (s <= 1.0) {
    return pow(s, 2.2);
  }
  return 1.0 + 2.2 * (s - 1.0);
}

fn scene_to_linear709(c: vec3f) -> vec3f {
  return vec3f(
    scene_to_linear709_ch(c.r),
    scene_to_linear709_ch(c.g),
    scene_to_linear709_ch(c.b)
  );
}

// Official ITU-R BT.709 -> ITU-R BT.2020 Linear Primaries Matrix
fn bt709_to_bt2020(c: vec3f) -> vec3f {
  return max(
    vec3f(
      0.627404 * c.r + 0.329283 * c.g + 0.043313 * c.b,
      0.069097 * c.r + 0.919540 * c.g + 0.011362 * c.b,
      0.016391 * c.r + 0.088013 * c.g + 0.895595 * c.b
    ),
    vec3f(0.0)
  );
}

// Official ITU-R BT.2100 Hybrid Log-Gamma (HLG / arib-std-b67) OETF
fn hlg_oetf_ch(e_raw: f32) -> f32 {
  let e = clamp(e_raw, 0.0, 1.0);
  if (e <= (1.0 / 12.0)) {
    return sqrt(3.0 * e);
  }
  let a = 0.17883277;
  let b = 0.28466892; // 1 - 4a
  let c = 0.55991073; // 0.5 - a * ln(4a)
  return a * log(12.0 * e - b) + c;
}

fn encode_hlg_bt2020(scene_col: vec3f) -> vec3f {
  let lin709 = scene_to_linear709(scene_col);
  let lin2020 = bt709_to_bt2020(lin709);
  // ITU-R BT.2408 HLG reference diffuse white: E = 0.265 -> HLG signal 0.75 (~203 nits on 1000-nit HDR display),
  // leaving [0.75 .. 1.0] (203 .. 1000 nits) for radiant specular caustics, crystal cores & bloom halos!
  let scaled = lin2020 * 0.265;
  let soft_peak = scaled / (vec3f(1.0) + max(scaled - vec3f(0.265), vec3f(0.0)) * 0.42);
  return vec3f(
    hlg_oetf_ch(soft_peak.r),
    hlg_oetf_ch(soft_peak.g),
    hlg_oetf_ch(soft_peak.b)
  );
}

// Pass 4B (Offline SSAA > 1): Exact pixel load for hardware blend-constant subframe accumulation in linear HDR
@fragment
fn ssaa_accum_frag(in: QuadOut) -> @location(0) vec4f {
  let dims = vec2i(textureDimensions(current_hdr_tex, 0));
  let px = clamp(vec2i(in.position.xy), vec2i(0), max(dims - vec2i(1), vec2i(0)));
  return vec4f(max(textureLoad(current_hdr_tex, px, 0).rgb, vec3f(0.0)), 1.0);
}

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
    pal = cosine_palette(t, vec3f(0.52, 0.36, 0.50), vec3f(0.48, 0.44, 0.42), vec3f(1.0, 0.9, 0.8), vec3f(0.15, 0.38, 0.58));
  } else if (mode == 2) {
    pal = cosine_palette(t, vec3f(0.25, 0.48, 0.56), vec3f(0.28, 0.45, 0.42), vec3f(0.85, 1.0, 0.9), vec3f(0.55, 0.22, 0.12));
  } else if (mode == 3) {
    pal = cosine_palette(t, vec3f(0.55, 0.42, 0.28), vec3f(0.45, 0.38, 0.26), vec3f(0.8, 0.75, 0.65), vec3f(0.02, 0.12, 0.25));
  } else {
    pal = cosine_palette(t + 0.12 * sin(fx.time * 0.2), vec3f(0.5, 0.5, 0.5), vec3f(0.5, 0.5, 0.5), vec3f(1.0, 1.0, 1.0), vec3f(0.0, 0.33, 0.67));
  }
  let styled = max(pal, vec3f(0.0)) * (luma * 1.65);
  return mix(col, styled, 0.68);
}

fn karis_weight(c: vec3f) -> f32 {
  let l = dot(c, vec3f(0.2126, 0.7152, 0.0722));
  return 1.0 / (1.0 + l);
}

// Quadratic Soft-Knee Brightness Filter (Unity / Unreal Engine standard)
// Completely ignores midtones (< threshold - knee) and smoothly ramps ultra-bright HDR hotspots!
fn soft_knee_extract(c: vec3f, threshold: f32) -> vec3f {
  let safe_c = clamp(c, vec3f(0.0), vec3f(16.0));
  let br = max(safe_c.r, max(safe_c.g, safe_c.b));
  let knee = max(threshold * 0.32, 0.05);
  let rq = clamp(br - threshold + knee, 0.0, 2.0 * knee);
  let rq2 = (rq * rq) / (4.0 * knee + 1e-5);
  let contrib = max(rq2, br - threshold) / max(br, 1e-5);
  return safe_c * max(contrib, 0.0);
}

// Pass 5A: Temporal Feedback Blend -> writes to feedbackTex[(ping+1)%2]
@fragment
fn feedback_frag(in: QuadOut) -> @location(0) vec4f {
  if (fx.feedback <= 0.005) {
    let dims = vec2i(textureDimensions(current_hdr_tex, 0));
    let px = clamp(vec2i(in.position.xy), vec2i(0), max(dims - vec2i(1), vec2i(0)));
    return vec4f(textureLoad(current_hdr_tex, px, 0).rgb, 1.0);
  }
  let curr = textureSampleLevel(current_hdr_tex, post_sampler, in.uv, 0.0).rgb;
  let centered = in.uv - vec2f(0.5);
  let angle = 0.0035 * fx.feedback;
  let ca = cos(angle);
  let sa = sin(angle);
  let spun = vec2f(ca * centered.x - sa * centered.y, sa * centered.x + ca * centered.y);
  let prev_uv = clamp(spun * (1.0 - 0.004 * fx.feedback) + vec2f(0.5), vec2f(0.001), vec2f(0.999));
  let prev = textureSampleLevel(aux_tex, post_sampler, prev_uv, 0.0).rgb;
  let blended = max(curr, prev * fx.feedback) * 0.62 + mix(curr, prev, fx.feedback * 0.85) * 0.38;
  return vec4f(blended, 1.0);
}

// Pass 5B-0: Game-Engine Bloom Prefilter (Karis Average + Soft-Knee Threshold -> bloomTex[0])
@fragment
fn bloom_prefilter_frag(in: QuadOut) -> @location(0) vec4f {
  let dims = vec2f(textureDimensions(current_hdr_tex));
  let tx = 1.0 / max(dims, vec2f(1.0));
  let s0 = textureSampleLevel(current_hdr_tex, post_sampler, in.uv + vec2f(-tx.x, -tx.y), 0.0).rgb;
  let s1 = textureSampleLevel(current_hdr_tex, post_sampler, in.uv + vec2f( tx.x, -tx.y), 0.0).rgb;
  let s2 = textureSampleLevel(current_hdr_tex, post_sampler, in.uv + vec2f(-tx.x,  tx.y), 0.0).rgb;
  let s3 = textureSampleLevel(current_hdr_tex, post_sampler, in.uv + vec2f( tx.x,  tx.y), 0.0).rgb;

  let w0 = karis_weight(s0);
  let w1 = karis_weight(s1);
  let w2 = karis_weight(s2);
  let w3 = karis_weight(s3);
  let avg = (s0 * w0 + s1 * w1 + s2 * w2 + s3 * w3) / max(w0 + w1 + w2 + w3, 1e-5);
  let bright = soft_knee_extract(avg, fx.bloom_threshold);
  return vec4f(bright, 1.0);
}

// Pass 5B-1..4: Jorge Jimenez 13-Tap Energy-Preserving Downsample (CoD / UE5 standard)
@fragment
fn bloom_downsample_frag(in: QuadOut) -> @location(0) vec4f {
  let dims = vec2f(textureDimensions(current_hdr_tex));
  let tx = 1.0 / max(dims, vec2f(1.0));
  let uv = in.uv;

  let a = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f(-2.0 * tx.x,  2.0 * tx.y), 0.0).rgb;
  let b = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f( 0.0,         2.0 * tx.y), 0.0).rgb;
  let c = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f( 2.0 * tx.x,  2.0 * tx.y), 0.0).rgb;

  let d = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f(-2.0 * tx.x,  0.0), 0.0).rgb;
  let e = textureSampleLevel(current_hdr_tex, post_sampler, uv, 0.0).rgb;
  let f = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f( 2.0 * tx.x,  0.0), 0.0).rgb;

  let g = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f(-2.0 * tx.x, -2.0 * tx.y), 0.0).rgb;
  let h = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f( 0.0,        -2.0 * tx.y), 0.0).rgb;
  let i = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f( 2.0 * tx.x, -2.0 * tx.y), 0.0).rgb;

  let j = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f(-tx.x,  tx.y), 0.0).rgb;
  let k = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f( tx.x,  tx.y), 0.0).rgb;
  let l = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f(-tx.x, -tx.y), 0.0).rgb;
  let m = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f( tx.x, -tx.y), 0.0).rgb;

  let col = e * 0.125
    + (a + c + g + i) * 0.03125
    + (b + d + f + h) * 0.0625
    + (j + k + l + m) * 0.125;
  return vec4f(max(col, vec3f(0.0)), 1.0);
}

// Pass 5B-5..8: 9-Tap Tent Filter Progressive Upsample + Anamorphic Horizontal Lens Streak (Additive Blend!)
@fragment
fn bloom_upsample_frag(in: QuadOut) -> @location(0) vec4f {
  let dims = vec2f(textureDimensions(current_hdr_tex));
  let tx = (1.0 / max(dims, vec2f(1.0))) * max(fx.bloom_radius, 0.5);
  let uv = in.uv;

  // Classic 3x3 Tent Filter: [1, 2, 1; 2, 4, 2; 1, 2, 1] / 16
  let s0 = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f(-tx.x,  tx.y), 0.0).rgb;
  let s1 = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f( 0.0,   tx.y), 0.0).rgb;
  let s2 = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f( tx.x,  tx.y), 0.0).rgb;
  let s3 = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f(-tx.x,  0.0),  0.0).rgb;
  let s4 = textureSampleLevel(current_hdr_tex, post_sampler, uv,                       0.0).rgb;
  let s5 = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f( tx.x,  0.0),  0.0).rgb;
  let s6 = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f(-tx.x, -tx.y), 0.0).rgb;
  let s7 = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f( 0.0,  -tx.y), 0.0).rgb;
  let s8 = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f( tx.x, -tx.y), 0.0).rgb;

  var col = (s4 * 4.0 + (s1 + s3 + s5 + s7) * 2.0 + (s0 + s2 + s6 + s8)) * (1.0 / 16.0);

  // Cinematic Anamorphic Horizontal Lens Streak (signature Unreal / sci-fi game-engine glare on bright lights!)
  if (fx.bloom_anamorphic > 0.01) {
    let ax = tx.x * 3.2;
    let st_l1 = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f(-ax, 0.0), 0.0).rgb;
    let st_r1 = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f( ax, 0.0), 0.0).rgb;
    let st_l2 = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f(-ax * 2.2, 0.0), 0.0).rgb;
    let st_r2 = textureSampleLevel(current_hdr_tex, post_sampler, uv + vec2f( ax * 2.2, 0.0), 0.0).rgb;
    let streak = (st_l1 + st_r1) * 0.34 + (st_l2 + st_r2) * 0.16;
    // Cool-tinted anamorphic lens flare accent
    col += streak * vec3f(0.86, 0.94, 1.08) * (fx.bloom_anamorphic * 0.36);
  }

  return vec4f(col * 0.72, 1.0);
}

// Pass 5C: Final Film Post-FX + Game-Engine HDR Bloom Composite -> Swapchain Canvas
@fragment
fn post_frag(in: QuadOut) -> @location(0) vec4f {
  let centered = in.uv - vec2f(0.5);
  let r2 = dot(centered, centered);

  // Radial lens chromatic aberration (exact pixel load when CA == 0 for zero resampling softness)
  var col: vec3f;
  if (abs(fx.lens_ca) <= 0.001) {
    let dims = vec2i(textureDimensions(current_hdr_tex, 0));
    let px = clamp(vec2i(in.position.xy), vec2i(0), max(dims - vec2i(1), vec2i(0)));
    col = textureLoad(current_hdr_tex, px, 0).rgb;
  } else {
    let ca_shift = centered * (fx.lens_ca * 0.0028 * (0.30 + r2 * 2.0));
    let uv_r = clamp(in.uv + ca_shift, vec2f(0.001), vec2f(0.999));
    let uv_g = in.uv;
    let uv_b = clamp(in.uv - ca_shift, vec2f(0.001), vec2f(0.999));

    let col_r = textureSampleLevel(current_hdr_tex, post_sampler, uv_r, 0.0).r;
    let col_g = textureSampleLevel(current_hdr_tex, post_sampler, uv_g, 0.0).g;
    let col_b = textureSampleLevel(current_hdr_tex, post_sampler, uv_b, 0.0).b;
    col = vec3f(col_r, col_g, col_b);
  }

  // Add 5-level physically-based game-engine HDR bloom halo from aux_tex (bloomTex[0])
  if (fx.bloom_intensity > 0.005) {
    let bloom = textureSampleLevel(aux_tex, post_sampler, in.uv, 0.0).rgb;
    // Slight spectral chromatic dispersion on the outer halo for glass-lens authenticity
    let bloom_r = textureSampleLevel(aux_tex, post_sampler, clamp(in.uv + centered * 0.004, vec2f(0.001), vec2f(0.999)), 0.0).r;
    let bloom_b = textureSampleLevel(aux_tex, post_sampler, clamp(in.uv - centered * 0.004, vec2f(0.001), vec2f(0.999)), 0.0).b;
    let chromatic_bloom = vec3f(mix(bloom.r, bloom_r, 0.35), bloom.g, mix(bloom.b, bloom_b, 0.35));
    col += chromatic_bloom * (fx.bloom_intensity * 0.42);
  }

  // Smooth vignette (applied in HDR space before display transfer)
  let vig = 1.0 - r2 * (1.35 * fx.vignette);

  // ITU-R BT.2100 Rec.2020 HLG HDR Output Mode (preserves >1.0 specular & bloom up to 1000 nits!)
  if (fx.output_mode >= 0.5) {
    var hdr_col = apply_palette(col, i32(fx.palette_mode + 0.5));
    hdr_col *= clamp(vig, 0.25, 1.0);
    var hlg = encode_hlg_bt2020(hdr_col);
    if (fx.grain > 0.001) {
      let g = hash_grain(in.position.xy, fx.frame_index);
      hlg += vec3f(g * fx.grain * 0.65);
    }
    // True 10-bit sub-LSB triangular blue-noise dither eliminates 10-bit quantization steps in deep gradients
    hlg += tpdf_dither_rgb(in.position.xy, fx.frame_index) * (0.75 / 1023.0);
    return vec4f(clamp(hlg, vec3f(0.0), vec3f(1.0)), 1.0);
  }

  // SDR Mode: Smooth highlight shoulder roll-off so HDR cores (>1.0) & bloom halos glow without harsh clipping
  let max_c = max(col.r, max(col.g, col.b));
  if (max_c > 0.92) {
    let excess = max_c - 0.92;
    let rolled = 0.92 + (excess / (1.0 + excess * 1.45)) * 0.08;
    col *= rolled / max_c;
  }

  // Optional Cosine Palette color grading
  col = apply_palette(col, i32(fx.palette_mode + 0.5));
  col *= clamp(vig, 0.25, 1.0);

  // Fine animated film grain
  if (fx.grain > 0.001) {
    let g = hash_grain(in.position.xy, fx.frame_index);
    col += vec3f(g * fx.grain);
  }

  // Always apply sub-LSB Triangular Interleaved-Gradient Blue-Noise Dither to prevent platform re-encode color banding
  col += tpdf_dither_rgb(in.position.xy, fx.frame_index) * (0.80 / 255.0);

  return vec4f(clamp(col, vec3f(0.0), vec3f(1.0)), 1.0);
}
