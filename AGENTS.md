---
description: Lagopus 3D/VR/USDZ motion trajectory continuity, watertight SDF, low-glare material, and video frame-clock invariants.
---

# Lagopus Project Engineering & Motion Continuity Rules

All future changes to USDZ 3D animations, WGSL raymarching shaders, and VR / Spatial video exporters in this repository MUST obey the following mandatory invariants:

## 1. USDZ 6DoF Animation & Trajectory Continuity (`scripts/export-usdz.mjs`)

1. **Native 90Hz Frame Rate & Calm Museum Speed**:
   - Stage metadata MUST set `timeCodesPerSecond = 90` (matching Apple Vision Pro's native `90Hz` Micro-OLED refresh) with an unhurried loop period (`LOOP_PERIOD >= 2160` frames = `>= 24.0s`; main turntable rotation `<= 15°/s`, secondary inner orbits `<= 30°/s`).
2. **Seamless Loop Wrap (Zero Duplicate Boundary Frame)**:
   - Set `startTimeCode = 0` and `endTimeCode = LOOP_PERIOD - 1` while evaluating periodic phase as `u = t / LOOP_PERIOD`. Never emit identical poses at both `0` and `endTimeCode`.
3. **Dense Rotation Sampling (Quaternion `slerp` Hemisphere Safety)**:
   - RealityKit and Quick Look convert USD Euler `.timeSamples` into quaternions (`simd_quatf`) and interpolate via shortest-path `slerp`.
   - NEVER emit 2-keyframe `[0, 360]` or `[0, 720]` rotation spans (`|Δθ| >= 180°` causes quaternion hemisphere flips, stalls, or direction reversals).
   - Every animated rotation MUST sample densely (`>= 360` keys per cycle so adjacent keyframe angular step `|Δθ| <= 3°`).
4. **Continuous $C^1$ / $C^\infty$ 3D Trajectories (Zero Chord Jumping or Disconnection)**:
   - Moving elements along curves (attractor comets, helical pearls, orbital particles, breathing fractal sub-towers) MUST NEVER:
     - quantize curve indices with `Math.floor` or `Math.round`,
     - use 3-keyframe triangular linear V-reversals (`[[0, a], [mid, b], [end, a]]`) or stationary dead-stop plateaus, or
     - traverse multi-loop chaotic spans with coarse chord keyframes that cut across empty space.
   - Always restrict periodic curve travel to a gentle single-arc span, resample constant-`dt` ODE/RK4 curves to uniform Euclidean arc length (`extractUniformArcSegment`) so chaotic velocity spikes never cause sudden jumps, and evaluate with $C^1$ Catmull-Rom cubic splines (`samplePolylineSmooth`) or exact analytical curve equations at high keyframe density (`>= 360–720` keys per cycle), keeping adjacent keyframe Euclidean steps small, smooth, and equal across the `LOOP_END -> 0` wrap.
5. **Low-Glare, Bright, Gently Textured PBR Materials**:
   - Avoid harsh dark-chrome mirror reflections (`metallic <= 0.28`, `roughness >= 0.44`, `clearcoat <= 0.10`).
   - Lift dark shadow colors into comfortable museum tones with subtle ambient `emissiveColor` fill and bind seamless 2D micro-grain textures (`UsdUVTexture`) so 6DoF stereo inspection is effortless from every angle.

## 2. Video Capture & Spatial / VR Encoding Frame Continuity

1. **Exact Rational Frame Timestamps**:
   - Offline WebCodecs `.webm` muxing (`runtime/webm-muxer.mjs`) MUST use `TimestampScale = 10_000` (`10µs`) and zero-copy `finalizeParts()` `Blob` assembly.
   - FFmpeg transcodes from offline WebCodecs captures MUST lock 1:1 frame-index timestamps (`settb=1/fps,setpts=N` with `-fps_mode cfr`) and MV-HEVC encoding (`scripts/encode-vr180-mvhevc.swift`) MUST emit exact rational `CMTime(value: frameCount, timescale: fpsInt)` so zero frames are dropped or duplicated.
2. **5-Second GOP Cadence**:
   - Always use a 5.0-second GOP (`keyFrame: i % (fps * 5) === 0`, `-g 5*fps`, `AVVideoMaxKeyFrameIntervalDurationKey: 5.0`) with VBV peak bitrate caps on MP4 outputs to prevent 1–2s rhythmic IDR decode hitches.

## 3. WGSL Raymarching SDF Watertightness

1. **Zero `1e5` Spatial-Cull Discontinuities**:
   - Sub-domain SDF functions MUST NEVER return unbounded `1e5` across hard `if` spatial cutoffs. Outside any bounding shell, return a conservative Lipschitz-safe signed bound (`bound_d + margin`) so rays decelerate smoothly before entering geometry.
   - Domain-repeated polar sectors or grid cells MUST either evaluate neighboring cells across seams or clamp distances to cell boundaries.

## 4. Repository Hygiene

- Never commit `exports/`, `dist/`, `js-out/`, or large generated media/3D binaries (`.mp4`, `.mov`, `.webm`, `.usdz`, `.wav`, `.zip`).
- Run `yarn build && yarn test` (including `tests/usdz-trajectory.test.mjs`) before opening or updating any PR.
