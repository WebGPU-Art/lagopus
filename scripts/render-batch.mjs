#!/usr/bin/env node
// Lagopus Curated Batch 8K Level-6.0 Smooth VR180 / VR360 / Spatial / Flatscreen 8K60 Renderer
// Powered by the single-source native Rust Metal/wgpu -> 10-bit VideoToolbox pipeline:
//   - VR180: UHD 8K (7680x3840 = 3840x3840/eye @ 60fps, HEVC Main10 Level 6.0, bf=2, 5s GOP, VBV 68Mbps, 2x SSAA + st3d/sv3d)
//   - VR360: 35MP 8K-Class (5888x5888 = 5888x2944/eye @ 60fps, HEVC Main10 Level 6.0, bf=2, 5s GOP, VBV 68Mbps, 2x SSAA + st3d/sv3d)
//   - Spatial: Apple Vision Pro MV-HEVC (3840x2160/eye @ 60fps, exact rational frame PTS, 2x SSAA .mov)
//   - Flatscreen: UHD 8K60 (7680x4320 @ 60fps, HEVC Main10 Level 6.0, bf=2, 5s GOP, 2x SSAA .mp4)

import { spawn, spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { ensureFrontendBundle, ensureRustNativeBinary } from "./render-vr.mjs";
import { injectSpatialMetadataFile, inspectSpatialMetadataFile } from "./spatial-metadata.mjs";

function probeMediaDurationSec(filePath) {
  const res = spawnSync(
    "ffprobe",
    ["-v", "error", "-show_entries", "format=duration", "-of", "default=noprint_wrappers=1:nokey=1", filePath],
    { encoding: "utf8" }
  );
  if (res.status !== 0) return null;
  const v = parseFloat(String(res.stdout || "").trim());
  return Number.isFinite(v) ? v : null;
}

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "..");
const renderScript = path.join(__dirname, "render-vr.mjs");

// 3 Foundational 3D Fractal Cathedrals in VR180 (UHD 8K Level 6.0 Smooth: 3840x3840/eye = 7680x3840 @ 60fps, 2x SSAA)
export const FRACTAL_VR180_BATCH = [
  { demo: "apollonian-cathedral", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Apollonian Gasket Cathedral (VR180 8K Smooth)" },
  { demo: "kaliset-sanctuary", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Kaliset Temple Sanctuary (VR180 8K Smooth)" },
  { demo: "mandelbox-vault", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Mandelbox Architectural Vault (VR180 8K Smooth)" },
];

// 9 Shadertoy-inspired 3D Spatial Flythroughs tailored for VR180 (UHD 8K Level 6.0 Smooth: 7680x3840 @ 60fps, 2x SSAA)
export const SHADERTOY_VR180_BATCH = [
  { demo: "menger-tunnel", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Menger Sponge Cathedral (Shane/IQ)" },
  { demo: "sierpinski-vault", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Sierpinski Octahedral Vault (Knighty)" },
  { demo: "schottky-arch", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Pseudo-Kleinian Marble Aqueduct (Knighty/Jos Leys)" },
  { demo: "truchet-tubes", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, title: "3D Truchet Neon Pipe Matrix (Shane)" },
  { demo: "voronoi-cavern", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Voronoi Crystal Cavern (Shane Biomine)" },
  { demo: "gyroid-reef", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Gyroid Organic Coral Reef (Shane/Kali)" },
  { demo: "nebula-flight", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Volumetric Cosmic Nebula Flight (Nimitz)" },
  { demo: "escher-lattice", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Escher Helical Mirror Viaduct (Knighty)" },
  { demo: "circuit-trench", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Cybernetic Fractal Circuit Trench (Kali)" },
];

// 5 Original Non-Shadertoy VR180 3D Spatial Art Worlds (UHD 8K Level 6.0 Smooth: 7680x3840 @ 60fps, 2x SSAA)
export const ORIGINAL_VR180_BATCH = [
  { demo: "cathedral-glass-vr", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Gothic Stained-Glass Cathedral Nave (Original VR180)" },
  { demo: "torii-lantern-vr", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Thousand Vermilion Torii & Lanterns (Original VR180)" },
  { demo: "bamboo-mist-vr", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Sunlit Emerald Bamboo Forest & Mist (Original VR180)" },
  { demo: "kinetic-orrery-vr", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Renaissance Brass Celestial Orrery (Original VR180)" },
  { demo: "jellyfish-bloom-vr", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Bioluminescent Deep-Sea Jellyfish Bloom (Original VR180)" },
];

// 3 Alpine Forest Path-Traced Foliage & Eroded Valley VR180 Flythroughs (NVIDIA HPG 2026 vk_forest_ray_tracing)
export const FOREST_VR180_BATCH = [
  {
    demo: "alpine-forest-vr",
    stem: "alpine-forest-canopy-breakout-vr",
    mode: "vr180",
    preset: "60fps-8k",
    ssaa: 2,
    bitrate: 110,
    duration: 20,
    bgm: "zen-garden",
    params: ["flight_mode=0", "wind_speed=1.15", "veil_mist=0.58"],
    title: "Alpine Giant Fir Corridor & Canopy Valley Breakout (VR180 8K60 2xSSAA 110M)",
  },
  {
    demo: "alpine-forest-vr",
    stem: "alpine-forest-creek-slalom-vr",
    mode: "vr180",
    preset: "60fps-8k",
    ssaa: 2,
    bitrate: 110,
    duration: 15,
    bgm: "ethereal",
    params: ["flight_mode=1", "wind_speed=0.95", "veil_mist=0.52"],
    title: "Emerald Mountain Creek Slalom & Silver Birch Dappled Sun (VR180 8K60 2xSSAA 110M)",
  },
  {
    demo: "alpine-forest-vr",
    stem: "alpine-forest-sunset-godrays-vr",
    mode: "vr180",
    preset: "60fps-8k",
    ssaa: 2,
    bitrate: 110,
    duration: 15,
    bgm: "aurora-shimmer",
    params: ["flight_mode=2", "wind_speed=1.25", "veil_mist=0.82"],
    title: "Twilight Redwood Bench & Veil Sunset Volumetric God-Rays (VR180 8K60 2xSSAA 110M)",
  },
];

// 6 High-Dimensional (4D / 6D / 8D) Masterpieces in Close-Up Immersive VR180 (7680x3840 @ 60fps, 2x SSAA, ~100° stereo FOV)
export const HIGHDIM_VR180_BATCH = [
  { demo: "calabi-yau-quintic", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, camPos: "0,0,130", title: "6D Quintic Calabi-Yau Manifold (VR180 8K Close-Up)" },
  { demo: "polytope-120cell", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, camPos: "0,0,380", title: "4D Regular 120-Cell Polytope (VR180 8K Close-Up)" },
  { demo: "e8-gosset-lattice", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, camPos: "0,0,130", title: "8D E8 Exceptional Lie Group Root Lattice (VR180 8K Close-Up)" },
  { demo: "clifford-duoprism", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, camPos: "0,0,150", title: "4D Clifford Flat Torus Lacework (VR180 8K Close-Up)" },
  { demo: "hyperbolic-4d-honeycomb", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, camPos: "0,0,140", title: "4D Minkowski {4,3,5} Hyperbolic Honeycomb (VR180 8K Close-Up)" },
  { demo: "riemann-minimal-helicoid", mode: "vr180", preset: "60fps-8k", ssaa: 2, duration: 12, camPos: "0,0,130", title: "4D Bonnet Minimal-Surface Calyx (VR180 8K Close-Up)" },
];

// 6 Stereoscopic 360° Equirectangular Worlds (Vision Pro M2 Level-6.0 Smooth 35MP Stereo: 5888x5888 OU @ 60fps, 2x SSAA)
export const VR360_SHOWCASE_BATCH = [
  { demo: "biolum-abyss-360", mode: "vr360", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Bioluminescent Abyssal Dome 360 (VR360 Smooth 8K-Class)" },
  { demo: "dyson-orb-360", mode: "vr360", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Dyson Megastructure Sphere 360 (VR360 Smooth 8K-Class)" },
  { demo: "mirror-lattice-360", mode: "vr360", preset: "60fps-8k", ssaa: 2, duration: 12, title: "Infinite Mirror Crystal Lattice 360 (VR360 Smooth 8K-Class)" },
  { demo: "blackhole-lens", mode: "vr360", preset: "60fps-8k", ssaa: 2, duration: 12, camPos: "0,55,180", title: "Relativistic Black Hole Gravity Lens (VR360 Close-Up)" },
  { demo: "curl-aurora", mode: "vr360", preset: "60fps-8k", ssaa: 2, duration: 12, camPos: "0,0,60", title: "3D Curl-Noise Fluid Aurora (VR360 Close-Up)" },
  { demo: "kleinian-limit", mode: "vr360", preset: "60fps-8k", ssaa: 2, duration: 12, camPos: "0,0,90", title: "Kleinian Limit-Set Crystal Lattice (VR360 Close-Up)" },
];

// 6 High-Dimensional (4D / 6D / 8D) 2D UHD 8K60 (7680x4320 @ 60fps) Flatscreen Masters
export const HIGHDIM_SHOWCASE_BATCH = [
  { demo: "calabi-yau-quintic", mode: "2d", preset: "8k60", ssaa: 2, duration: 12, title: "6D Quintic Calabi-Yau Manifold (UHD 8K60)" },
  { demo: "polytope-120cell", mode: "2d", preset: "8k60", ssaa: 2, duration: 12, title: "4D Regular 120-Cell Polytope (UHD 8K60)" },
  { demo: "e8-gosset-lattice", mode: "2d", preset: "8k60", ssaa: 2, duration: 12, title: "8D E8 Exceptional Lie Group Root Lattice (UHD 8K60)" },
  { demo: "clifford-duoprism", mode: "2d", preset: "8k60", ssaa: 2, duration: 12, title: "4D Clifford Flat Torus Loxodromic Lacework (UHD 8K60)" },
  { demo: "hyperbolic-4d-honeycomb", mode: "2d", preset: "8k60", ssaa: 2, duration: 12, title: "4D Minkowski Space {4,3,5} Hyperbolic Honeycomb (UHD 8K60)" },
  { demo: "riemann-minimal-helicoid", mode: "2d", preset: "8k60", ssaa: 2, duration: 12, title: "4D Bonnet Associate Minimal-Surface Calyx (UHD 8K60)" },
];

// 4 Classic 2D UHD 8K60 (7680x4320 @ 60fps) Mathematical & Fractal Showcase Masters
export const OTHER_2D_BATCH = [
  { demo: "hopf-fibration", mode: "2d", preset: "8k60", ssaa: 2, duration: 12, title: "4D Hopf Fibration Stereographic Fibers (UHD 8K60)" },
  { demo: "quaternion-julia", mode: "2d", preset: "8k60", ssaa: 2, duration: 12, title: "4D Quaternion Julia Porcelain Sculpture (UHD 8K60)" },
  { demo: "lorenz-attractor", mode: "2d", preset: "8k60", ssaa: 2, duration: 12, title: "Giant Lorenz Strange Attractor Flythrough (UHD 8K60)" },
  { demo: "fractal-zoom", mode: "2d", preset: "8k60", ssaa: 2, duration: 12, title: "3D Mandelbulb Infinite Deep Zoom (UHD 8K60)" },
];

// 3 Mathematical Apple Vision Pro Spatial Video MV-HEVC Showcases (3840x2160/eye @ 60fps, 2x SSAA .mov)
export const SPATIAL_SHOWCASE_BATCH = [
  { demo: "hopf-fibration", mode: "spatial", preset: "4k-60", format: "mvhevc", ssaa: 2, duration: 12, title: "4D Hopf Fibration Spatial Window (4K60 MV-HEVC)" },
  { demo: "lorenz-attractor", mode: "spatial", preset: "4k-60", format: "mvhevc", ssaa: 2, duration: 12, title: "Giant Lorenz Strange Attractor Spatial Window (4K60 MV-HEVC)" },
  { demo: "quaternion-julia", mode: "spatial", preset: "4k-60", format: "mvhevc", ssaa: 2, duration: 12, title: "4D Quaternion Julia Spatial Window (4K60 MV-HEVC)" },
];

export const OTHER_SHOWCASE_BATCH = [...VR360_SHOWCASE_BATCH, ...OTHER_2D_BATCH];

function resolveItemOutDir(item, baseOutDir, explicitOutProvided) {
  if (explicitOutProvided) return baseOutDir;
  if (item.mode === "vr180") return path.join(baseOutDir, "moonplayer-vr180-8k");
  if (item.mode === "vr360") return path.join(baseOutDir, "moonplayer-vr360-8k");
  if (item.mode === "spatial") return path.join(baseOutDir, "visionpro-spatial-native");
  return path.join(baseOutDir, "flatscreen-8k");
}

function resolveMvhevcOutDir(item, baseOutDir, explicitOutProvided) {
  if (explicitOutProvided) return baseOutDir;
  if (item.mode === "vr180") return path.join(baseOutDir, "visionpro-vr180-mvhevc");
  if (item.mode === "vr360") return path.join(baseOutDir, "moonplayer-vr360-8k");
  if (item.mode === "spatial") return path.join(baseOutDir, "visionpro-spatial-native");
  return path.join(baseOutDir, "flatscreen-8k");
}

function expectedOutputFiles(item, itemOutDir, mvOutDir, defaultFormatMode) {
  const fmt = item.format || defaultFormatMode;
  const prefix = item.stem || item.demo;
  if (item.mode === "2d") {
    const tag = item.preset === "8k60" || item.preset === "8k" ? "8k60" : "4k60";
    return [path.join(itemOutDir, `${prefix}-${tag}.mp4`)];
  }
  if (item.mode === "spatial") {
    const mov = path.join(mvOutDir, `${prefix}-${item.preset}-spatial.mov`);
    const mp4 = path.join(itemOutDir, `${prefix}-${item.preset}_3D_LR.mp4`);
    return fmt === "both" ? [mp4, mov] : fmt === "moonplayer" ? [mp4] : [mov];
  }
  if (item.mode === "vr180") {
    const mov = path.join(mvOutDir, `${prefix}-${item.preset}-visionpro-vr180.mov`);
    const mp4 = path.join(itemOutDir, `${prefix}-${item.preset}_180_LR.mp4`);
    return fmt === "both" ? [mp4, mov] : fmt === "mvhevc" ? [mov] : [mp4];
  }
  const mov = path.join(mvOutDir, `${prefix}-${item.preset}-visionpro-vr360.mov`);
  const mp4 = path.join(itemOutDir, `${prefix}-${item.preset}_360_TB.mp4`);
  return fmt === "both" ? [mp4, mov] : fmt === "mvhevc" ? [mov] : [mp4];
}

function cleanSupersededFiles(item, itemOutDir, formatMode, verifiedTargets) {
  const fmt = item.format || formatMode;
  const producedMp4 =
    (fmt === "moonplayer" || fmt === "both") &&
    verifiedTargets.some(
      (t) => t.toLowerCase().endsWith(".mp4") && fs.existsSync(t) && fs.statSync(t).size > 1024 * 100
    );
  const producedMov =
    (fmt === "mvhevc" || fmt === "both") &&
    verifiedTargets.some(
      (t) => t.toLowerCase().endsWith(".mov") && fs.existsSync(t) && fs.statSync(t).size > 1024 * 100
    );

  const staleNames = [];
  if (item.mode === "vr180") {
    if (producedMp4) {
      staleNames.push(
        `${item.demo}-90fps-4k_180_LR.mp4`,
        `${item.demo}-60fps-4k_180_LR.mp4`
      );
      if (item.preset === "60fps-8k") {
        staleNames.push(`${item.demo}-60fps-8k-max_180_LR.mp4`);
      }
    }
    if (producedMov) {
      staleNames.push(`${item.demo}-90fps-4k-visionpro-vr180.mov`);
    }
  } else if (item.mode === "vr360") {
    if (producedMp4) {
      staleNames.push(
        `${item.demo}-60fps-4k_360_TB.mp4`,
        `${item.demo}-90fps-4k_360_TB.mp4`
      );
    }
    if (producedMov) {
      staleNames.push(`${item.demo}-60fps-4k-visionpro-vr360.mov`);
    }
  }
  for (const name of staleNames) {
    const full = path.join(itemOutDir, name);
    if (fs.existsSync(full)) {
      fs.unlinkSync(full);
      console.log(`  ✂ Removed superseded export: ${path.relative(repoRoot, full)}`);
    }
  }
}

function spawnRenderJob(cmdArgs, label) {
  return new Promise((resolve, reject) => {
    const child = spawn(process.execPath, cmdArgs, { stdio: ["ignore", "pipe", "pipe"] });
    let logBuf = "";
    child.stdout.on("data", (d) => {
      const s = d.toString("utf8");
      logBuf += s;
      for (const line of s.split("\n")) {
        if (line.startsWith("✓ ")) {
          console.log(`  [${label}] ${line}`);
        }
      }
    });
    child.stderr.on("data", (d) => {
      const s = d.toString("utf8");
      logBuf += s;
      for (const line of s.split("\n")) {
        const trimmed = line.trim();
        if (trimmed.startsWith("[rust-wgpu] frame") || trimmed.startsWith("✓ Native Rust")) {
          console.log(`  [${label}] ${trimmed}`);
        }
      }
    });
    child.on("error", reject);
    child.on("close", (code) => {
      if (code === 0) resolve();
      else reject(new Error(`Job ${label} failed with exit code ${code}:\n${logBuf.slice(-1800)}`));
    });
  });
}

async function main() {
  const args = process.argv.slice(2);
  if (args.includes("-h") || args.includes("--help")) {
    console.log(`Lagopus Curated Batch 8K Level-6.0 Smooth VR & Spatial Video Renderer
Usage: node scripts/render-batch.mjs [--group all|all-vr|forest-vr180|fractal-vr180|vr180|original|highdim-vr180|vr360|highdim|spatial|2d|others] [--duration N] [--ssaa 1|2|4] [--jobs 1] [--shards 1] [--tile-bands 0] [--yield-ms 5] [--backend auto|rust|chrome] [--format moonplayer|mvhevc|both] [--out ./exports] [--clean-old-4k] [--skip-existing] [--open]`);
    process.exit(0);
  }

  let group = "all";
  let backend = "auto";
  let durationOverride = null;
  let ssaaOverride = null;
  let concurrency = 1;
  let shards = 1;
  let tileBands = 0;
  let yieldMs = 5;
  let formatMode = "moonplayer";
  let outDir = path.join(repoRoot, "exports");
  let explicitOutProvided = false;
  let cleanOld = false;
  let skipExisting = false;
  let openFinder = false;

  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (a === "--group" && args[i + 1]) group = args[++i].toLowerCase();
    else if (a === "--backend" && args[i + 1]) backend = args[++i].toLowerCase();
    else if (a === "--duration" && args[i + 1]) durationOverride = Math.max(1, Number(args[++i]) || 12);
    else if (a === "--ssaa" && args[i + 1]) ssaaOverride = Math.max(1, Math.min(8, Math.round(Number(args[++i]) || 1)));
    else if (a === "--jobs" && args[i + 1]) concurrency = Math.max(1, Math.min(12, Math.round(Number(args[++i]) || 1)));
    else if (a === "--shards" && args[i + 1]) shards = Math.max(1, Math.min(8, Math.round(Number(args[++i]) || 1)));
    else if (a === "--tile-bands" && args[i + 1]) tileBands = Math.max(0, Math.min(64, Math.round(Number(args[++i]) || 0)));
    else if (a === "--yield-ms" && args[i + 1]) yieldMs = Math.max(0, Math.min(100, Math.round(Number(args[++i]) || 0)));
    else if (a === "--format" && args[i + 1]) formatMode = args[++i].toLowerCase();
    else if (a === "--out" && args[i + 1]) {
      outDir = path.resolve(args[++i]);
      explicitOutProvided = true;
    } else if (a === "--clean-old-4k" || a === "--clean-old") cleanOld = true;
    else if (a === "--skip-existing") skipExisting = true;
    else if (a === "--open") openFinder = true;
  }

  let jobs = [];
  if (group === "forest-vr180" || group === "forest") jobs = FOREST_VR180_BATCH;
  else if (group === "fractal-vr180") jobs = FRACTAL_VR180_BATCH;
  else if (group === "vr180") jobs = SHADERTOY_VR180_BATCH;
  else if (group === "original") jobs = ORIGINAL_VR180_BATCH;
  else if (group === "highdim") jobs = HIGHDIM_SHOWCASE_BATCH;
  else if (group === "flatscreen-8k" || group === "2d") jobs = [...HIGHDIM_SHOWCASE_BATCH, ...OTHER_2D_BATCH];
  else if (group === "highdim-vr180") jobs = HIGHDIM_VR180_BATCH;
  else if (group === "vr360") jobs = VR360_SHOWCASE_BATCH;
  else if (group === "spatial") jobs = SPATIAL_SHOWCASE_BATCH;
  else if (group === "others") jobs = OTHER_SHOWCASE_BATCH;
  else if (group === "all-vr") {
    jobs = [
      ...FRACTAL_VR180_BATCH,
      ...SHADERTOY_VR180_BATCH,
      ...ORIGINAL_VR180_BATCH,
      ...HIGHDIM_VR180_BATCH,
      ...VR360_SHOWCASE_BATCH,
      ...SPATIAL_SHOWCASE_BATCH,
    ];
  } else {
    jobs = [
      ...HIGHDIM_SHOWCASE_BATCH,
      ...OTHER_2D_BATCH,
      ...HIGHDIM_VR180_BATCH,
      ...FRACTAL_VR180_BATCH,
      ...SHADERTOY_VR180_BATCH,
      ...ORIGINAL_VR180_BATCH,
      ...VR360_SHOWCASE_BATCH,
      ...SPATIAL_SHOWCASE_BATCH,
    ];
  }

  console.log(
    `\n=== Lagopus Batch 8K Level-6.0 Smooth Render (${jobs.length} jobs, group=${group}, backend=${backend}, jobs=${concurrency}) ===\n`
  );

  // Build native Rust binary once up front; if `auto` fails to compile, fall back cleanly to Chrome and prebuild `dist/` once!
  let effectiveBackend = backend;
  if (effectiveBackend !== "chrome") {
    try {
      const rustBin = ensureRustNativeBinary({ allowBuild: true });
      if (!rustBin) {
        if (effectiveBackend === "rust") {
          throw new Error("Rust native binary could not be built (is cargo installed?).");
        }
        effectiveBackend = "chrome";
      } else {
        effectiveBackend = "rust";
      }
    } catch (err) {
      if (effectiveBackend === "rust") throw err;
      console.warn(`[render-batch] Rust prebuild failed (${err.message}); falling back to Chrome.`);
      effectiveBackend = "chrome";
    }
  }
  if (effectiveBackend === "chrome") {
    ensureFrontendBundle();
  }

  let completed = 0;
  let skipped = 0;
  let cursor = 0;
  let fatalErr = null;
  const t0 = Date.now();

  async function workerLoop(workerIdx) {
    if (workerIdx > 0) {
      await new Promise((r) => setTimeout(r, workerIdx * 350));
    }
    while (!fatalErr) {
      const idx = cursor++;
      if (idx >= jobs.length) return;
      const item = jobs[idx];
      const itemFmt = item.format || formatMode;
      const itemOutDir = resolveItemOutDir(item, outDir, explicitOutProvided);
      const itemMvOutDir = resolveMvhevcOutDir(item, outDir, explicitOutProvided);
      fs.mkdirSync(itemOutDir, { recursive: true });
      fs.mkdirSync(itemMvOutDir, { recursive: true });
      const targets = expectedOutputFiles(item, itemOutDir, itemMvOutDir, formatMode);
      const dur = durationOverride ?? item.duration ?? 12;
      const ssaa = ssaaOverride ?? item.ssaa ?? 2;

      if (
        skipExisting &&
        targets.every((t) => {
          if (!fs.existsSync(t) || fs.statSync(t).size <= 1024 * 100) return false;
          const probedDur = probeMediaDurationSec(t);
          if (probedDur === null || Math.abs(probedDur - dur) > 0.45) return false;
          if ((item.mode === "vr180" || item.mode === "vr360") && t.toLowerCase().endsWith(".mp4")) {
            const meta = inspectSpatialMetadataFile(t);
            if (!meta.hasSt3d || !meta.hasSv3d) {
              injectSpatialMetadataFile(t, t, { mode: item.mode });
            }
          }
          return true;
        })
      ) {
        console.log(`[${idx + 1}/${jobs.length}] SKIP (exists, ${dur}s verified): ${targets.map((t) => path.basename(t)).join(", ")}`);
        skipped++;
        continue;
      }

      const labelName = item.stem || item.demo;
      console.log(
        `→ [${idx + 1}/${jobs.length}] START ${item.title} (${labelName} | ${item.mode.toUpperCase()} ${item.preset} | ${dur}s | ${ssaa}x SSAA | shards=${shards} | yield=${yieldMs}ms)`
      );
      const cmdArgs = [
        renderScript,
        "--backend",
        effectiveBackend,
        "--demo",
        item.demo,
        "--mode",
        item.mode,
        "--preset",
        item.preset,
        "--ssaa",
        String(ssaa),
        "--shards",
        String(shards),
        "--tile-bands",
        String(tileBands),
        "--yield-ms",
        String(yieldMs),
        "--duration",
        String(dur),
        "--format",
        itemFmt,
        "--out",
        itemOutDir,
        "--mvhevc-out",
        itemMvOutDir,
      ];
      if (item.stem) {
        cmdArgs.push("--stem", item.stem);
      }
      if (item.bitrate) {
        cmdArgs.push("--bitrate", String(item.bitrate));
      }
      if (item.bgm) {
        cmdArgs.push("--bgm", item.bgm);
      }
      if (Array.isArray(item.params)) {
        for (const kv of item.params) {
          cmdArgs.push("--param", kv);
        }
      }
      if (item.camPos) {
        cmdArgs.push("--cam-pos", item.camPos);
      }

      let lastErr = null;
      const jobStart = Date.now();
      for (let attempt = 1; attempt <= 2; attempt++) {
        try {
          await spawnRenderJob(cmdArgs, `${idx + 1}/${jobs.length} ${item.demo}`);
          lastErr = null;
          break;
        } catch (err) {
          lastErr = err;
          if (attempt < 2) {
            console.warn(`↻ [${idx + 1}/${jobs.length}] Retrying ${item.demo} after transient error...`);
            await new Promise((r) => setTimeout(r, 1000));
          }
        }
      }
      if (!lastErr) {
        if (cleanOld) cleanSupersededFiles(item, itemOutDir, formatMode, targets);
        completed++;
        const jobSec = ((Date.now() - jobStart) / 1000).toFixed(1);
        const totalMin = ((Date.now() - t0) / 60000).toFixed(1);
        console.log(
          `✓ [${idx + 1}/${jobs.length}] DONE (${jobSec}s, elapsed ${totalMin}m) ${item.demo} -> ${targets
            .map((t) => path.relative(repoRoot, t))
            .join(", ")}`
        );
      } else {
        fatalErr = lastErr;
        console.error(`✗ [${idx + 1}/${jobs.length}] FAILED ${item.demo}:`, lastErr.message);
        return;
      }
    }
  }

  const workers = Array.from({ length: Math.min(concurrency, jobs.length) }, (_, wi) => workerLoop(wi));
  await Promise.all(workers);
  if (fatalErr) {
    process.exit(1);
  }

  const elapsedMin = ((Date.now() - t0) / 60000).toFixed(2);
  console.log(`\n✓ Batch complete in ${elapsedMin}m: ${completed} rendered, ${skipped} skipped -> ${outDir}`);
  if (openFinder && process.platform === "darwin") {
    spawnSync("open", [outDir]);
  }
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main();
}
