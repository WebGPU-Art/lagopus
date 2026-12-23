#!/usr/bin/env node
// Losslessly mux / upgrade v2 Generative Light-Music ("轻音乐") BGM across all exported videos
// (VR180 *_180_LR.mp4, VR360 *_360_TB.mp4, 2D 4K60 .mp4, and MV-HEVC Spatial Video .mov!).
// - For .mp4: uses `ffmpeg -c:v copy -c:a aac -b:a 192k` (zero video re-encoding, instant & lossless)
// - For MV-HEVC .mov: uses macOS native AVMutableComposition passthrough so `multilayer` & Stereo 3D APMP metadata stay 100% intact!
//
// Usage:
//   node scripts/refresh-bgm.mjs [exports_dir]

import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  encodeWavBytes,
  resolveMoodForDemo,
  synthesizeAmbientTrack,
} from "../runtime/audio-synth.mjs";
import { injectSpatialMetadataFile } from "./spatial-metadata.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "..");

const SWIFT_PASSTHROUGH_MUX = `
import AVFoundation
import Foundation

let args = CommandLine.arguments
let videoURL = URL(fileURLWithPath: args[1])
let audioURL = URL(fileURLWithPath: args[2])
let outURL = URL(fileURLWithPath: args[3])
if FileManager.default.fileExists(atPath: outURL.path) {
  try? FileManager.default.removeItem(at: outURL)
}
let sema = DispatchSemaphore(value: 0)
var code: Int32 = 0
Task {
  do {
    let vAsset = AVURLAsset(url: videoURL)
    let aAsset = AVURLAsset(url: audioURL)
    let vDur = try await vAsset.load(.duration)
    let comp = AVMutableComposition()
    if let vTrack = try await vAsset.loadTracks(withMediaType: .video).first,
       let cv = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
      try cv.insertTimeRange(CMTimeRange(start: .zero, duration: vDur), of: vTrack, at: .zero)
    }
    if let aTrack = try await aAsset.loadTracks(withMediaType: .audio).first,
       let ca = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
      let aDur = try await aAsset.load(.duration)
      let useDur = CMTimeMinimum(vDur, aDur)
      try ca.insertTimeRange(CMTimeRange(start: .zero, duration: useDur), of: aTrack, at: .zero)
    }
    guard let exp = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetPassthrough) else {
      fputs("Failed to create AVAssetExportSession\\n", stderr)
      exit(1)
    }
    try await exp.export(to: outURL, as: .mov)
  } catch {
    fputs("Swift mux error: \\(error)\\n", stderr)
    code = 1
  }
  sema.signal()
}
sema.wait()
exit(code)
`;

function inferDemoId(filename) {
  const base = path.basename(filename, path.extname(filename));
  if (base.startsWith("lorenz-flythrough")) return "lorenz-attractor";
  if (base.startsWith("mandelbulb-zoom")) return "fractal-zoom";
  return base
    .replace(/-(?:90fps-4k|90fps-6k|60fps-8k|60fps-6k|60fps-4k|4k-60|2k-60|1080p-60|4k60|60fps|4k).*$/i, "")
    .replace(/_(?:180_LR|360_TB|3D_LR)$/i, "");
}

function collectVideos(dir) {
  const out = [];
  if (!fs.existsSync(dir)) return out;
  for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, ent.name);
    if (ent.isDirectory()) {
      out.push(...collectVideos(full));
    } else if (/\.(mp4|mov)$/i.test(ent.name)) {
      out.push(full);
    }
  }
  return out.sort();
}

function probeDuration(filePath) {
  const pr = spawnSync(
    "ffprobe",
    ["-v", "error", "-show_entries", "format=duration", "-of", "default=noprint_wrappers=1:nokey=1", filePath],
    { encoding: "utf8" }
  );
  const d = Number((pr.stdout || "").trim());
  return pr.status === 0 && Number.isFinite(d) && d > 0.2 ? d : 6.0;
}

function main() {
  const targetDir = path.resolve(process.argv[2] || path.join(repoRoot, "exports"));
  const videos = collectVideos(targetDir);
  if (videos.length === 0) {
    console.log(`No .mp4/.mov files found in ${targetDir}`);
    return;
  }

  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "lagopus-bgm-refresh-"));
  const swiftScript = path.join(tmpDir, "mux-passthrough.swift");
  fs.writeFileSync(swiftScript, SWIFT_PASSTHROUGH_MUX, "utf8");

  try {
    console.log(`=== Upgrading v2 Light-Music BGM across ${videos.length} videos in ${targetDir} ===`);
    for (let i = 0; i < videos.length; i++) {
      const videoPath = videos[i];
      const ext = path.extname(videoPath).toLowerCase();
      const dur = probeDuration(videoPath);
      const demoId = inferDemoId(videoPath);
      const mood = resolveMoodForDemo(demoId, "auto");

      const track = synthesizeAmbientTrack({
        durationSec: dur,
        sampleRate: 48000,
        mood,
        demoId,
        volume: 0.78,
        fadeInSec: Math.min(1.1, dur * 0.18),
        fadeOutSec: Math.min(1.5, dur * 0.22),
      });

      const wavPath = path.join(tmpDir, "track.wav");
      fs.writeFileSync(wavPath, encodeWavBytes(track.left, track.right, 48000));

      if (ext === ".mov") {
        const aacPath = path.join(tmpDir, "track.m4a");
        const tmpOut = path.join(tmpDir, "out.mov");
        const encAac = spawnSync(
          "ffmpeg",
          ["-y", "-v", "error", "-i", wavPath, "-c:a", "aac", "-b:a", "192k", aacPath],
          { stdio: "inherit" }
        );
        if (encAac.status !== 0) throw new Error(`AAC encode failed for ${videoPath}`);
        const sw = spawnSync("swift", [swiftScript, videoPath, aacPath, tmpOut], { stdio: "inherit" });
        if (sw.status !== 0) throw new Error(`Swift MV-HEVC passthrough mux failed for ${videoPath}`);
        fs.copyFileSync(tmpOut, videoPath);
      } else {
        const tmpOut = path.join(tmpDir, "out.mp4");
        const ff = spawnSync(
          "ffmpeg",
          [
            "-y",
            "-v",
            "error",
            "-i",
            videoPath,
            "-i",
            wavPath,
            "-map",
            "0:v:0",
            "-map",
            "1:a:0",
            "-c:v",
            "copy",
            "-c:a",
            "aac",
            "-b:a",
            "192k",
            "-movflags",
            "+faststart",
            "-shortest",
            tmpOut,
          ],
          { stdio: "inherit" }
        );
        if (ff.status !== 0) throw new Error(`FFmpeg remux failed for ${videoPath}`);
        const baseName = path.basename(videoPath);
        if (baseName.includes("_180_LR") || baseName.includes("vr180")) {
          injectSpatialMetadataFile(tmpOut, tmpOut, { mode: "vr180" });
        } else if (baseName.includes("_360_TB") || baseName.includes("vr360")) {
          injectSpatialMetadataFile(tmpOut, tmpOut, { mode: "vr360" });
        }
        fs.copyFileSync(tmpOut, videoPath);
      }

      console.log(
        `[${i + 1}/${videos.length}] ✓ ${path.relative(targetDir, videoPath)} (${dur.toFixed(1)}s, demo=${demoId}, mood=${mood})`
      );
    }
    console.log(`\n✓ Upgraded all ${videos.length} videos with v2 Light-Music BGM!`);
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
}

main();
