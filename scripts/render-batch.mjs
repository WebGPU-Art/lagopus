#!/usr/bin/env node
// Lagopus Curated Batch 8K-MAX VR180 / VR360 / 4K60 Video Renderer
// Renders all VR180 works at DCI 8K+ (8192x4096 = 4096x4096/eye @ 60fps, 2x SSAA, 10-bit HEVC + st3d/sv3d)
// and all VR360 works at DCI 8K+ (8192x8192 = 8192x4096/eye @ 60fps, 10-bit HEVC + st3d/sv3d),
// with optional parallel worker execution (--jobs N) for Apple Silicon Metal + Media Engine overlap.
//
// Usage:
//   node scripts/render-batch.mjs [options]
// Options:
//   --group <all|all-vr|fractal-vr180|vr180|original|highdim-vr180|vr360|highdim|others>
//   --duration <sec>                   Override duration per video in seconds (default: per-item or 6)
//   --ssaa <1|2|4>                     Halton supersampling factor (default: per-item, 2 for VR180)
//   --jobs <1..4>                      Concurrent headless Chrome + VideoToolbox workers (default: 2)
//   --format <moonplayer|mvhevc|both>  VR output format (default: moonplayer)
//   --out <dir>                        Base output directory (default: ./exports)
//   --clean-old-4k                     Remove superseded *-4k_180_LR.mp4 / *-4k_360_TB.mp4 after each 8K render
//   --skip-existing                    Skip videos whose target 8K file already exists
//   --open                             Open output folder in Finder when finished

import { spawn, spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { injectSpatialMetadataFile, inspectSpatialMetadataFile } from "./spatial-metadata.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "..");
const renderScript = path.join(__dirname, "render-vr.mjs");

// 3 Foundational 3D Fractal Cathedrals in VR180 (DCI 8K+: 4096x4096/eye = 8192x4096 @ 60fps, 2x SSAA)
export const FRACTAL_VR180_BATCH = [
  { demo: "apollonian-cathedral", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 6, title: "Apollonian Gasket Cathedral (VR180 8K-MAX)" },
  { demo: "kaliset-sanctuary", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 6, title: "Kaliset Temple Sanctuary (VR180 8K-MAX)" },
  { demo: "mandelbox-vault", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 6, title: "Mandelbox Architectural Vault (VR180 8K-MAX)" },
];

// 9 Shadertoy-inspired 3D Spatial Flythroughs tailored for VR180 (DCI 8K+: 4096x4096/eye = 8192x4096 @ 60fps, 2x SSAA)
export const SHADERTOY_VR180_BATCH = [
  { demo: "menger-tunnel", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 6, title: "Menger Sponge Cathedral (Shane/IQ)" },
  { demo: "sierpinski-vault", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 6, title: "Sierpinski Octahedral Vault (Knighty)" },
  { demo: "schottky-arch", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 6, title: "Pseudo-Kleinian Marble Aqueduct (Knighty/Jos Leys)" },
  { demo: "truchet-tubes", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 6, title: "3D Truchet Neon Pipe Matrix (Shane)" },
  { demo: "voronoi-cavern", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 6, title: "Voronoi Crystal Cavern (Shane Biomine)" },
  { demo: "gyroid-reef", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 6, title: "Gyroid Organic Coral Reef (Shane/Kali)" },
  { demo: "nebula-flight", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 6, title: "Volumetric Cosmic Nebula Flight (Nimitz)" },
  { demo: "escher-lattice", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 6, title: "Escher Helical Mirror Viaduct (Knighty)" },
  { demo: "circuit-trench", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 6, title: "Cybernetic Fractal Circuit Trench (Kali)" },
];

// 5 Original Non-Shadertoy VR180 3D Spatial Art Worlds (DCI 8K+: 4096x4096/eye = 8192x4096 @ 60fps, 2x SSAA)
export const ORIGINAL_VR180_BATCH = [
  { demo: "cathedral-glass-vr", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 6, title: "Gothic Stained-Glass Cathedral Nave (Original VR180)" },
  { demo: "torii-lantern-vr", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 6, title: "Thousand Vermilion Torii & Lanterns (Original VR180)" },
  { demo: "bamboo-mist-vr", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 6, title: "Sunlit Emerald Bamboo Forest & Mist (Original VR180)" },
  { demo: "kinetic-orrery-vr", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 6, title: "Renaissance Brass Celestial Orrery (Original VR180)" },
  { demo: "jellyfish-bloom-vr", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 6, title: "Bioluminescent Deep-Sea Jellyfish Bloom (Original VR180)" },
];

// 6 High-Dimensional (4D / 6D / 8D) Masterpieces in VR180 Stereoscopic Mode (DCI 8K+: 8192x4096 @ 60fps, 2x SSAA, 8s)
export const HIGHDIM_VR180_BATCH = [
  { demo: "calabi-yau-quintic", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 8, subDir: "highdim", title: "6D Quintic Calabi-Yau Manifold (VR180 8K-MAX)" },
  { demo: "polytope-120cell", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 8, subDir: "highdim", title: "4D Regular 120-Cell Polytope (VR180 8K-MAX)" },
  { demo: "e8-gosset-lattice", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 8, subDir: "highdim", title: "8D E8 Exceptional Lie Group Root Lattice (VR180 8K-MAX)" },
  { demo: "clifford-duoprism", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 8, subDir: "highdim", title: "4D Clifford Flat Torus Lacework (VR180 8K-MAX)" },
  { demo: "hyperbolic-4d-honeycomb", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 8, subDir: "highdim", title: "4D Minkowski {4,3,5} Hyperbolic Honeycomb (VR180 8K-MAX)" },
  { demo: "riemann-minimal-helicoid", mode: "vr180", preset: "60fps-8k-max", ssaa: 2, duration: 8, subDir: "highdim", title: "4D Bonnet Minimal-Surface Calyx (VR180 8K-MAX)" },
];

// 6 Stereoscopic 360° Equirectangular Worlds (Vision Pro M2 Level-6.0 Smooth 35MP Stereo: 5888x5888 OU @ 60fps, 2x SSAA)
export const VR360_SHOWCASE_BATCH = [
  { demo: "biolum-abyss-360", mode: "vr360", preset: "60fps-8k", ssaa: 2, duration: 6, title: "Bioluminescent Abyssal Dome 360 (VR360 Smooth 8K-Class)" },
  { demo: "dyson-orb-360", mode: "vr360", preset: "60fps-8k", ssaa: 2, duration: 6, title: "Dyson Megastructure Sphere 360 (VR360 Smooth 8K-Class)" },
  { demo: "mirror-lattice-360", mode: "vr360", preset: "60fps-8k", ssaa: 2, duration: 6, title: "Infinite Mirror Crystal Lattice 360 (VR360 Smooth 8K-Class)" },
  { demo: "blackhole-lens", mode: "vr360", preset: "60fps-8k", ssaa: 2, duration: 6, title: "Relativistic Black Hole Gravity Lens (VR360 Smooth 8K-Class)" },
  { demo: "curl-aurora", mode: "vr360", preset: "60fps-8k", ssaa: 2, duration: 6, title: "3D Curl-Noise Fluid Aurora (VR360 Smooth 8K-Class)" },
  { demo: "kleinian-limit", mode: "vr360", preset: "60fps-8k", ssaa: 2, duration: 6, title: "Kleinian Limit-Set Crystal Lattice (VR360 Smooth 8K-Class)" },
];

// 6 High-Dimensional (4D / 6D / 8D) 2D UHD 8K60 (7680x4320 @ 60fps) Flatscreen Masters
export const HIGHDIM_SHOWCASE_BATCH = [
  { demo: "calabi-yau-quintic", mode: "2d", preset: "8k60", ssaa: 2, duration: 8, title: "6D Quintic Calabi-Yau Manifold (UHD 8K60)" },
  { demo: "polytope-120cell", mode: "2d", preset: "8k60", ssaa: 2, duration: 8, title: "4D Regular 120-Cell Polytope (UHD 8K60)" },
  { demo: "e8-gosset-lattice", mode: "2d", preset: "8k60", ssaa: 2, duration: 8, title: "8D E8 Exceptional Lie Group Root Lattice (UHD 8K60)" },
  { demo: "clifford-duoprism", mode: "2d", preset: "8k60", ssaa: 2, duration: 8, title: "4D Clifford Flat Torus Loxodromic Lacework (UHD 8K60)" },
  { demo: "hyperbolic-4d-honeycomb", mode: "2d", preset: "8k60", ssaa: 2, duration: 8, title: "4D Minkowski Space {4,3,5} Hyperbolic Honeycomb (UHD 8K60)" },
  { demo: "riemann-minimal-helicoid", mode: "2d", preset: "8k60", ssaa: 2, duration: 8, title: "4D Bonnet Associate Minimal-Surface Calyx (UHD 8K60)" },
];

// 4 Classic 2D UHD 8K60 (7680x4320 @ 60fps) Mathematical & Fractal Showcase Masters
export const OTHER_2D_BATCH = [
  { demo: "hopf-fibration", mode: "2d", preset: "8k60", ssaa: 2, duration: 6, title: "4D Hopf Fibration Stereographic Fibers (UHD 8K60)" },
  { demo: "quaternion-julia", mode: "2d", preset: "8k60", ssaa: 2, duration: 6, title: "4D Quaternion Julia Porcelain Sculpture (UHD 8K60)" },
  { demo: "lorenz-attractor", mode: "2d", preset: "8k60", ssaa: 2, duration: 10, title: "Giant Lorenz Strange Attractor Flythrough (UHD 8K60)" },
  { demo: "fractal-zoom", mode: "2d", preset: "8k60", ssaa: 2, duration: 10, title: "3D Mandelbulb Infinite Deep Zoom (UHD 8K60)" },
];

export const OTHER_SHOWCASE_BATCH = [...VR360_SHOWCASE_BATCH, ...OTHER_2D_BATCH];

function resolveItemOutDir(item, baseOutDir, explicitOutProvided) {
  if (explicitOutProvided) return baseOutDir;
  if (item.mode === "vr180") return path.join(baseOutDir, "moonplayer-vr180-8k");
  if (item.mode === "vr360") return path.join(baseOutDir, "moonplayer-vr360-8k");
  if (item.mode === "spatial") return path.join(baseOutDir, "visionpro-spatial-native");
  return path.join(baseOutDir, "flatscreen-8k");
}

function expectedOutputFiles(item, itemOutDir, formatMode) {
  if (item.mode === "2d") {
    const tag = item.preset === "8k60" || item.preset === "8k" ? "8k60" : "4k60";
    return [path.join(itemOutDir, `${item.demo}-${tag}.mp4`)];
  }
  if (item.mode === "vr180") {
    const mov = path.join(itemOutDir, `${item.demo}-${item.preset}-visionpro-vr180.mov`);
    const mp4 = path.join(itemOutDir, `${item.demo}-${item.preset}_180_LR.mp4`);
    return formatMode === "both" ? [mp4, mov] : formatMode === "mvhevc" ? [mov] : [mp4];
  }
  const mov = path.join(itemOutDir, `${item.demo}-${item.preset}-visionpro-vr360.mov`);
  const mp4 = path.join(itemOutDir, `${item.demo}-${item.preset}_360_TB.mp4`);
  return formatMode === "both" ? [mp4, mov] : formatMode === "mvhevc" ? [mov] : [mp4];
}

function newestTreeMtimeMs(targetPath) {
  if (!fs.existsSync(targetPath)) return 0;
  const st = fs.statSync(targetPath);
  if (!st.isDirectory()) return st.mtimeMs;
  let maxMs = st.mtimeMs;
  for (const ent of fs.readdirSync(targetPath, { withFileTypes: true })) {
    const m = newestTreeMtimeMs(path.join(targetPath, ent.name));
    if (m > maxMs) maxMs = m;
  }
  return maxMs;
}

function ensureSharedFrontendBuild() {
  const distIndex = path.join(repoRoot, "dist", "index.html");
  const distMtime = fs.existsSync(distIndex) ? fs.statSync(distIndex).mtimeMs : 0;
  const srcMtime = Math.max(
    newestTreeMtimeMs(path.join(repoRoot, "runtime")),
    newestTreeMtimeMs(path.join(repoRoot, "shaders")),
    newestTreeMtimeMs(path.join(repoRoot, "calcit.cirru"))
  );
  if (!distMtime || distMtime < srcMtime) {
    console.log("→ Building shared frontend bundle once before launching batch workers...");
    const b = spawnSync("yarn", ["build"], { cwd: repoRoot, stdio: "inherit" });
    if (b.status !== 0) {
      throw new Error(`yarn build failed with exit code ${b.status || 1}`);
    }
  }
}

function cleanSuperseded4kFiles(item, itemOutDir, formatMode, verifiedTargets) {
  const producedMp4 =
    (formatMode === "moonplayer" || formatMode === "both") &&
    verifiedTargets.some((t) => t.toLowerCase().endsWith(".mp4") && fs.existsSync(t) && fs.statSync(t).size > 1024 * 100);
  const producedMov =
    (formatMode === "mvhevc" || formatMode === "both") &&
    verifiedTargets.some((t) => t.toLowerCase().endsWith(".mov") && fs.existsSync(t) && fs.statSync(t).size > 1024 * 100);

  const staleNames = [];
  if (item.mode === "vr180") {
    if (producedMp4) {
      staleNames.push(`${item.demo}-90fps-4k_180_LR.mp4`, `${item.demo}-60fps-4k_180_LR.mp4`);
    }
    if (producedMov) {
      staleNames.push(`${item.demo}-90fps-4k-visionpro-vr180.mov`);
    }
  } else if (item.mode === "vr360") {
    if (producedMp4) {
      staleNames.push(`${item.demo}-60fps-4k_360_TB.mp4`, `${item.demo}-90fps-4k_360_TB.mp4`);
    }
    if (producedMov) {
      staleNames.push(`${item.demo}-60fps-4k-visionpro-vr360.mov`);
    }
  }
  for (const name of staleNames) {
    const full = path.join(itemOutDir, name);
    if (fs.existsSync(full)) {
      fs.unlinkSync(full);
      console.log(`  ✂ Removed superseded 4K export: ${path.relative(repoRoot, full)}`);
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
      logBuf += d.toString("utf8");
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
    console.log(`Lagopus Curated Batch 8K-MAX VR & 4K60 Video Renderer
Usage: node scripts/render-batch.mjs [--group all|all-vr|fractal-vr180|vr180|original|highdim-vr180|vr360|highdim|others] [--duration N] [--ssaa 1|2|4] [--jobs 2] [--format moonplayer|mvhevc|both] [--out ./exports] [--clean-old-4k] [--skip-existing] [--open]`);
    process.exit(0);
  }

  let group = "all";
  let durationOverride = null;
  let ssaaOverride = null;
  let concurrency = 2;
  let formatMode = "moonplayer";
  let outDir = path.join(repoRoot, "exports");
  let explicitOutProvided = false;
  let cleanOld4k = false;
  let skipExisting = false;
  let openFinder = false;

  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (a === "--group" && args[i + 1]) group = args[++i].toLowerCase();
    else if (a === "--duration" && args[i + 1]) durationOverride = Math.max(1, Number(args[++i]) || 6);
    else if (a === "--ssaa" && args[i + 1]) ssaaOverride = Math.max(1, Math.min(8, Math.round(Number(args[++i]) || 1)));
    else if (a === "--jobs" && args[i + 1]) concurrency = Math.max(1, Math.min(12, Math.round(Number(args[++i]) || 1)));
    else if (a === "--format" && args[i + 1]) formatMode = args[++i].toLowerCase();
    else if (a === "--out" && args[i + 1]) {
      outDir = path.resolve(args[++i]);
      explicitOutProvided = true;
    } else if (a === "--clean-old-4k") cleanOld4k = true;
    else if (a === "--skip-existing") skipExisting = true;
    else if (a === "--open") openFinder = true;
  }

  let jobs = [];
  if (group === "fractal-vr180") jobs = FRACTAL_VR180_BATCH;
  else if (group === "vr180") jobs = SHADERTOY_VR180_BATCH;
  else if (group === "original") jobs = ORIGINAL_VR180_BATCH;
  else if (group === "highdim") jobs = HIGHDIM_SHOWCASE_BATCH;
  else if (group === "flatscreen-8k" || group === "2d") jobs = [...HIGHDIM_SHOWCASE_BATCH, ...OTHER_2D_BATCH];
  else if (group === "highdim-vr180") jobs = HIGHDIM_VR180_BATCH;
  else if (group === "vr360") jobs = VR360_SHOWCASE_BATCH;
  else if (group === "others") jobs = OTHER_SHOWCASE_BATCH;
  else if (group === "all-vr") {
    jobs = [
      ...FRACTAL_VR180_BATCH,
      ...SHADERTOY_VR180_BATCH,
      ...ORIGINAL_VR180_BATCH,
      ...HIGHDIM_VR180_BATCH,
      ...VR360_SHOWCASE_BATCH,
    ];
  } else {
    jobs = [
      ...HIGHDIM_SHOWCASE_BATCH,
      ...HIGHDIM_VR180_BATCH,
      ...FRACTAL_VR180_BATCH,
      ...SHADERTOY_VR180_BATCH,
      ...ORIGINAL_VR180_BATCH,
      ...OTHER_SHOWCASE_BATCH,
    ];
  }

  console.log(
    `\n=== Lagopus Batch 8K-MAX Render (${jobs.length} jobs, group=${group}, jobs=${concurrency}, format=${formatMode}) ===\n`
  );

  ensureSharedFrontendBuild();

  let completed = 0;
  let skipped = 0;
  let cursor = 0;
  let fatalErr = null;

  async function workerLoop(workerIdx) {
    if (workerIdx > 0) {
      await new Promise((r) => setTimeout(r, workerIdx * 900));
    }
    while (!fatalErr) {
      const idx = cursor++;
      if (idx >= jobs.length) return;
      const item = jobs[idx];
      const itemOutDir = resolveItemOutDir(item, outDir, explicitOutProvided);
      fs.mkdirSync(itemOutDir, { recursive: true });
      const targets = expectedOutputFiles(item, itemOutDir, formatMode);
      const dur = durationOverride ?? item.duration ?? 6;
      const ssaa = ssaaOverride ?? item.ssaa ?? 1;

      if (
        skipExisting &&
        targets.every((t) => {
          if (!fs.existsSync(t) || fs.statSync(t).size <= 1024 * 100) return false;
          if ((item.mode === "vr180" || item.mode === "vr360") && t.toLowerCase().endsWith(".mp4")) {
            const meta = inspectSpatialMetadataFile(t);
            if (!meta.hasSt3d || !meta.hasSv3d) {
              injectSpatialMetadataFile(t, t, { mode: item.mode });
            }
          }
          return true;
        })
      ) {
        console.log(`[${idx + 1}/${jobs.length}] SKIP (exists): ${targets.map((t) => path.basename(t)).join(", ")}`);
        skipped++;
        continue;
      }

      console.log(
        `→ [${idx + 1}/${jobs.length}] START ${item.title} (${item.demo} | ${item.mode.toUpperCase()} ${item.preset} | ${dur}s | ${ssaa}x SSAA)`
      );
      const cmdArgs = [
        renderScript,
        "--demo",
        item.demo,
        "--mode",
        item.mode,
        "--preset",
        item.preset,
        "--ssaa",
        String(ssaa),
        "--duration",
        String(dur),
        "--format",
        formatMode,
        "--out",
        itemOutDir,
      ];
      let lastErr = null;
      for (let attempt = 1; attempt <= 2; attempt++) {
        try {
          await spawnRenderJob(cmdArgs, `${idx + 1}/${jobs.length} ${item.demo}`);
          lastErr = null;
          break;
        } catch (err) {
          lastErr = err;
          if (attempt < 2) {
            console.warn(`↻ [${idx + 1}/${jobs.length}] Retrying ${item.demo} after transient error...`);
            await new Promise((r) => setTimeout(r, 1500));
          }
        }
      }
      if (!lastErr) {
        if (cleanOld4k) cleanSuperseded4kFiles(item, itemOutDir, formatMode, targets);
        completed++;
        console.log(`✓ [${idx + 1}/${jobs.length}] DONE  ${item.demo} -> ${targets.map((t) => path.relative(repoRoot, t)).join(", ")}`);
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

  console.log(`\n✓ Batch complete: ${completed} rendered, ${skipped} skipped -> ${outDir}`);
  if (openFinder && process.platform === "darwin") {
    spawnSync("open", [outDir]);
  }
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main();
}
