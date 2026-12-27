#!/usr/bin/env node
// Lagopus Unified Offline Video Renderer CLI (Zero external npm dependencies)
// Supports two single-source backends sharing `calcit.cirru` + `shaders/*.wgsl` + `runtime/audio-synth.mjs`:
//   1. `--backend rust` (default on macOS/GPU when available):
//      Native Metal/wgpu -> direct GPU 10-bit `yuv420p10le` -> hardware `hevc_videotoolbox` / MV-HEVC.
//      Eliminates WebCodecs software VP9/AV1 bottlenecks and prevents macOS WindowServer UI lag
//      via `QOS_CLASS_UTILITY` background GPU priority + Scissor tile-band fence pacing.
//   2. `--backend chrome`:
//      Legacy headless Chrome WebGPU + WebCodecs fallback.
//
// Usage:
//   node scripts/render-vr.mjs --demo xianxia-sword-array-vr --mode vr180 --preset 60fps-8k --duration 60
//   node scripts/render-vr.mjs --demo dyson-orb-360 --mode vr360 --duration 8 --format moonplayer
//   node scripts/render-vr.mjs --list-demos

import { spawn, spawnSync } from "node:child_process";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  encodeWavBytes,
  resolveMoodForDemo,
  synthesizeAmbientTrack,
} from "../runtime/audio-synth.mjs";
import { VR180_PRESETS } from "./encode-vr180.mjs";
import { VR360_PRESETS } from "./encode-vr360.mjs";
import { SPATIAL_PRESETS } from "./encode-spatial.mjs";
import { injectSpatialMetadataFile } from "./spatial-metadata.mjs";
import {
  PLATFORM_PRESETS,
  buildHevcEncodeArgs,
  buildSourceAudioPtsArgs,
  resolvePlatformPreset,
} from "./platform-presets.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "..");
const distDir = path.join(repoRoot, "dist");
const nativeCrateDir = path.join(repoRoot, "tools", "native-renderer");
const nativeManifestPath = path.join(nativeCrateDir, "Cargo.toml");
const nativeBinName =
  process.platform === "win32" ? "lagopus-native-render.exe" : "lagopus-native-render";
const nativeReleaseBin = path.join(nativeCrateDir, "target", "release", nativeBinName);
const swiftEncoderPath = path.join(__dirname, "encode-vr180-mvhevc.swift");

const MIME_TYPES = {
  ".html": "text/html; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".mjs": "application/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".wasm": "application/wasm",
};

function printHelp() {
  const platLines = Object.values(PLATFORM_PRESETS)
    .map((p) => `    ${p.id.padEnd(14)} ${p.desc}`)
    .join("\n");
  console.log(`Lagopus Unified Offline GPU VR & Multi-Platform 10-Bit / HDR Video Renderer
Usage:
  node scripts/render-vr.mjs [options]

Target Platform Shortcuts (--platform <name>):
${platLines}
    (Aliases: youtube, bilibili, vimeo, quest, portrait, xiaohongshu, douyin, reels)

Options:
  --backend <mode>      auto | rust | chrome [default: auto -> native Rust Metal/wgpu 10-bit pipeline]
  --list-demos          List all single-source demos parsed directly from calcit.cirru
  --demo <id>           Demo ID (e.g. xianxia-sword-array-vr, christmas-plaza-vr, calabi-yau-quintic,
                        apollonian-cathedral, dyson-orb-360, lorenz-attractor) [default: dyson-orb-360]
  --platform <name>     Apply canonical platform resolution, framerate, SSAA, 10-bit & VR metadata preset
  --mode <mode>         vr180 | vr360 | spatial | 2d | portrait [default: vr360]
  --preset <name>       VR180: youtube-8k60, youtube-5k60, deovr-6k90, 60fps-8k, 90fps-6k, 90fps-4k
                        VR360: youtube-6k60, 60fps-8k, 60fps-6k, 90fps-4k, 60fps-4k
                        Spatial: 4k-60, 2k-60, 1080p-60
  --format <fmt>        moonplayer (*_180_LR.mp4 / *_360_TB.mp4 + st3d/sv3d) [default], mvhevc (.mov), or both
  --hdr                 Render & encode 10-bit ITU-R BT.2100 Rec.2020 HLG HDR (Main 10 yuv420p10le)
  --10bit / --8bit      10-bit Main10 anti-banding HEVC [default: 10-bit] or legacy 8-bit SDR
  --ssaa <1|2|4|8>      Offline multi-subframe Halton supersampling + micro-shutter motion blur [default: 1, or 2-4 via --platform]
  --shutter <0..1>      Shutter angle fraction for multi-subframe motion blur [default: 0.5]
  --width <W>           Custom width for 2d/portrait mode
  --height <H>          Custom height for 2d/portrait mode
  --bitrate <Mbps>      Override output HEVC bitrate in Mbps
  --duration <sec>      Video duration in seconds [default: 8]
  --fps <N>             Override capture & output FPS
  --eye <N>             Override capture eyeSize (VR180) or eyeWidth (VR360)
  --ipd <N>             Stereo IPD in world units [default: 18.0]
  --cam-pos <x,y,z>     Override initial camera world position (e.g. 0,0,140 for close-up VR)
  --param <key=val>     Override any demo parameter by name (repeatable, Rust backend)
  --stem <name>         Optional output filename prefix override (default: <demo>)
  --mvhevc-out <dir>    Optional separate output folder for Vision Pro MV-HEVC .mov files
  --shards <1..8>       Parallel time-sharded GPU workers (1 recommended on single-GPU Mac for zero UI lag) [default: 1]
  --tile-bands <0..64>  Horizontal Scissor bands per frame (0 = auto TBDR-optimal: 16 at 8K, 10 at 4K) [default: 0]
  --yield-ms <ms>       Pause in ms between GPU bands (0 = auto adaptive WindowServer yield) [default: 0]
  --bgm <mood>          auto | ethereal | cosmic | crystal | deep-sea | quantum | cathedral | zen-garden | music-box | cyber-pulse | singing-bowl | baroque-lute | aurora-shimmer | mute [default: auto]
  --out <dir>           Output directory [default: ./exports]
  --open                Open output folder in Finder when finished`);
}

function newestMtimeMs(targetPath) {
  if (!fs.existsSync(targetPath)) return 0;
  const st = fs.statSync(targetPath);
  if (!st.isDirectory()) return st.mtimeMs;
  let maxMs = st.mtimeMs;
  for (const ent of fs.readdirSync(targetPath, { withFileTypes: true })) {
    if (ent.name === "target") continue;
    const m = newestMtimeMs(path.join(targetPath, ent.name));
    if (m > maxMs) maxMs = m;
  }
  return maxMs;
}

function hasCargoToolbar() {
  const res = spawnSync("cargo", ["--version"], { stdio: "ignore" });
  return res.status === 0;
}

export function ensureRustNativeBinary({ allowBuild = true } = {}) {
  const binMtime = fs.existsSync(nativeReleaseBin) ? fs.statSync(nativeReleaseBin).mtimeMs : 0;
  const srcMtime = Math.max(
    newestMtimeMs(nativeManifestPath),
    newestMtimeMs(path.join(nativeCrateDir, "src"))
  );
  if (binMtime && binMtime >= srcMtime) {
    return nativeReleaseBin;
  }
  if (!allowBuild || !fs.existsSync(nativeManifestPath) || !hasCargoToolbar()) {
    return binMtime ? nativeReleaseBin : null;
  }
  console.log("→ Building native Rust GPU renderer (cargo build --release)...");
  const build = spawnSync(
    "cargo",
    ["build", "--release", "--manifest-path", nativeManifestPath],
    { cwd: repoRoot, stdio: "inherit" }
  );
  if (build.status !== 0 || !fs.existsSync(nativeReleaseBin)) {
    throw new Error(`Failed building native Rust renderer (exit ${build.status || 1})`);
  }
  return nativeReleaseBin;
}

export function ensureFrontendBundle() {
  const distIndex = path.join(distDir, "index.html");
  const distMtime = fs.existsSync(distIndex) ? fs.statSync(distIndex).mtimeMs : 0;
  const srcMtime = Math.max(
    newestMtimeMs(path.join(repoRoot, "runtime")),
    newestMtimeMs(path.join(repoRoot, "shaders")),
    newestMtimeMs(path.join(repoRoot, "calcit.cirru"))
  );
  if (!distMtime || distMtime < srcMtime) {
    console.log("dist/ is missing or older than runtime/shaders — running yarn build...");
    const b = spawnSync("yarn", ["build"], { cwd: repoRoot, stdio: "inherit" });
    if (b.status !== 0) {
      throw new Error(`yarn build failed with exit code ${b.status ?? 1}`);
    }
  }
}

function parseCamPosTriplet(raw) {
  if (!raw) return null;
  const parts = String(raw)
    .split(",")
    .map((s) => Number(s.trim()));
  if (parts.length !== 3 || !parts.every((n) => Number.isFinite(n))) {
    throw new Error(`Invalid --cam-pos "${raw}". Expected three finite numbers x,y,z.`);
  }
  return parts;
}

function spawnManagedChild(cmd, cmdArgs, opts = {}) {
  const child = spawn(cmd, cmdArgs, { stdio: "inherit", ...opts });
  const done = new Promise((resolve, reject) => {
    child.on("error", reject);
    child.on("exit", (code, sig) => {
      if (code === 0) resolve();
      else reject(new Error(`${path.basename(cmd)} exited with ${code ?? sig}`));
    });
  });
  return { child, done };
}

function spawnAsync(cmd, cmdArgs, opts = {}) {
  return spawnManagedChild(cmd, cmdArgs, opts).done;
}

function runNiceSwiftEncoder(swiftArgs) {
  const useNice = process.platform === "darwin" || process.platform === "linux";
  if (useNice) {
    return spawnSync("nice", ["-n", "10", "swift", ...swiftArgs], { stdio: "inherit" });
  }
  return spawnSync("swift", swiftArgs, { stdio: "inherit" });
}

function computeGopAlignedShards(totalFrames, shardCount, gopUnit) {
  // Always split strictly on whole GOP boundaries so stream-copy concatenation preserves the published 5s keyframe cadence!
  const wholeGops = Math.floor(totalFrames / Math.max(1, gopUnit));
  const n = Math.max(1, Math.min(shardCount, wholeGops));
  if (n <= 1) {
    return [{ startFrame: 0, frameCount: totalFrames }];
  }
  const ranges = [];
  let cursor = 0;
  for (let s = 0; s < n; s++) {
    let count;
    if (s === n - 1) {
      count = totalFrames - cursor;
    } else {
      const remUnits = wholeGops - Math.floor(cursor / gopUnit);
      const unitsForShard = Math.max(1, Math.round(remUnits / (n - s)));
      count = unitsForShard * gopUnit;
    }
    ranges.push({ startFrame: cursor, frameCount: count });
    cursor += count;
  }
  return ranges.filter((r) => r.frameCount > 0);
}

function resolveDemoCardSourcePath(demoId) {
  const cleanId = String(demoId || "").trim().replace(/^:/, "");
  const candidates = [
    path.join(repoRoot, "assets", "demos", cleanId, "sheets.lgpa"),
    path.join(repoRoot, "public", "assets", "demos", cleanId, "sheets.lgpa"),
    path.join(repoRoot, "assets", "cards", `${cleanId}.cards.json`),
    path.join(repoRoot, "assets", "demos", cleanId, "cards.json"),
  ];
  for (const c of candidates) {
    if (fs.existsSync(c) && fs.statSync(c).isFile()) {
      return c;
    }
  }
  return null;
}

function isLexicallyContained(baseDir, candidatePath) {
  const rel = path.relative(path.resolve(baseDir), path.resolve(candidatePath));
  return rel === "" || (!rel.startsWith("..") && !path.isAbsolute(rel));
}

function isRealpathContainedFile(baseDir, candidatePath) {
  if (!fs.existsSync(baseDir) || !fs.existsSync(candidatePath)) return false;
  try {
    const baseReal = fs.realpathSync(baseDir);
    const candReal = fs.realpathSync(candidatePath);
    const rel = path.relative(baseReal, candReal);
    return (
      rel !== "" &&
      !rel.startsWith("..") &&
      !path.isAbsolute(rel) &&
      fs.statSync(candReal).isFile()
    );
  } catch (_e) {
    return false;
  }
}

/**
 * Resolves an HTTP request URL against `rootDir` (`dist/`) and `repoAssetsDir` (`<repo>/assets`)
 * with strict separator-aware lexical AND `realpathSync` symlink boundary enforcement.
 */
export function resolveStaticServerTarget(rootDir, repoAssetsDir, rawReqUrl) {
  let urlPath = "/";
  try {
    urlPath = decodeURIComponent(new URL(rawReqUrl, "http://127.0.0.1").pathname);
  } catch (_e) {
    return { status: 400, message: "Bad Request" };
  }
  if (urlPath.includes("\0")) {
    return { status: 400, message: "Bad Request" };
  }

  const relReq = urlPath === "/" ? "index.html" : urlPath.replace(/^\/+/, "");
  const distCandidate = path.resolve(rootDir, relReq);
  if (!isLexicallyContained(rootDir, distCandidate)) {
    return { status: 403, message: "Forbidden" };
  }
  if (isRealpathContainedFile(rootDir, distCandidate)) {
    return { status: 200, filePath: fs.realpathSync(distCandidate) };
  }
  if (
    fs.existsSync(distCandidate) &&
    !fs.statSync(distCandidate).isDirectory() &&
    !isRealpathContainedFile(rootDir, distCandidate)
  ) {
    return { status: 403, message: "Forbidden" };
  }

  if (urlPath === "/assets" || urlPath.startsWith("/assets/")) {
    const assetRel = urlPath.replace(/^\/assets\/?/, "");
    const repoAssetCandidate = path.resolve(repoAssetsDir, assetRel);
    if (!isLexicallyContained(repoAssetsDir, repoAssetCandidate)) {
      return { status: 403, message: "Forbidden" };
    }
    if (isRealpathContainedFile(repoAssetsDir, repoAssetCandidate)) {
      return { status: 200, filePath: fs.realpathSync(repoAssetCandidate) };
    }
    if (fs.existsSync(repoAssetCandidate)) {
      return { status: 403, message: "Forbidden" };
    }
    return { status: 404, message: "Not Found" };
  }

  const spaFallback = path.resolve(rootDir, "index.html");
  if (!isRealpathContainedFile(rootDir, spaFallback)) {
    return { status: 404, message: "Not Found" };
  }
  return { status: 200, filePath: fs.realpathSync(spaFallback) };
}

async function runRustEncodePass({
  rustBin,
  demo,
  mode,
  width,
  height,
  fps,
  totalFrames,
  hdr,
  bitDepth,
  ssaa,
  shutter,
  ipd,
  bitrateMbps,
  intraFast = false,
  audioWavPath = null,
  outFile,
  shards = 1,
  tileBands = 4,
  yieldMs = 0,
  camPos = null,
  paramOverrides = [],
  tempDir,
}) {
  const gopUnit = intraFast ? 15 : Math.max(60, fps * 5);
  const ranges = computeGopAlignedShards(totalFrames, shards, gopUnit);
  let pinnedCardDeckPath = null;
  if (ranges.length > 1) {
    const srcDeck = resolveDemoCardSourcePath(demo);
    if (srcDeck) {
      pinnedCardDeckPath = path.join(tempDir, `pinned-deck${path.extname(srcDeck) || ".json"}`);
      fs.copyFileSync(srcDeck, pinnedCardDeckPath);
    }
  }

  const effTileBands =
    tileBands > 0
      ? tileBands
      : width * height >= 7680 * 3840
        ? 16
        : width * height >= 3840 * 2160
          ? 10
          : 6;
  const effYieldMs = ranges.length > 1 ? Math.max(yieldMs, 4) : yieldMs;
  if (ranges.length > 1 && process.platform === "darwin") {
    console.log(
      `ℹ Note: running ${ranges.length} concurrent Metal shards with ${effTileBands} bands + ${effYieldMs}ms yield (use --shards 1 for lowest desktop GPU contention).`
    );
  }

  const buildWorkerArgs = ({ startFrame, frameCount, targetPath, withAudio }) => {
    const a = [
      "--repo",
      repoRoot,
      "--demo",
      demo,
      "--mode",
      mode,
      "--width",
      String(width),
      "--height",
      String(height),
      "--fps",
      String(fps),
      "--start-frame",
      String(startFrame),
      "--frames",
      String(frameCount),
      "--bit-depth",
      String(bitDepth),
      "--ssaa",
      String(ssaa),
      "--shutter",
      String(shutter),
      "--ipd",
      String(ipd),
      "--bitrate",
      String(Math.round(bitrateMbps)),
      "--tile-bands",
      String(effTileBands),
      "--yield-ms",
      String(effYieldMs),
    ];
    if (hdr) a.push("--hdr");
    if (intraFast) a.push("--intra-fast");
    if (camPos) a.push("--cam-pos", camPos);
    if (pinnedCardDeckPath) a.push("--card-deck", pinnedCardDeckPath);
    for (const kv of paramOverrides) {
      a.push("--param", kv);
    }
    if (withAudio && audioWavPath) {
      a.push("--audio-wav", audioWavPath);
    }
    a.push("--out", targetPath);
    return a;
  };

  if (ranges.length === 1) {
    await spawnAsync(
      rustBin,
      buildWorkerArgs({
        startFrame: 0,
        frameCount: totalFrames,
        targetPath: outFile,
        withAudio: true,
      })
    );
    return;
  }

  console.log(
    `→ Launching ${ranges.length} parallel GOP-aligned Rust GPU + VideoToolbox shards (${ranges
      .map((r) => `${r.startFrame}..${r.startFrame + r.frameCount}`)
      .join(", ")})...`
  );
  const ext = path.extname(outFile) || ".mp4";
  const shardFiles = ranges.map((_, idx) => path.join(tempDir, `shard-${idx}${ext}`));
  const workers = ranges.map((r, idx) =>
    spawnManagedChild(
      rustBin,
      buildWorkerArgs({
        startFrame: r.startFrame,
        frameCount: r.frameCount,
        targetPath: shardFiles[idx],
        withAudio: false,
      })
    )
  );
  try {
    await Promise.all(workers.map((w) => w.done));
  } catch (err) {
    for (const w of workers) {
      if (w.child.exitCode === null && w.child.signalCode === null) {
        try {
          w.child.kill("SIGTERM");
        } catch (_e) {}
      }
    }
    await Promise.race([
      Promise.allSettled(workers.map((w) => w.done)),
      new Promise((r) => setTimeout(r, 2500)),
    ]);
    for (const w of workers) {
      if (w.child.exitCode === null && w.child.signalCode === null) {
        try {
          w.child.kill("SIGKILL");
        } catch (_e) {}
      }
    }
    await Promise.allSettled(workers.map((w) => w.done));
    throw err;
  }

  const concatListPath = path.join(tempDir, "shards-concat.txt");
  const concatBody = shardFiles
    .map((f) => `file '${f.replace(/'/g, "'\\''")}'`)
    .join("\n");
  fs.writeFileSync(concatListPath, `${concatBody}\n`, "utf8");

  const exactDur = (totalFrames / fps).toFixed(6);
  const ffArgs = ["-y", "-loglevel", "warning", "-f", "concat", "-safe", "0", "-i", concatListPath];
  if (audioWavPath) {
    ffArgs.push(
      "-stream_loop",
      "-1",
      "-i",
      audioWavPath,
      "-map",
      "0:v:0",
      "-map",
      "1:a:0",
      "-c:v",
      "copy",
      "-tag:v",
      "hvc1",
      "-c:a",
      "aac",
      "-b:a",
      "192k",
      "-t",
      exactDur
    );
  } else {
    ffArgs.push("-c:v", "copy", "-tag:v", "hvc1");
  }
  ffArgs.push("-movflags", "+faststart", outFile);
  const muxRes = spawnSync("ffmpeg", ffArgs, { stdio: "inherit" });
  if (muxRes.status !== 0) {
    throw new Error(`ffmpeg lossless shard concat failed with status ${muxRes.status || 1}`);
  }
}

async function renderWithRustBackend({
  rustBin,
  demo,
  stemOverride,
  mvhevcOutDir,
  platform,
  mode,
  presetName,
  formatMode,
  durationSec,
  fpsOverride,
  eyeOverride,
  widthOverride,
  heightOverride,
  bitrateOverride,
  hdr,
  bitDepth,
  ssaa,
  shutter,
  ipd,
  bgmMood,
  outDir,
  shards,
  tileBands,
  yieldMs,
  camPos,
  paramOverrides,
  tempRoot,
}) {
  const hdrSuffix = hdr ? "-hdr" : "";
  const hdrTag = hdr ? "HLG-HDR10bit" : `${bitDepth}bit-SDR`;
  const effectiveVrBitrate = bitrateOverride || (platform && platform.bitrateMbps) || null;
  const namePrefix = stemOverride || demo;
  const targetMvDir = mvhevcOutDir || outDir;
  fs.mkdirSync(targetMvDir, { recursive: true });

  // Synthesize seamless 48kHz stereo ambient soundtrack directly in Node (100% shared audio-synth.mjs)
  let audioWavPath = null;
  if (bgmMood !== "mute") {
    const resolvedMood = resolveMoodForDemo(demo, bgmMood);
    if (resolvedMood !== "mute") {
      const track = synthesizeAmbientTrack({
        durationSec: Math.max(4, durationSec) + 0.25,
        sampleRate: 48000,
        mood: resolvedMood,
        demoId: demo,
        volume: 0.72,
        fadeInSec: Math.min(1.5, durationSec * 0.2),
        fadeOutSec: Math.min(2.0, durationSec * 0.25),
      });
      audioWavPath = path.join(tempRoot, "bgm.wav");
      fs.writeFileSync(audioWavPath, encodeWavBytes(track.left, track.right, track.sampleRate));
      console.log(`♪ Synthesized 48kHz stereo ambient BGM (${track.mood}) for "${demo}"`);
    }
  }

  if (mode === "vr180") {
    const preset = VR180_PRESETS[presetName];
    if (!preset) throw new Error(`Unknown VR180 preset "${presetName}"`);
    const fps = fpsOverride || preset.fps;
    const eyeW = (eyeOverride || preset.eyeW) & ~1;
    const eyeH = (eyeOverride || preset.eyeH) & ~1;
    const width = (eyeW * 2) & ~3;
    const height = eyeH & ~1;
    const totalFrames = Math.max(1, Math.round(durationSec * fps));
    const bitrateMbps = effectiveVrBitrate || preset.bitrateMbps;
    const stemBase = platform
      ? `${namePrefix}-${platform.id}${hdrSuffix}`
      : `${namePrefix}-${presetName}${hdrSuffix}`;
    const moonOutput = path.join(
      outDir,
      stemBase.endsWith("_180_LR") ? `${stemBase}.mp4` : `${stemBase}_180_LR.mp4`
    );
    const mvhevcOutput = path.join(targetMvDir, `${stemBase}-visionpro-vr180.mov`);

    console.log(
      `→ [Rust Metal/wgpu] VR180 SBS (${hdrTag}, ${ssaa}x SSAA): ${width}x${height} @ ${fps}fps (${durationSec}s, ${totalFrames} frames, bands=${tileBands}, shards=${shards})...`
    );

    let swiftSource = null;
    if (formatMode === "moonplayer" || formatMode === "both") {
      const stagingMp4 = path.join(tempRoot, "staging-vr180.mp4");
      await runRustEncodePass({
        rustBin,
        demo,
        mode: "vr180",
        width,
        height,
        fps,
        totalFrames,
        hdr,
        bitDepth,
        ssaa,
        shutter,
        ipd,
        bitrateMbps,
        audioWavPath,
        outFile: stagingMp4,
        shards,
        tileBands,
        yieldMs,
        camPos,
        paramOverrides,
        tempDir: tempRoot,
      });
      injectSpatialMetadataFile(stagingMp4, moonOutput, { mode: "vr180" });
      console.log(
        `✓ Ready for YouTube VR / DeoVR / Quest / Moon Player (${hdr ? "10-bit HLG HDR" : `${bitDepth}-bit`} + st3d/sv3d): ${moonOutput}`
      );
      swiftSource = moonOutput;
    }

    if (formatMode === "mvhevc" || formatMode === "both") {
      if (!swiftSource) {
        swiftSource = path.join(tempRoot, "intermediate-vr180.mov");
        await runRustEncodePass({
          rustBin,
          demo,
          mode: "vr180",
          width,
          height,
          fps,
          totalFrames,
          hdr: false,
          bitDepth: 8,
          ssaa,
          shutter,
          ipd,
          bitrateMbps: Math.max(240, Math.round(bitrateMbps * 3.0)),
          intraFast: true,
          audioWavPath,
          outFile: swiftSource,
          shards,
          tileBands,
          yieldMs,
          camPos,
          paramOverrides,
          tempDir: tempRoot,
        });
      }
      const swRes = runNiceSwiftEncoder([
        swiftEncoderPath,
        "--exact-frame-pts",
        swiftSource,
        mvhevcOutput,
        String(bitrateMbps),
        String(eyeW),
        String(eyeH),
      ]);
      if (swRes.status !== 0) throw new Error(`Swift VR180 MV-HEVC encoder failed (${swRes.status || 1})`);
      console.log(`✓ Ready for Apple Vision Pro Files/Photos (MV-HEVC): ${mvhevcOutput}`);
    }
    return;
  }

  if (mode === "vr360") {
    const preset = VR360_PRESETS[presetName];
    if (!preset) throw new Error(`Unknown VR360 preset "${presetName}"`);
    const fps = fpsOverride || preset.fps;
    const eyeW = (eyeOverride || preset.eyeW) & ~3;
    const eyeH = (eyeOverride ? eyeW >> 1 : preset.eyeH) & ~1;
    const width = eyeW;
    const height = (eyeH * 2) & ~1;
    const totalFrames = Math.max(1, Math.round(durationSec * fps));
    const bitrateMbps = effectiveVrBitrate || preset.bitrateMbps;
    const stemBase = platform
      ? `${namePrefix}-${platform.id}${hdrSuffix}`
      : `${namePrefix}-${presetName}${hdrSuffix}`;
    const moonOutput = path.join(
      outDir,
      stemBase.endsWith("_360_TB") ? `${stemBase}.mp4` : `${stemBase}_360_TB.mp4`
    );
    const mvhevcOutput = path.join(targetMvDir, `${stemBase}-visionpro-vr360.mov`);

    console.log(
      `→ [Rust Metal/wgpu] VR360 Over-Under (${hdrTag}, ${ssaa}x SSAA): ${width}x${height} (${eyeW}x${eyeH}/eye) @ ${fps}fps (${durationSec}s, ${totalFrames} frames, bands=${tileBands}, shards=${shards})...`
    );

    let swiftSource = null;
    if (formatMode === "moonplayer" || formatMode === "both") {
      const stagingMp4 = path.join(tempRoot, "staging-vr360.mp4");
      await runRustEncodePass({
        rustBin,
        demo,
        mode: "vr360",
        width,
        height,
        fps,
        totalFrames,
        hdr,
        bitDepth,
        ssaa,
        shutter,
        ipd,
        bitrateMbps,
        audioWavPath,
        outFile: stagingMp4,
        shards,
        tileBands,
        yieldMs,
        camPos,
        paramOverrides,
        tempDir: tempRoot,
      });
      injectSpatialMetadataFile(stagingMp4, moonOutput, { mode: "vr360" });
      console.log(
        `✓ Ready for YouTube VR / Quest / Moon Player VR360 (${hdr ? "10-bit HLG HDR" : `${bitDepth}-bit`} + st3d/sv3d): ${moonOutput}`
      );
      swiftSource = moonOutput;
    }

    if (formatMode === "mvhevc" || formatMode === "both") {
      if (!swiftSource) {
        swiftSource = path.join(tempRoot, "intermediate-vr360.mov");
        await runRustEncodePass({
          rustBin,
          demo,
          mode: "vr360",
          width,
          height,
          fps,
          totalFrames,
          hdr: false,
          bitDepth: 8,
          ssaa,
          shutter,
          ipd,
          bitrateMbps: Math.max(240, Math.round(bitrateMbps * 3.0)),
          intraFast: true,
          audioWavPath,
          outFile: swiftSource,
          shards,
          tileBands,
          yieldMs,
          camPos,
          paramOverrides,
          tempDir: tempRoot,
        });
      }
      const swRes = runNiceSwiftEncoder([
        swiftEncoderPath,
        "--exact-frame-pts",
        swiftSource,
        mvhevcOutput,
        String(bitrateMbps),
        String(eyeW),
        String(eyeH),
        "vr360",
      ]);
      if (swRes.status !== 0) throw new Error(`Swift VR360 MV-HEVC encoder failed (${swRes.status || 1})`);
      console.log(`✓ Ready for Apple Vision Pro Files/Photos 360° (MV-HEVC): ${mvhevcOutput}`);
    }
    return;
  }

  if (mode === "spatial") {
    const preset = SPATIAL_PRESETS[presetName];
    if (!preset) throw new Error(`Unknown Spatial Video preset "${presetName}"`);
    const fps = fpsOverride || preset.fps;
    const eyeW = (eyeOverride || preset.eyeW) & ~1;
    const eyeH = (eyeOverride ? Math.round((eyeW * 9) / 16) : preset.eyeH) & ~1;
    const width = (eyeW * 2) & ~3;
    const height = eyeH;
    const totalFrames = Math.max(1, Math.round(durationSec * fps));
    const bitrateMbps = effectiveVrBitrate || preset.bitrateMbps;
    const baseStem = `${namePrefix}-${presetName}`;
    const moonOutput = path.join(outDir, `${baseStem}_3D_LR.mp4`);
    const mvhevcOutput = path.join(targetMvDir, `${baseStem}-spatial.mov`);

    console.log(
      `→ [Rust Metal/wgpu] Apple Spatial Video SBS (${ssaa}x SSAA): ${width}x${height} (${eyeW}x${eyeH}/eye) @ ${fps}fps (${durationSec}s, ${totalFrames} frames, bands=${tileBands}, shards=${shards})...`
    );

    let swiftSource = null;
    if (formatMode === "moonplayer" || formatMode === "both") {
      await runRustEncodePass({
        rustBin,
        demo,
        mode: "spatial",
        width,
        height,
        fps,
        totalFrames,
        hdr: false,
        bitDepth: 10,
        ssaa,
        shutter,
        ipd,
        bitrateMbps,
        audioWavPath,
        outFile: moonOutput,
        shards,
        tileBands,
        yieldMs,
        camPos,
        paramOverrides,
        tempDir: tempRoot,
      });
      console.log(`✓ Ready for Moon Player 3D SBS Window (_3D_LR): ${moonOutput}`);
      swiftSource = moonOutput;
    }

    if (formatMode === "mvhevc" || formatMode === "both") {
      if (!swiftSource) {
        swiftSource = path.join(tempRoot, "intermediate-spatial.mov");
        await runRustEncodePass({
          rustBin,
          demo,
          mode: "spatial",
          width,
          height,
          fps,
          totalFrames,
          hdr: false,
          bitDepth: 8,
          ssaa,
          shutter,
          ipd,
          bitrateMbps: Math.max(220, Math.round(bitrateMbps * 3.2)),
          intraFast: true,
          audioWavPath,
          outFile: swiftSource,
          shards,
          tileBands,
          yieldMs,
          camPos,
          paramOverrides,
          tempDir: tempRoot,
        });
      }
      const swRes = runNiceSwiftEncoder([
        swiftEncoderPath,
        "--exact-frame-pts",
        swiftSource,
        mvhevcOutput,
        String(bitrateMbps),
        String(eyeW),
        String(eyeH),
        "spatial",
      ]);
      if (swRes.status !== 0) throw new Error(`Swift Spatial MV-HEVC encoder failed (${swRes.status || 1})`);
      console.log(`✓ Ready for Apple Vision Pro Spatial Video (Photos / Files MV-HEVC): ${mvhevcOutput}`);
    }
    return;
  }

  // 2D / 9:16 Portrait
  const isPortrait = mode === "portrait";
  const is8k2d = !isPortrait && (presetName === "8k60" || presetName === "8k");
  const targetW =
    (widthOverride || (platform && platform.width) || (isPortrait ? 2160 : is8k2d ? 7680 : 3840)) & ~3;
  const targetH =
    (heightOverride || (platform && platform.height) || (isPortrait ? 3840 : is8k2d ? 4320 : 2160)) & ~1;
  const targetFps = fpsOverride || (platform && platform.fps) || 60;
  const targetBitrate =
    bitrateOverride || (platform && platform.bitrateMbps) || (isPortrait ? 42 : is8k2d ? 82 : 48);
  const totalFrames = Math.max(1, Math.round(durationSec * targetFps));
  const is8kTag = targetW >= 7680 || presetName === "8k60" || presetName === "8k";
  const tag = platform
    ? `${platform.suffix}${hdrSuffix}`
    : isPortrait
      ? `9x16-4k60${hdrSuffix}`
      : `${is8kTag ? "8k60" : "4k60"}${hdrSuffix}`;
  const outMp4 = path.join(outDir, `${namePrefix}-${tag}.mp4`);

  console.log(
    `→ [Rust Metal/wgpu] ${isPortrait ? "Vertical 9:16 Portrait" : "2D 16:9"} (${hdrTag}, ${ssaa}x SSAA): ${targetW}x${targetH} @ ${targetFps}fps (${durationSec}s, ${totalFrames} frames, bands=${tileBands}, shards=${shards})...`
  );
  await runRustEncodePass({
    rustBin,
    demo,
    mode,
    width: targetW,
    height: targetH,
    fps: targetFps,
    totalFrames,
    hdr,
    bitDepth,
    ssaa,
    shutter,
    ipd,
    bitrateMbps: targetBitrate,
    audioWavPath,
    outFile: outMp4,
    shards,
    tileBands,
    yieldMs,
    camPos,
    paramOverrides,
    tempDir: tempRoot,
  });
  console.log(
    `✓ Saved ${isPortrait ? "9:16 Portrait" : "2D"} ${hdr ? "10-bit HLG HDR" : `${bitDepth}-bit`} HEVC MP4: ${outMp4}`
  );
}

function findChromeBinary() {
  if (process.env.CHROME_PATH && fs.existsSync(process.env.CHROME_PATH)) {
    return process.env.CHROME_PATH;
  }
  const candidates = [
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    "/Applications/Chromium.app/Contents/MacOS/Chromium",
    "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge",
    "/usr/bin/google-chrome",
    "/usr/bin/chromium",
    "/usr/bin/chromium-browser",
  ];
  for (const c of candidates) {
    if (fs.existsSync(c)) return c;
  }
  throw new Error("Chrome/Chromium binary not found. Set CHROME_PATH=/path/to/chrome.");
}

function startStaticServer(rootDir) {
  const repoAssetsDir = path.join(repoRoot, "assets");
  return new Promise((resolve, reject) => {
    const server = http.createServer((req, res) => {
      const resolved = resolveStaticServerTarget(rootDir, repoAssetsDir, req.url || "/");
      if (resolved.status !== 200) {
        res.writeHead(resolved.status);
        res.end(resolved.message);
        return;
      }
      const ext = path.extname(resolved.filePath).toLowerCase();
      res.writeHead(200, { "Content-Type": MIME_TYPES[ext] || "application/octet-stream" });
      fs.createReadStream(resolved.filePath).pipe(res);
    });
    server.on("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const addr = server.address();
      resolve({ server, port: addr.port });
    });
  });
}

class CdpClient {
  constructor(wsUrl) {
    this.wsUrl = wsUrl;
    this.nextId = 1;
    this.pending = new Map();
    this.ws = null;
  }

  connect() {
    return new Promise((resolve, reject) => {
      const ws = new WebSocket(this.wsUrl);
      this.ws = ws;
      ws.addEventListener("open", () => resolve());
      ws.addEventListener("error", (ev) =>
        reject(new Error(`CDP WebSocket error: ${ev.message || "failed"}`))
      );
      ws.addEventListener("message", (ev) => {
        const msg = JSON.parse(String(ev.data));
        if (msg.method === "Runtime.consoleAPICalled" && msg.params) {
          const lvl = msg.params.type;
          if (lvl === "error" || lvl === "warning") {
            const txt = (msg.params.args || [])
              .map((a) => a.value ?? a.description ?? "")
              .join(" ");
            if (txt) console.error(`[chrome ${lvl}] ${txt}`);
          }
        }
        if (msg.id && this.pending.has(msg.id)) {
          const { resolve: res, reject: rej } = this.pending.get(msg.id);
          this.pending.delete(msg.id);
          if (msg.error) {
            rej(new Error(`CDP error (${msg.error.code}): ${msg.error.message}`));
          } else {
            res(msg.result);
          }
        }
      });
    });
  }

  send(method, params = {}, sessionId = undefined) {
    return new Promise((resolve, reject) => {
      const id = this.nextId++;
      this.pending.set(id, { resolve, reject });
      const payload = { id, method, params };
      if (sessionId) payload.sessionId = sessionId;
      this.ws.send(JSON.stringify(payload));
    });
  }

  close() {
    if (this.ws && this.ws.readyState <= 1) {
      this.ws.close();
    }
  }
}

function launchHeadlessChrome(chromeBin, profileDir) {
  return new Promise((resolve, reject) => {
    const chromeArgs = [
      "--headless=new",
      "--remote-debugging-port=0",
      `--user-data-dir=${profileDir}`,
      "--enable-unsafe-webgpu",
      "--use-angle=metal",
      "--autoplay-policy=no-user-gesture-required",
      "--disable-background-timer-throttling",
      "--disable-renderer-backgrounding",
      "--disable-backgrounding-occluded-windows",
      "--js-flags=--max-old-space-size=8192",
      "--no-first-run",
      "--no-default-browser-check",
      "--window-size=1280,720",
      "about:blank",
    ];
    const proc = spawn(chromeBin, chromeArgs, { stdio: ["ignore", "pipe", "pipe"] });
    let stderrBuf = "";
    let resolved = false;
    const timeout = setTimeout(() => {
      if (!resolved) {
        proc.kill("SIGKILL");
        reject(new Error(`Timed out waiting for Chrome DevTools WS.\n${stderrBuf}`));
      }
    }, 15000);

    proc.stderr.on("data", (chunk) => {
      const text = chunk.toString("utf8");
      stderrBuf += text;
      const match = stderrBuf.match(/DevTools listening on (ws:\/\/[^\s]+)/);
      if (match && !resolved) {
        resolved = true;
        clearTimeout(timeout);
        resolve({ proc, wsUrl: match[1] });
      }
    });
    proc.on("exit", (code) => {
      if (!resolved) {
        clearTimeout(timeout);
        reject(new Error(`Chrome exited early (${code}):\n${stderrBuf}`));
      }
    });
  });
}

async function waitForDownloadedWebm(dir, timeoutMs = 30000) {
  const start = Date.now();
  let lastSize = -1;
  let stableCount = 0;
  while (Date.now() - start < timeoutMs) {
    const files = fs
      .readdirSync(dir)
      .filter((f) => f.endsWith(".webm") && !f.endsWith(".crdownload"));
    if (files.length > 0) {
      const full = path.join(dir, files[0]);
      const sz = fs.statSync(full).size;
      if (sz > 0 && sz === lastSize) {
        stableCount += 1;
        if (stableCount >= 3) return full;
      } else {
        lastSize = sz;
        stableCount = 0;
      }
    }
    await new Promise((r) => setTimeout(r, 250));
  }
  throw new Error(`Timed out waiting for downloaded .webm in ${dir}`);
}

async function main() {
  const args = process.argv.slice(2);
  if (args.includes("-h") || args.includes("--help")) {
    printHelp();
    process.exit(0);
  }

  let backend = "auto";
  let listDemos = false;
  let demo = "dyson-orb-360";
  let platformName = null;
  let mode = null;
  let presetName = null;
  let formatMode = null;
  let durationSec = 8;
  let fpsOverride = null;
  let eyeOverride = null;
  let widthOverride = null;
  let heightOverride = null;
  let bitrateOverride = null;
  let hdr = false;
  let bitDepth = 10;
  let ssaaOverride = null;
  let shutter = 0.5;
  let ipd = 18.0;
  let bgmMood = "auto";
  let outDir = path.join(repoRoot, "exports");
  let mvhevcOutDir = null;
  let stemOverride = null;
  let openFinder = false;
  let shards = 1;
  let tileBands = 0;
  let yieldMs = 0;
  let camPos = null;
  const paramOverrides = [];

  function readNumericOperand(idx, flag, { min = -Infinity, max = Infinity, integer = false } = {}) {
    const raw = args[idx + 1];
    if (raw === undefined || (raw.startsWith("-") && !/^-\d/.test(raw))) {
      throw new Error(`Missing numeric operand for ${flag}`);
    }
    const num = Number(raw);
    if (!Number.isFinite(num) || num < min || num > max) {
      throw new Error(`Invalid value "${raw}" for ${flag} (expected ${min}..${max})`);
    }
    return integer ? Math.round(num) : num;
  }

  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (a === "--backend" && args[i + 1]) backend = args[++i].toLowerCase();
    else if (a === "--list-demos") listDemos = true;
    else if (a === "--demo" && args[i + 1]) demo = args[++i];
    else if (a === "--platform" && args[i + 1]) platformName = args[++i];
    else if (a === "--mode" && args[i + 1]) mode = args[++i].toLowerCase();
    else if (a === "--preset" && args[i + 1]) presetName = args[++i];
    else if (a === "--format" && args[i + 1]) formatMode = args[++i].toLowerCase();
    else if (a === "--duration") {
      durationSec = readNumericOperand(i, "--duration", { min: 0.2, max: 3600 });
      i++;
    } else if (a === "--fps") {
      fpsOverride = readNumericOperand(i, "--fps", { min: 15, max: 120, integer: true });
      i++;
    } else if (a === "--eye") {
      eyeOverride = readNumericOperand(i, "--eye", { min: 256, max: 8192, integer: true }) & ~1;
      i++;
    } else if (a === "--width") {
      widthOverride = readNumericOperand(i, "--width", { min: 256, max: 8192, integer: true }) & ~1;
      i++;
    } else if (a === "--height") {
      heightOverride = readNumericOperand(i, "--height", { min: 256, max: 8192, integer: true }) & ~1;
      i++;
    } else if (a === "--bitrate") {
      bitrateOverride = readNumericOperand(i, "--bitrate", { min: 5, max: 400 });
      i++;
    } else if (a === "--hdr") {
      hdr = true;
      bitDepth = 10;
    } else if (a === "--10bit") bitDepth = 10;
    else if (a === "--8bit") bitDepth = 8;
    else if (a === "--ssaa") {
      ssaaOverride = readNumericOperand(i, "--ssaa", { min: 1, max: 8, integer: true });
      i++;
    } else if (a === "--shutter") {
      shutter = readNumericOperand(i, "--shutter", { min: 0, max: 1 });
      i++;
    } else if (a === "--ipd") {
      ipd = readNumericOperand(i, "--ipd", { min: 0, max: 120 });
      i++;
    } else if (a === "--shards") {
      shards = readNumericOperand(i, "--shards", { min: 1, max: 8, integer: true });
      i++;
    } else if (a === "--tile-bands") {
      tileBands = readNumericOperand(i, "--tile-bands", { min: 0, max: 64, integer: true });
      i++;
    } else if (a === "--yield-ms") {
      yieldMs = readNumericOperand(i, "--yield-ms", { min: 0, max: 100, integer: true });
      i++;
    } else if (a === "--cam-pos" && args[i + 1]) {
      camPos = args[++i];
    } else if (a === "--param" && args[i + 1]) {
      paramOverrides.push(args[++i]);
    } else if (a === "--stem" && args[i + 1]) {
      stemOverride = args[++i];
    } else if (a === "--mvhevc-out" && args[i + 1]) {
      mvhevcOutDir = path.resolve(args[++i]);
    } else if (a === "--bgm" && args[i + 1]) bgmMood = args[++i];
    else if (a === "--out" && args[i + 1]) outDir = path.resolve(args[++i]);
    else if (a === "--open") openFinder = true;
  }

  if (!["auto", "rust", "chrome"].includes(backend)) {
    throw new Error(`Unsupported --backend "${backend}". Expected auto, rust, or chrome.`);
  }

  if (listDemos) {
    const rustBin = ensureRustNativeBinary({ allowBuild: true });
    if (!rustBin) {
      throw new Error("Rust native renderer is unavailable; install cargo to run --list-demos.");
    }
    const r = spawnSync(rustBin, ["--repo", repoRoot, "--list-demos"], { stdio: "inherit" });
    if (r.error) {
      throw new Error(`Failed to start native catalog binary: ${r.error.message}`);
    }
    process.exit(r.status ?? 1);
  }

  const parsedCamPos = parseCamPosTriplet(camPos);

  let platform = null;
  if (platformName) {
    platform = resolvePlatformPreset(platformName);
    if (!platform) {
      throw new Error(
        `Unknown --platform "${platformName}". Valid: ${Object.keys(PLATFORM_PRESETS).join(", ")}`
      );
    }
    if (!mode) mode = platform.mode;
    if (!presetName && platform.vrPreset && mode === platform.mode) {
      presetName = platform.vrPreset;
    }
    if (!formatMode && platform.format && platform.format !== "mp4") formatMode = platform.format;
    if (bitDepth !== 8 && platform.bitDepth) bitDepth = platform.bitDepth;
  }

  if (!mode) mode = "vr360";
  if (!formatMode) formatMode = "moonplayer";
  const ssaa = ssaaOverride ?? (platform ? platform.ssaa : 1);

  if (!["vr180", "vr360", "spatial", "2d", "portrait"].includes(mode)) {
    throw new Error(`Unsupported --mode "${mode}". Use vr180, vr360, spatial, 2d, or portrait.`);
  }
  if (
    (mode === "vr180" || mode === "vr360" || mode === "spatial") &&
    !["moonplayer", "mvhevc", "both"].includes(formatMode)
  ) {
    throw new Error(
      `Unsupported --format "${formatMode}" for --mode ${mode}. Expected moonplayer, mvhevc, or both.`
    );
  }
  if (
    hdr &&
    (mode === "spatial" ||
      ((mode === "vr180" || mode === "vr360") && (formatMode === "mvhevc" || formatMode === "both")))
  ) {
    throw new Error(
      `--hdr (10-bit Rec.2020 HLG) is supported for MP4 outputs (--format moonplayer or 2d/portrait), not native MV-HEVC .mov (${mode}/${formatMode}).`
    );
  }
  if (!presetName) {
    presetName =
      mode === "vr180"
        ? "60fps-8k"
        : mode === "vr360"
          ? "60fps-6k"
          : mode === "spatial"
            ? "4k-60"
            : mode === "portrait"
              ? "9x16-4k60"
              : "4k60";
  }

  fs.mkdirSync(outDir, { recursive: true });
  const tempRoot = fs.mkdtempSync(path.join(os.tmpdir(), "lagopus-render-"));

  // Prefer single-source native Rust Metal/wgpu backend unless `--backend chrome` was explicitly requested
  let rustBin = null;
  if (backend !== "chrome") {
    try {
      rustBin = ensureRustNativeBinary({ allowBuild: true });
    } catch (err) {
      if (backend === "rust") throw err;
      console.warn(`[render-vr] Rust backend build failed (${err.message}); falling back to Chrome.`);
    }
    if (!rustBin && backend === "rust") {
      throw new Error("Rust native binary could not be built (is cargo installed?).");
    }
  }

  if (rustBin) {
    try {
      await renderWithRustBackend({
        rustBin,
        demo,
        stemOverride,
        mvhevcOutDir,
        platform,
        mode,
        presetName,
        formatMode,
        durationSec,
        fpsOverride,
        eyeOverride,
        widthOverride,
        heightOverride,
        bitrateOverride,
        hdr,
        bitDepth,
        ssaa,
        shutter,
        ipd,
        bgmMood,
        outDir,
        shards,
        tileBands,
        yieldMs,
        camPos,
        paramOverrides,
        tempRoot,
      });
      if (openFinder && process.platform === "darwin") {
        spawnSync("open", [outDir]);
      }
      return;
    } finally {
      try {
        fs.rmSync(tempRoot, { recursive: true, force: true, maxRetries: 5, retryDelay: 100 });
      } catch (_e) {}
    }
  }

  // Legacy Headless Chrome WebGPU + WebCodecs Fallback (`--backend chrome`)
  if (paramOverrides.length > 0) {
    throw new Error(
      `--param overrides (${paramOverrides.join(", ")}) require the native Rust GPU backend (--backend rust); Chrome fallback does not apply shader parameter overrides.`
    );
  }
  ensureFrontendBundle();

  const profileDir = path.join(tempRoot, "chrome-profile");
  const downloadDir = path.join(tempRoot, "downloads");
  fs.mkdirSync(profileDir, { recursive: true });
  fs.mkdirSync(downloadDir, { recursive: true });

  const chromeBin = findChromeBinary();
  const { server, port } = await startStaticServer(distDir);
  let chromeProc = null;
  let cdp = null;

  try {
    const launched = await launchHeadlessChrome(chromeBin, profileDir);
    chromeProc = launched.proc;
    cdp = new CdpClient(launched.wsUrl);
    await cdp.connect();

    await cdp.send("Browser.setDownloadBehavior", {
      behavior: "allow",
      downloadPath: downloadDir,
    });

    const { targetId } = await cdp.send("Target.createTarget", {
      url: "about:blank",
    });
    const { sessionId } = await cdp.send("Target.attachToTarget", {
      targetId,
      flatten: true,
    });

    await cdp.send("Page.enable", {}, sessionId);
    await cdp.send("Runtime.enable", {}, sessionId);
    const camQuery = parsedCamPos ? `&cam=${encodeURIComponent(parsedCamPos.join(","))}` : "";
    await cdp.send(
      "Page.navigate",
      { url: `http://127.0.0.1:${port}/?tab=${encodeURIComponent(demo)}${camQuery}` },
      sessionId
    );

    console.log(`→ Loading demo "${demo}" (${mode.toUpperCase()}) in headless Metal WebGPU Chrome...`);

    const waitReadyExpr = `(async () => {
      const deadline = Date.now() + 25000;
      while (Date.now() < deadline) {
        if (
          location.href.startsWith("http://127.0.0.1:") &&
          window.__lagopusRecorder &&
          window.__lagopusStepFrame &&
          window.__lagopusSetVrMode &&
          typeof window.__lagopusSetHdrMode === "function" &&
          typeof window.__lagopusSetSsaa === "function" &&
          document.querySelector("canvas")
        ) {
          if (typeof window.__lagopusWaitSceneReady === "function") {
            await window.__lagopusWaitSceneReady();
          }
          await new Promise((r) => setTimeout(r, 1200));
          return { ok: true, adapter: Boolean(navigator.gpu) };
        }
        await new Promise((r) => setTimeout(r, 150));
      }
      throw new Error("Timed out waiting for Lagopus WebGPU hooks to initialize");
    })()`;

    let readyRes = null;
    for (let attempt = 0; attempt < 4; attempt++) {
      try {
        readyRes = await cdp.send(
          "Runtime.evaluate",
          { expression: waitReadyExpr, awaitPromise: true, returnByValue: true },
          sessionId
        );
        break;
      } catch (err) {
        if (String(err.message || "").includes("Execution context was destroyed") && attempt < 3) {
          await new Promise((r) => setTimeout(r, 400));
          continue;
        }
        throw err;
      }
    }
    if (readyRes.exceptionDetails) {
      throw new Error(readyRes.exceptionDetails.text || "Init failed");
    }
    if (parsedCamPos) {
      await cdp.send(
        "Runtime.evaluate",
        {
          expression: `window.__lagopusSetCamPos && window.__lagopusSetCamPos(${parsedCamPos[0]}, ${parsedCamPos[1]}, ${parsedCamPos[2]})`,
          returnByValue: true,
        },
        sessionId
      );
    }

    const hdrTag = hdr ? "HLG-HDR10bit" : `${bitDepth}bit-SDR`;
    let renderExpr = "";
    let target2dW = 3840;
    let target2dH = 2160;
    let target2dFps = 60;
    let target2dBitrate = 48;
    let effectiveCaptureFps = 60;

    if (mode === "vr180") {
      const preset = VR180_PRESETS[presetName];
      if (!preset) throw new Error(`Unknown VR180 preset "${presetName}"`);
      const fps = fpsOverride || preset.fps;
      effectiveCaptureFps = fps;
      const eyeSize = eyeOverride || preset.eyeW;
      const capBitrate = Math.max(hdr ? 100 : 48, bitrateOverride || preset.bitrateMbps);
      console.log(
        `→ Rendering VR180 SBS (${hdrTag}, ${ssaa}x SSAA): ${eyeSize * 2}x${eyeSize} @ ${fps}fps (${durationSec}s, ${Math.round(
          durationSec * fps
        )} frames) + BGM (${bgmMood})...`
      );
      renderExpr = `window.__lagopusRecorder.renderOfflineVR180Video({
        durationSec: ${durationSec},
        fps: ${fps},
        eyeSize: ${eyeSize},
        ipd: ${ipd},
        bitrateMbps: ${capBitrate},
        hdr: ${hdr},
        ssaa: ${ssaa},
        shutter: ${shutter},
        prefix: ${JSON.stringify(`lagopus-${demo}-vr180`)},
        demoId: ${JSON.stringify(demo)},
        includeAudio: ${bgmMood !== "mute"},
        audioMood: ${JSON.stringify(bgmMood)},
      })`;
    } else if (mode === "vr360") {
      const preset = VR360_PRESETS[presetName];
      if (!preset) throw new Error(`Unknown VR360 preset "${presetName}"`);
      const fps = fpsOverride || preset.fps;
      effectiveCaptureFps = fps;
      const eyeWidth = eyeOverride || preset.eyeW;
      const capBitrate = Math.max(hdr ? 110 : 55, bitrateOverride || preset.bitrateMbps);
      console.log(
        `→ Rendering VR360 Over-Under (${hdrTag}, ${ssaa}x SSAA): ${eyeWidth}x${eyeWidth} (${eyeWidth}x${
          eyeWidth / 2
        }/eye) @ ${fps}fps (${durationSec}s, ${Math.round(durationSec * fps)} frames) + BGM (${bgmMood})...`
      );
      renderExpr = `window.__lagopusRecorder.renderOfflineVR360Video({
        durationSec: ${durationSec},
        fps: ${fps},
        eyeWidth: ${eyeWidth},
        ipd: ${ipd},
        bitrateMbps: ${capBitrate},
        hdr: ${hdr},
        ssaa: ${ssaa},
        shutter: ${shutter},
        prefix: ${JSON.stringify(`lagopus-${demo}-vr360`)},
        demoId: ${JSON.stringify(demo)},
        includeAudio: ${bgmMood !== "mute"},
        audioMood: ${JSON.stringify(bgmMood)},
      })`;
    } else if (mode === "spatial") {
      const preset = SPATIAL_PRESETS[presetName];
      if (!preset) throw new Error(`Unknown Spatial Video preset "${presetName}"`);
      const fps = fpsOverride || preset.fps;
      effectiveCaptureFps = fps;
      const eyeW = eyeOverride || preset.eyeW;
      const eyeH = eyeOverride ? Math.round((eyeOverride * 9) / 16) & ~1 : preset.eyeH;
      console.log(
        `→ Rendering Apple Spatial Video SBS (${ssaa}x SSAA): ${eyeW * 2}x${eyeH} (${eyeW}x${eyeH}/eye) @ ${fps}fps (${durationSec}s) + BGM (${bgmMood})...`
      );
      renderExpr = `window.__lagopusRecorder.renderOfflineSpatialVideo({
        durationSec: ${durationSec},
        fps: ${fps},
        eyeW: ${eyeW},
        eyeH: ${eyeH},
        ipd: ${ipd},
        bitrateMbps: ${Math.max(36, bitrateOverride || preset.bitrateMbps)},
        hdr: false,
        ssaa: ${ssaa},
        shutter: ${shutter},
        prefix: ${JSON.stringify(`lagopus-${demo}-spatial`)},
        demoId: ${JSON.stringify(demo)},
        includeAudio: ${bgmMood !== "mute"},
        audioMood: ${JSON.stringify(bgmMood)},
      })`;
    } else {
      const isPortrait = mode === "portrait";
      const is8k2d = !isPortrait && (presetName === "8k60" || presetName === "8k");
      target2dW = widthOverride || (platform && platform.width) || (isPortrait ? 2160 : is8k2d ? 7680 : 3840);
      target2dH = heightOverride || (platform && platform.height) || (isPortrait ? 3840 : is8k2d ? 4320 : 2160);
      target2dFps = fpsOverride || (platform && platform.fps) || 60;
      target2dBitrate =
        bitrateOverride || (platform && platform.bitrateMbps) || (isPortrait ? 42 : is8k2d ? 82 : 48);
      console.log(
        `→ Rendering ${isPortrait ? "Vertical 9:16 Portrait" : "2D 16:9"} (${hdrTag}, ${ssaa}x SSAA): ${target2dW}x${target2dH} @ ${target2dFps}fps (${durationSec}s) + BGM (${bgmMood})...`
      );
      renderExpr = `window.__lagopusRecorder.renderOfflineWebCodecsVideo({
        durationSec: ${durationSec},
        fps: ${target2dFps},
        width: ${target2dW},
        height: ${target2dH},
        bitrateMbps: ${Math.max(hdr ? 85 : 44, target2dBitrate)},
        hdr: ${hdr},
        ssaa: ${ssaa},
        shutter: ${shutter},
        prefix: ${JSON.stringify(`lagopus-${demo}-${mode}`)},
        demoId: ${JSON.stringify(demo)},
        includeAudio: ${bgmMood !== "mute"},
        audioMood: ${JSON.stringify(bgmMood)},
      })`;
    }

    const renderRes = await cdp.send(
      "Runtime.evaluate",
      { expression: renderExpr, awaitPromise: true, returnByValue: true },
      sessionId
    );
    if (renderRes.exceptionDetails) {
      const desc =
        renderRes.exceptionDetails.exception?.description ||
        renderRes.exceptionDetails.text ||
        "Render error";
      throw new Error(`WebGPU offline render failed: ${desc}`);
    }
    const meta = renderRes.result?.value || {};
    if ((meta.bytes || 0) < 1_500_000 && durationSec >= 3) {
      throw new Error(
        `Captured WebM is suspiciously small (${meta.bytes} bytes) — likely a WGSL shader error on "${demo}"!`
      );
    }
    console.log(
      `✓ WebGPU capture complete: ${meta.frames} frames (${meta.width}x${meta.height} @ ${meta.fps}fps, ${(
        (meta.bytes || 0) /
        (1024 * 1024)
      ).toFixed(2)} MB, audio=${meta.hasAudio ? meta.audioMood : "off"})`
    );

    const webmPath = await waitForDownloadedWebm(downloadDir);

    if (cdp) {
      cdp.close();
      cdp = null;
    }
    if (chromeProc && chromeProc.exitCode === null && !chromeProc.killed) {
      await new Promise((resolve) => {
        const timer = setTimeout(() => {
          try {
            chromeProc.kill("SIGKILL");
          } catch (_e) {}
          resolve();
        }, 2000);
        chromeProc.once("exit", () => {
          clearTimeout(timer);
          resolve();
        });
        try {
          chromeProc.kill("SIGTERM");
        } catch (_e) {
          clearTimeout(timer);
          resolve();
        }
      });
    }

    const hdrSuffix = hdr ? "-hdr" : "";
    const namePrefix = stemOverride || demo;
    const effectiveVrBitrate = bitrateOverride || (platform && platform.bitrateMbps) || null;
    const relocateMovIfNeeded = (movName) => {
      if (!mvhevcOutDir || mvhevcOutDir === outDir) return;
      const srcMov = path.join(outDir, movName);
      if (fs.existsSync(srcMov)) {
        fs.mkdirSync(mvhevcOutDir, { recursive: true });
        fs.renameSync(srcMov, path.join(mvhevcOutDir, movName));
      }
    };
    if (mode === "vr180") {
      const stemBase = platform
        ? `${namePrefix}-${platform.id}${hdrSuffix}`
        : `${namePrefix}-${presetName}${hdrSuffix}`;
      const outStem = path.join(outDir, stemBase);
      const encArgs = [
        path.join(__dirname, "encode-vr180.mjs"),
        webmPath,
        outStem,
        "--preset",
        presetName,
        "--capture-fps",
        String(meta.fps || effectiveCaptureFps),
        "--format",
        formatMode,
        hdr ? "--hdr" : bitDepth === 8 ? "--8bit" : "--10bit",
      ];
      if (effectiveVrBitrate) encArgs.push("--bitrate", String(effectiveVrBitrate));
      if (!meta.hasAudio && bgmMood !== "mute") {
        encArgs.push("--bgm", bgmMood);
      }
      const res = spawnSync(process.execPath, encArgs, { stdio: "inherit" });
      if (res.status !== 0) throw new Error(`encode-vr180 exited with status ${res.status || 1}`);
      if (formatMode === "mvhevc" || formatMode === "both") {
        relocateMovIfNeeded(`${stemBase}-visionpro-vr180.mov`);
      }
    } else if (mode === "vr360") {
      const stemBase = platform
        ? `${namePrefix}-${platform.id}${hdrSuffix}`
        : `${namePrefix}-${presetName}${hdrSuffix}`;
      const outStem = path.join(outDir, stemBase);
      const encArgs = [
        path.join(__dirname, "encode-vr360.mjs"),
        webmPath,
        outStem,
        "--preset",
        presetName,
        "--capture-fps",
        String(meta.fps || effectiveCaptureFps),
        "--format",
        formatMode,
        hdr ? "--hdr" : bitDepth === 8 ? "--8bit" : "--10bit",
      ];
      if (effectiveVrBitrate) encArgs.push("--bitrate", String(effectiveVrBitrate));
      if (!meta.hasAudio && bgmMood !== "mute") {
        encArgs.push("--bgm", bgmMood);
      }
      const res = spawnSync(process.execPath, encArgs, { stdio: "inherit" });
      if (res.status !== 0) throw new Error(`encode-vr360 exited with status ${res.status || 1}`);
      if (formatMode === "mvhevc" || formatMode === "both") {
        relocateMovIfNeeded(`${stemBase}-visionpro-vr360.mov`);
      }
    } else if (mode === "spatial") {
      const baseStem = `${namePrefix}-${presetName}`;
      const outStem = path.join(outDir, baseStem);
      const encArgs = [
        path.join(__dirname, "encode-spatial.mjs"),
        webmPath,
        outStem,
        "--preset",
        presetName,
        "--capture-fps",
        String(meta.fps || effectiveCaptureFps),
        "--format",
        formatMode,
      ];
      if (!meta.hasAudio && bgmMood !== "mute") {
        encArgs.push("--bgm", bgmMood);
      }
      const res = spawnSync(process.execPath, encArgs, { stdio: "inherit" });
      if (res.status !== 0) throw new Error(`encode-spatial exited with status ${res.status || 1}`);
      if (formatMode === "mvhevc" || formatMode === "both") {
        relocateMovIfNeeded(`${baseStem}-spatial.mov`);
      }
    } else {
      const is8kTag = target2dW >= 7680 || presetName === "8k60" || presetName === "8k";
      const tag = platform
        ? `${platform.suffix}${hdrSuffix}`
        : mode === "portrait"
          ? `9x16-4k60${hdrSuffix}`
          : `${is8kTag ? "8k60" : "4k60"}${hdrSuffix}`;
      const outMp4 = path.join(outDir, `${namePrefix}-${tag}.mp4`);
      const ffArgs = [
        "-y",
        "-i",
        webmPath,
        ...buildHevcEncodeArgs({
          targetW: target2dW,
          targetH: target2dH,
          fps: target2dFps,
          bitrateMbps: target2dBitrate,
          bitDepth,
          hdr,
          exactFramePts: true,
        }),
        ...buildSourceAudioPtsArgs(webmPath),
        "-c:a",
        "aac",
        "-b:a",
        "192k",
        "-movflags",
        "+faststart",
        outMp4,
      ];
      const res = spawnSync("ffmpeg", ffArgs, { stdio: "inherit" });
      if (res.status !== 0) throw new Error(`ffmpeg 2D HEVC encode exited with status ${res.status || 1}`);
      console.log(
        `✓ Saved ${mode === "portrait" ? "9:16 Portrait" : "2D"} ${hdr ? "10-bit HLG HDR" : `${bitDepth}-bit`} HEVC MP4: ${outMp4}`
      );
    }

    if (openFinder && process.platform === "darwin") {
      spawnSync("open", [outDir]);
    }
  } finally {
    if (cdp) cdp.close();
    if (chromeProc && chromeProc.exitCode === null && !chromeProc.killed) {
      await new Promise((resolve) => {
        const timer = setTimeout(() => {
          try {
            chromeProc.kill("SIGKILL");
          } catch (_e) {}
          resolve();
        }, 2000);
        chromeProc.once("exit", () => {
          clearTimeout(timer);
          resolve();
        });
        try {
          chromeProc.kill("SIGTERM");
        } catch (_e) {
          clearTimeout(timer);
          resolve();
        }
      });
    }
    server.close();
    try {
      fs.rmSync(tempRoot, { recursive: true, force: true, maxRetries: 5, retryDelay: 100 });
    } catch (_e) {}
  }
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main().catch((err) => {
    console.error(`Error: ${err.message}`);
    process.exit(1);
  });
}
