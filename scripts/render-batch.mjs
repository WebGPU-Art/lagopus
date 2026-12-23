#!/usr/bin/env node
// Lagopus Curated Batch 4K VR180 / VR360 / 2D Video Renderer
// Renders the Shadertoy-inspired VR180 3D collection (9 demos) + 5 curated showcase demos
// at native 4K resolution (zero downscaling) into ./exports/ for Apple Vision Pro / Moon Player.
//
// Usage:
//   node scripts/render-batch.mjs [options]
// Options:
//   --group <all|vr180|others>         Which batch to render (default: all)
//   --duration <sec>                   Duration per video in seconds (default: 6)
//   --format <moonplayer|mvhevc|both>  VR output format (default: moonplayer)
//   --out <dir>                        Output directory (default: ./exports)
//   --skip-existing                    Skip videos whose target file already exists
//   --open                             Open output folder in Finder when finished

import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { injectSpatialMetadataFile, inspectSpatialMetadataFile } from "./spatial-metadata.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "..");
const renderScript = path.join(__dirname, "render-vr.mjs");

// 9 Shadertoy-inspired 3D Spatial Flythroughs tailored for VR180 (Vision Pro Micro-OLED max 8K: 3840x3840/eye @ 60fps)
export const SHADERTOY_VR180_BATCH = [
  { demo: "menger-tunnel", mode: "vr180", preset: "60fps-8k", title: "Menger Sponge Cathedral (Shane/IQ)" },
  { demo: "sierpinski-vault", mode: "vr180", preset: "60fps-8k", title: "Sierpinski Octahedral Vault (Knighty)" },
  { demo: "schottky-arch", mode: "vr180", preset: "60fps-8k", title: "Pseudo-Kleinian Marble Aqueduct (Knighty/Jos Leys)" },
  { demo: "truchet-tubes", mode: "vr180", preset: "60fps-8k", title: "3D Truchet Neon Pipe Matrix (Shane)" },
  { demo: "voronoi-cavern", mode: "vr180", preset: "60fps-8k", title: "Voronoi Crystal Cavern (Shane Biomine)" },
  { demo: "gyroid-reef", mode: "vr180", preset: "60fps-8k", title: "Gyroid Organic Coral Reef (Shane/Kali)" },
  { demo: "nebula-flight", mode: "vr180", preset: "60fps-8k", title: "Volumetric Cosmic Nebula Flight (Nimitz)" },
  { demo: "escher-lattice", mode: "vr180", preset: "60fps-8k", title: "Escher Helical Mirror Viaduct (Knighty)" },
  { demo: "circuit-trench", mode: "vr180", preset: "60fps-8k", title: "Cybernetic Fractal Circuit Trench (Kali)" },
];

// 5 Original Non-Shadertoy VR180 3D Spatial Art Worlds (Vision Pro Micro-OLED max 8K: 3840x3840/eye @ 60fps)
export const ORIGINAL_VR180_BATCH = [
  { demo: "cathedral-glass-vr", mode: "vr180", preset: "60fps-8k", title: "Gothic Stained-Glass Cathedral Nave (Original VR180)" },
  { demo: "torii-lantern-vr", mode: "vr180", preset: "60fps-8k", title: "Thousand Vermilion Torii & Lanterns (Original VR180)" },
  { demo: "bamboo-mist-vr", mode: "vr180", preset: "60fps-8k", title: "Sunlit Emerald Bamboo Forest & Mist (Original VR180)" },
  { demo: "kinetic-orrery-vr", mode: "vr180", preset: "60fps-8k", title: "Renaissance Brass Celestial Orrery (Original VR180)" },
  { demo: "jellyfish-bloom-vr", mode: "vr180", preset: "60fps-8k", title: "Bioluminescent Deep-Sea Jellyfish Bloom (Original VR180)" },
];

// 6 High-Dimensional (4D / 6D / 8D) Mathematical & Sculptural Masterpieces with Generative Light Music
export const HIGHDIM_SHOWCASE_BATCH = [
  { demo: "calabi-yau-quintic", mode: "2d", preset: "4k60", title: "6D Quintic Calabi-Yau Manifold (SU(3) Projection)" },
  { demo: "polytope-120cell", mode: "2d", preset: "4k60", title: "4D Regular 120-Cell Polytope (H4 Stereographic)" },
  { demo: "e8-gosset-lattice", mode: "2d", preset: "4k60", title: "8D E8 Exceptional Lie Group Root Lattice" },
  { demo: "clifford-duoprism", mode: "2d", preset: "4k60", title: "4D Clifford Flat Torus Loxodromic Lacework" },
  { demo: "hyperbolic-4d-honeycomb", mode: "2d", preset: "4k60", title: "4D Minkowski Space {4,3,5} Hyperbolic Honeycomb" },
  { demo: "riemann-minimal-helicoid", mode: "2d", preset: "4k60", title: "4D Bonnet Associate Minimal-Surface Calyx" },
];

// 6 High-Dimensional (4D / 6D / 8D) Masterpieces in VR180 Stereoscopic Mode + Generative Light Music
export const HIGHDIM_VR180_BATCH = [
  { demo: "calabi-yau-quintic", mode: "vr180", preset: "90fps-4k", title: "6D Quintic Calabi-Yau Manifold (VR180)" },
  { demo: "polytope-120cell", mode: "vr180", preset: "90fps-4k", title: "4D Regular 120-Cell Polytope (VR180)" },
  { demo: "e8-gosset-lattice", mode: "vr180", preset: "90fps-4k", title: "8D E8 Exceptional Lie Group Root Lattice (VR180)" },
  { demo: "clifford-duoprism", mode: "vr180", preset: "90fps-4k", title: "4D Clifford Flat Torus Lacework (VR180)" },
  { demo: "hyperbolic-4d-honeycomb", mode: "vr180", preset: "90fps-4k", title: "4D Minkowski {4,3,5} Hyperbolic Honeycomb (VR180)" },
  { demo: "riemann-minimal-helicoid", mode: "vr180", preset: "90fps-4k", title: "4D Bonnet Minimal-Surface Calyx (VR180)" },
];

// 5 Additional Mathematical / Physical Showcase Demos (VR360 max 6K 5760x2880/eye @ 60fps + 2D 4K60)
export const OTHER_SHOWCASE_BATCH = [
  { demo: "blackhole-lens", mode: "vr360", preset: "60fps-6k", title: "Relativistic Black Hole Gravity Lens (VR360)" },
  { demo: "curl-aurora", mode: "vr360", preset: "60fps-6k", title: "3D Curl-Noise Fluid Aurora (VR360)" },
  { demo: "kleinian-limit", mode: "vr360", preset: "60fps-6k", title: "Kleinian Limit-Set Crystal Lattice (VR360)" },
  { demo: "hopf-fibration", mode: "2d", preset: "4k60", title: "4D Hopf Fibration Stereographic Fibers (4K60)" },
  { demo: "quaternion-julia", mode: "2d", preset: "4k60", title: "4D Quaternion Julia Porcelain Sculpture (4K60)" },
];

function expectedOutputFiles(item, outDir, formatMode) {
  if (item.mode === "2d") return [path.join(outDir, `${item.demo}-4k60.mp4`)];
  if (item.mode === "vr180") {
    const mov = path.join(outDir, `${item.demo}-${item.preset}-visionpro-vr180.mov`);
    const mp4 = path.join(outDir, `${item.demo}-${item.preset}_180_LR.mp4`);
    return formatMode === "both" ? [mp4, mov] : formatMode === "mvhevc" ? [mov] : [mp4];
  }
  const mov = path.join(outDir, `${item.demo}-${item.preset}-visionpro-vr360.mov`);
  const mp4 = path.join(outDir, `${item.demo}-${item.preset}_360_TB.mp4`);
  return formatMode === "both" ? [mp4, mov] : formatMode === "mvhevc" ? [mov] : [mp4];
}

function main() {
  const args = process.argv.slice(2);
  if (args.includes("-h") || args.includes("--help")) {
    console.log(`Lagopus Curated Batch 4K Video Renderer
Usage: node scripts/render-batch.mjs [--group all|highdim|highdim-vr180|vr180|original|others] [--duration 6] [--format moonplayer|mvhevc|both] [--out ./exports] [--skip-existing] [--open]`);
    process.exit(0);
  }

  let group = "all";
  let durationSec = 6;
  let formatMode = "moonplayer";
  let outDir = path.join(repoRoot, "exports");
  let skipExisting = false;
  let openFinder = false;

  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (a === "--group" && args[i + 1]) group = args[++i].toLowerCase();
    else if (a === "--duration" && args[i + 1]) durationSec = Math.max(1, Number(args[++i]) || 6);
    else if (a === "--format" && args[i + 1]) formatMode = args[++i].toLowerCase();
    else if (a === "--out" && args[i + 1]) outDir = path.resolve(args[++i]);
    else if (a === "--skip-existing") skipExisting = true;
    else if (a === "--open") openFinder = true;
  }

  let jobs = [];
  if (group === "vr180") jobs = SHADERTOY_VR180_BATCH;
  else if (group === "original") jobs = ORIGINAL_VR180_BATCH;
  else if (group === "highdim") jobs = HIGHDIM_SHOWCASE_BATCH;
  else if (group === "highdim-vr180") jobs = HIGHDIM_VR180_BATCH;
  else if (group === "others") jobs = OTHER_SHOWCASE_BATCH;
  else jobs = [...HIGHDIM_SHOWCASE_BATCH, ...HIGHDIM_VR180_BATCH, ...SHADERTOY_VR180_BATCH, ...ORIGINAL_VR180_BATCH, ...OTHER_SHOWCASE_BATCH];

  console.log(`\n=== Lagopus Batch 4K Render (${jobs.length} jobs, group=${group}, duration=${durationSec}s, format=${formatMode}) ===\n`);

  let completed = 0;
  let skipped = 0;
  for (let i = 0; i < jobs.length; i++) {
    const item = jobs[i];
    const targets = expectedOutputFiles(item, outDir, formatMode);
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
      console.log(`[${i + 1}/${jobs.length}] SKIP (exists): ${targets.map((t) => path.basename(t)).join(", ")}`);
      skipped++;
      continue;
    }

    console.log(`\n[${i + 1}/${jobs.length}] ${item.title} (${item.demo} | ${item.mode.toUpperCase()} | ${item.preset})`);
    const cmdArgs = [
      renderScript,
      "--demo", item.demo,
      "--mode", item.mode,
      "--preset", item.preset,
      "--duration", String(durationSec),
      "--format", formatMode,
      "--out", outDir,
    ];
    const res = spawnSync(process.execPath, cmdArgs, { stdio: "inherit" });
    if (res.status !== 0) {
      console.error(`✗ Failed on ${item.demo} (exit ${res.status})`);
      process.exit(res.status || 1);
    }
    completed++;
  }

  console.log(`\n✓ Batch complete: ${completed} rendered, ${skipped} skipped -> ${outDir}`);
  if (openFinder && process.platform === "darwin") {
    spawnSync("open", [outDir]);
  }
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main();
}
