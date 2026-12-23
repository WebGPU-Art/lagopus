# VR180 Stereoscopic Video Pipeline for Apple Vision Pro (1st-Gen M2)

Lagopus supports rendering **all 19 WebGPU optical, fractal, Lorenz, quantum, and black-hole demos** in native **VR180 Half-Equirectangular Stereoscopic 3D (Omnidirectional Stereo / ODS)** and encoding them into **Apple Vision Pro native MV-HEVC `.mov`** files with **Apple Projected Media Profile (APMP)** metadata + synchronized slow ambient audio.

## 1st-Gen Apple Vision Pro (M2) Performance Sweet Spots

The 1st-generation Apple Vision Pro (M2) has dual Micro-OLED displays (~3660×3200 per eye) running at **90 Hz / 96 Hz**, backed by dedicated hardware VideoToolbox MV-HEVC decoding:

| Preset | Per-Eye Resolution | SBS Capture Size | Frame Rate | MV-HEVC Bitrate | Best For |
|---|---|---|---|---|---|
| `90fps-6k` *(Recommended)* | `2880 × 2880` | `5760 × 2880` | **90 fps** | `90 Mbps` | Matches Vision Pro's native **90 Hz** refresh 1:1 (zero 60→90Hz pulldown judder) while staying well inside M2's real-time hardware decode budget |
| `60fps-8k` | `3840 × 3840` | `7680 × 3840` | **60 fps** | `115 Mbps` | Maximum micro-OLED sharpness (exceeds native panel pixel density) for slow-moving geometric/fractal scenes |
| `90fps-4k` | `2048 × 2048` | `4096 × 2048` | **90 fps** | `55 Mbps` | Fast browser WebCodecs export & quick iteration at silky 90 Hz |

## How VR180 ODS Projection Works in Lagopus

- **`shaders/optics-frame.wgsl`**: When VR180 mode is enabled (`frame.vr180_mode != 0`), `compute_camera_ray` projects Side-by-Side (SBS) Left/Right 180° × 180° Half-Equirectangular rays using **Omnidirectional Stereo (ODS)** horizontal tangent eye offsets (`±IPD/2` along `cos(lon)·right - sin(lon)·forward`) so stereo depth stays comfortable across the full 180° horizontal sweep with zero vertical disparity.
- **`optics-host.mjs`**: Stage 3 (`particlePass`) automatically splits into viewport-scissored Left Eye and Right Eye sub-passes so 3D GPU particles (Lorenz 4x MSAA ribbons, Hopf Fibration, Quantum Orbital, Curl Aurora, Black Hole sparks) render with exact stereo parallax.

## 2-Step Workflow (Browser -> Vision Pro Native `.mov`)

### Step 1: Export VR180 SBS + Ambient BGM from the Browser
1. Open any demo at `http://localhost:5179/` and open the `FX & REC` tab in the floating menu.
2. Optionally toggle **`[ VR180 STEREO: ON ]`** to preview the Side-by-Side 180° stereo layout live.
3. Click **`[ OFFLINE VR180 90FPS + BGM ]`** (exports deterministic frame-exact `4096×2048` @ 90fps SBS `.webm` with 48kHz stereo Opus ambient BGM).
   - For higher per-eye resolution (`5760×2880` @ 90fps or `7680×3840` @ 60fps), call in DevTools Console:
     ```js
     await window.__lagopusRecorder.renderOfflineVR180Video({
       durationSec: 12,
       fps: 90,
       eyeSize: 2880,   // 5760x2880 SBS -> 90fps-6k Vision Pro sweet spot
       ipd: 18.0,
       bitrateMbps: 60,
     });
     ```

### Step 2: Convert SBS `.webm` to Native Apple Vision Pro MV-HEVC `.mov`
Run on macOS (uses built-in VideoToolbox hardware MV-HEVC + APMP `HalfEquirectangular` + `HFOV=180°` + `IPD=63mm`):
```bash
node scripts/encode-vr180.mjs ~/Downloads/lagopus-lorenz-attractor-vr180-90fps-*.webm out-visionpro-vr180.mov --preset 90fps-6k
```
AirDrop `out-visionpro-vr180.mov` to Apple Vision Pro and open it directly in **Files** or **Photos** — tap the immersive icon in the top-left corner to enter full 180° stereoscopic 3D!

---

## VR360 Full-Spherical (360° × 180° Over-Under ODS) Pipeline

Lagopus also supports full **360° × 180° Stereoscopic Over-Under (Top = Left Eye, Bottom = Right Eye)** rendering with pole-attenuated (`cos(lat)`) Omnidirectional Stereo (ODS), plus 3 dedicated 360° surround showcase demos:
- **`dyson-orb-360` (`DYSON ORB 360`)**: Colossal 360° geodesic Dyson-sphere megastructure, counter-rotating golden orbital rings, polar energy spires, and 32,768 swirling plasma particles.
- **`biolum-abyss-360` (`ABYSS DOME 360`)**: Bioluminescent deep-ocean Gyroid-coral sanctuary with zenith sunlight caustics and 32,768 drifting plankton motes.
- **`mirror-lattice-360` (`LATTICE 360`)**: Omnidirectional infinite octahedral KIFS crystal-mirror lattice wrapping all 6 cardinal directions (`±X, ±Y, ±Z`).

### VR360 Presets for 1st-Gen Apple Vision Pro (M2)

| Preset | Per-Eye Resolution (2:1) | Over-Under Capture Size | Frame Rate | MV-HEVC Bitrate | Best For |
|---|---|---|---|---|---|
| `60fps-4k` *(Recommended)* | `4096 × 2048` | `4096 × 4096` | **60 fps** | `75 Mbps` | Balanced 360° sharpness and fast encoding on M2 |
| `90fps-4k` | `3840 × 1920` | `3840 × 3840` | **90 fps** | `95 Mbps` | Native 90 Hz Vision Pro refresh for smooth full-sphere rotation |
| `60fps-6k` | `5760 × 2880` | `5760 × 5760` | **60 fps** | `115 Mbps` | High-density 360° micro-OLED detail for fine geometric lattices |

### VR360 2-Step Workflow
1. In `FX & REC`, cycle **`VR MODE`** to **`VR360 OU`** to preview the Over-Under 360°×180° layout live, then click **`[ OFFLINE VR360 60FPS + BGM ]`** (or run `window.__lagopusRecorder.renderOfflineVR360Video({ durationSec: 12, fps: 60, eyeWidth: 4096 })` in DevTools Console).
2. Convert the Over-Under `.webm` to native Apple Vision Pro **VR360 MV-HEVC `.mov`** (`Equirectangular` APMP, `HFOV=360°`, `IPD=63mm`) or **Moon Player / Skybox HEVC `.mp4`** (`*_360_TB.mp4`):
```bash
# Moon Player / Skybox (HEVC hvc1 *_360_TB.mp4, auto-detected 360° Over-Under)
node scripts/encode-vr360.mjs ~/Downloads/lagopus-dyson-orb-360-vr360-60fps-*.webm out-vr360 --preset 60fps-4k --format moonplayer

# Apple Vision Pro Files/Photos (native MV-HEVC .mov)
node scripts/encode-vr360.mjs ~/Downloads/lagopus-dyson-orb-360-vr360-60fps-*.webm out-visionpro-vr360.mov --preset 60fps-4k --format mvhevc
```

---

## Headless Node.js CLI Rendering (No Manual Browser Clicking)

You can render any Lagopus demo directly from the terminal using [scripts/render-vr.mjs](../scripts/render-vr.mjs), which drives local Chrome's Metal WebGPU engine headlessly via CDP and outputs ready-to-play **Moon Player** (`*_180_LR.mp4` / `*_360_TB.mp4`) and/or **Apple Vision Pro MV-HEVC** (`.mov`) files into `./exports/`:

```bash
# Render 8s VR180 Apollonian Cathedral for Moon Player (*_180_LR.mp4)
node scripts/render-vr.mjs --demo apollonian-cathedral --mode vr180 --preset 90fps-4k --duration 8 --format moonplayer --open

# Render 8s VR360 Dyson Orb for both Moon Player (*_360_TB.mp4) and Apple Files/Photos (MV-HEVC .mov)
node scripts/render-vr.mjs --demo dyson-orb-360 --mode vr360 --preset 60fps-4k --duration 8 --format both --open
```

---

## Multi-Platform Publishing, 10-Bit HLG HDR, Halton SSAA & Spatial Metadata (`st3d` / `sv3d`)

When publishing videos to streaming platforms (**YouTube / YouTube VR, DeoVR, Bilibili, Shorts / Xiaohongshu / Douyin / Reels, Vimeo**), use `--platform <name>` alongside `--hdr` and `--ssaa <1|2|4|8>`:

| `--platform` | Mode & Resolution | FPS | Default SSAA | Encoding & Metadata |
|---|---|---|---|---|
| `youtube-vr` (`quest`) | VR180 `7680 × 3840` SBS (`3840²/eye`) | **60 fps** *(avoids 90→60 judder)* | `2x Halton` | 10-bit Main10 HEVC + ISO-BMFF `st3d` (left-right) & `sv3d` (`equi` 180° crop) |
| `youtube-vr360` | VR360 `5760 × 5760` OU (`5760×2880/eye`) | **60 fps** | `2x Halton` | 10-bit Main10 HEVC + ISO-BMFF `st3d` (top-bottom) & `sv3d` (`equi` 360°) |
| `deovr` | VR180 `5760 × 2880` SBS (`2880²/eye`) | **90 fps** | `2x Halton` | 10-bit Main10 HEVC + `st3d` & `sv3d` |
| `youtube-4k` (`vimeo`) | 2D `16:9` `3840 × 2160` | **60 fps** | `4x Halton` | 10-bit Main10 HEVC (`55 Mbps`, supports `--hdr` Rec.2020 HLG) |
| `bilibili-4k` (`bilibili`) | 2D `16:9` `3840 × 2160` | **60 fps** | `4x Halton` | 10-bit Main10 HEVC (`45 Mbps`, supports `--hdr` B站 HDR 真彩) |
| `shorts` (`xiaohongshu`, `douyin`) | Portrait `9:16` `2160 × 3840` | **60 fps** | `4x Halton` | Aspect-adapted portrait FOV + 10-bit Main10 HEVC (`42 Mbps`, supports `--hdr`) |
| `visionpro` | VR180 `5760 × 2880` SBS (`2880²/eye`) | **90 fps** | `2x Halton` | Both native MV-HEVC `.mov` + 10-bit `*_180_LR.mp4` (`st3d`/`sv3d`) |

### Key Quality & Metadata Capabilities
- **10-bit ITU-R BT.2100 Rec.2020 HLG HDR (`--hdr`)**: Evaluates wide-gamut BT.2020 primaries and the official HLG (`arib-std-b67`) OETF in `shaders/optics-postfx.wgsl` (mapping diffuse scene white `1.0` to `0.75` HLG / ~203 nits while preserving specular caustics & 5-level HDR bloom up to 1000 nits), then hardware-encodes `Main 10` (`yuv420p10le`, `bt2020nc / bt2020 / arib-std-b67`). Even in SDR mode, 10-bit Main10 + Triangular Blue-Noise IGN Dithering is enabled by default to eliminate dark-gradient color banding after platform re-compression.
- **Offline Multi-Subframe Halton SSAA + Micro-Shutter Blur (`--ssaa 4 --shutter 0.5`)**: Accumulates up to 8 `(2, 3)` Halton sub-pixel jittered & micro-shutter time-offset sub-passes per frame in linear `rgba16float` HDR before bloom and tone-mapping, eliminating sub-pixel fractal/lattice shimmering.
- **Zero-Dependency Spatial Metadata Injector ([scripts/spatial-metadata.mjs](../scripts/spatial-metadata.mjs))**: Automatically invoked by the CLI VR encoders (`render-vr.mjs`, `encode-vr180.mjs`, `encode-vr360.mjs`, and `refresh-bgm.mjs`). For standalone browser recordings downloaded via `startCanvasRecording` or existing MP4 folders, run directly:
  ```bash
  # Render YouTube VR180 10-bit HLG HDR with 2x SSAA + st3d/sv3d + Light-Music BGM
  node scripts/render-vr.mjs --demo calabi-yau-quintic --platform youtube-vr --hdr --duration 12

  # Render Bilibili / YouTube 4K60 10-bit HLG HDR with 4x Halton SSAA
  node scripts/render-vr.mjs --demo e8-gosset-lattice --platform bilibili-4k --hdr --ssaa 4 --duration 12

  # Render Vertical 9:16 4K60 for Shorts / Xiaohongshu / Douyin
  node scripts/render-vr.mjs --demo polytope-120cell --platform shorts --ssaa 4 --duration 12

  # Tag a standalone browser-recorded MP4 or batch-tag existing *_180_LR / *_360_TB exports
  node scripts/spatial-metadata.mjs --mode vr180 ~/Downloads/lagopus-recording.mp4
  node scripts/spatial-metadata.mjs --batch-exports exports
  node scripts/spatial-metadata.mjs --inspect exports/calabi-yau-quintic-youtube-vr-hdr_180_LR.mp4
  ```

---

## Additional Apple Vision Pro Spatial Formats

Beyond VR180 & VR360, Lagopus also supports 3 additional Apple Vision Pro spatial media pipelines:

### 1. Apple Spatial Video (Floating 3D Window, Rectilinear MV-HEVC `.mov`)
Renders rectilinear perspective Side-by-Side stereo (`VR MODE: SPATIAL SBS`) and encodes native `hvc1 (multilayer)` MV-HEVC `.mov` with `HFOV=63.4°`, `IPD=63mm`, and rectilinear framing (opens in visionOS **Photos / Files** as a floating stereo window with feathered edges):
```bash
node scripts/render-vr.mjs --demo hopf-fibration --mode spatial --preset 2k-60 --duration 6 --format mvhevc --out ./exports/spatial-video
```

### 2. True 6DoF Animated USDZ Sculptures (Quick Look / Files / Safari / RealityKit)
Generates procedural PBR metallic/clearcoat animated `.usdz` sculptures packaged with macOS `/usr/bin/usdzip` (AirDrop to Vision Pro and place directly in your room in 6DoF):
```bash
node scripts/export-usdz.mjs --demo all --out ./exports/usdz
# Outputs: lorenz-attractor-6dof.usdz, hopf-fibration-6dof.usdz, celestial-orrery-6dof.usdz
```

### 3. True 6DoF 3D Gaussian Splatting (`.ply` for MetalSplatter / Spatial Film / RealityKit)
Exports binary little-endian 3DGS `.ply` point clouds (48,000–60,000 spherical-harmonic anisotropic splats) you can physically walk inside:
```bash
node scripts/export-gaussian-splat.mjs --demo all --out ./exports/gaussian-splats
# Outputs: quantum-orbital-3dgs.ply, nebula-spiral-3dgs.ply, curl-aurora-3dgs.ply
```
