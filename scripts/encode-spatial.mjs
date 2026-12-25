#!/usr/bin/env node
// Apple Vision Pro Native Spatial Video (Rectilinear MV-HEVC .mov) Encoder CLI
// Converts a Side-by-Side rectilinear stereo video (.webm/.mp4/.mov) into a native Apple Spatial Video
// MV-HEVC .mov (63.4° HFOV floating stereo window, 63mm IPD, Left+Right multilayer HEVC + 48kHz AAC)
// and/or Moon Player SBS 3D MP4 (*_3D_LR.mp4).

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
import { buildHevcEncodeArgs, buildSourceAudioPtsArgs, probeWebmCaptureFps } from "./platform-presets.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const swiftEncoderPath = path.join(__dirname, "encode-vr180-mvhevc.swift");

export const SPATIAL_PRESETS = {
  "1080p-60": {
    eyeW: 1920,
    eyeH: 1080,
    fps: 60,
    bitrateMbps: 32,
    desc: "Standard Apple Spatial Video (1920x1080/eye, 60fps, 32 Mbps MV-HEVC)",
  },
  "2k-60": {
    eyeW: 2560,
    eyeH: 1440,
    fps: 60,
    bitrateMbps: 48,
    desc: "High-detail Vision Pro floating Spatial Window (2560x1440/eye, 60fps, 48 Mbps MV-HEVC)",
  },
  "4k-60": {
    eyeW: 3840,
    eyeH: 2160,
    fps: 60,
    bitrateMbps: 85,
    desc: "Maximum Vision Pro Micro-OLED Spatial Window (3840x2160/eye, 7680x2160 SBS, 60fps, 85 Mbps)",
  },
};

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  if (args.length === 0 || args.includes("-h") || args.includes("--help")) {
    console.log(`Lagopus Apple Spatial Video MV-HEVC Encoder
Usage: node scripts/encode-spatial.mjs <input_sbs.webm|mp4|mov> [output_stem] [--preset 1080p-60|2k-60|4k-60] [--format mvhevc|moonplayer|both] [--bgm mood]`);
    process.exit(0);
  }

  const positional = [];
  let presetName = "4k-60";
  let formatMode = "mvhevc";
  let bitrateOverride = null;
  let captureFpsOverride = null;
  let bgmMood = null;
  let bgmVol = 0.72;

  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (a === "--preset" && args[i + 1]) presetName = args[++i];
    else if (a === "--format" && args[i + 1]) formatMode = args[++i].toLowerCase();
    else if (a === "--bitrate" && args[i + 1]) {
      const b = Number(args[++i]);
      if (Number.isFinite(b) && b > 5) bitrateOverride = b;
    } else if ((a === "--capture-fps" || a === "--source-fps") && args[i + 1]) {
      const f = Number(args[++i]);
      if (Number.isFinite(f) && f > 0) captureFpsOverride = f;
    } else if (a === "--bgm") {
      const next = args[i + 1];
      bgmMood = next && !next.startsWith("-") ? args[++i] : "auto";
    } else if (a === "--bgm-vol" && args[i + 1]) {
      const v = Number(args[++i]);
      bgmVol = Number.isFinite(v) ? Math.max(0, Math.min(1, v)) : 0.72;
    } else if (!a.startsWith("-")) positional.push(a);
  }

  const preset = SPATIAL_PRESETS[presetName];
  if (!preset) {
    console.error(`Unknown preset "${presetName}". Valid: ${Object.keys(SPATIAL_PRESETS).join(", ")}`);
    process.exit(1);
  }
  if (!["mvhevc", "moonplayer", "both"].includes(formatMode)) {
    console.error(`Unknown format "${formatMode}". Valid: mvhevc, moonplayer, both`);
    process.exit(1);
  }

  const input = positional[0];
  if (!input || !fs.existsSync(input)) {
    console.error(`Error: input file not found: ${input || "(missing)"}`);
    process.exit(1);
  }

  const parsed = path.parse(input);
  const outArg = positional[1];
  const baseOutDir = outArg ? path.dirname(outArg) : parsed.dir || ".";
  const baseStem = outArg ? path.parse(outArg).name : parsed.name;
  const mvhevcOutput =
    outArg && formatMode === "mvhevc" && outArg.toLowerCase().endsWith(".mov")
      ? outArg
      : path.join(baseOutDir, `${baseStem}-spatial.mov`);
  const moonOutput =
    outArg && formatMode === "moonplayer" && outArg.toLowerCase().endsWith(".mp4")
      ? outArg
      : path.join(baseOutDir, `${baseStem}_3D_LR.mp4`);
  const bitrateMbps = bitrateOverride || preset.bitrateMbps;
  const isWebmInput = parsed.ext.toLowerCase() === ".webm";
  const resolvedCaptureFps = isWebmInput
    ? captureFpsOverride || probeWebmCaptureFps(input)
    : null;
  const hasExactCaptureClock =
    isWebmInput &&
    resolvedCaptureFps !== null &&
    Math.abs(resolvedCaptureFps - Math.round(resolvedCaptureFps)) < 1e-3;

  const tempDir = fs.mkdtempSync(path.join(os.tmpdir(), "lagopus-spatial-"));
  try {
    let tempWavPath = null;
    if (bgmMood && bgmMood !== "mute") {
      const pr = spawnSync(
        "ffprobe",
        ["-v", "error", "-show_entries", "format=duration", "-of", "default=noprint_wrappers=1:nokey=1", input],
        { encoding: "utf8" }
      );
      const dur = pr.status === 0 && Number.isFinite(Number(pr.stdout.trim())) ? Number(pr.stdout.trim()) : 20;
      const resolved = resolveMoodForDemo(parsed.name, bgmMood);
      const track = synthesizeAmbientTrack({
        durationSec: Math.max(12, dur) + 2.5,
        sampleRate: 48000,
        mood: resolved,
        volume: bgmVol,
        seamlessLoop: true,
      });
      tempWavPath = path.join(tempDir, "bgm.wav");
      fs.writeFileSync(tempWavPath, encodeWavBytes(track.left, track.right, track.sampleRate));
    }

    if (formatMode === "moonplayer" || formatMode === "both") {
      const mpArgs = ["-y", "-i", input];
      if (tempWavPath) mpArgs.push("-stream_loop", "-1", "-i", tempWavPath);
      mpArgs.push(
        ...buildHevcEncodeArgs({
          targetW: preset.eyeW * 2,
          targetH: preset.eyeH,
          fps: preset.fps,
          captureFps: resolvedCaptureFps,
          bitrateMbps,
          bitDepth: 10,
          hdr: false,
          exactFramePts: hasExactCaptureClock,
        }),
        "-movflags", "+faststart"
      );
      if (tempWavPath) mpArgs.push("-map", "0:v:0", "-map", "1:a:0", "-c:a", "aac", "-b:a", "192k", "-shortest");
      else mpArgs.push(...buildSourceAudioPtsArgs(input), "-c:a", "aac", "-b:a", "192k");
      mpArgs.push(moonOutput);
      const mpRes = spawnSync("ffmpeg", mpArgs, { stdio: "inherit" });
      if (mpRes.status !== 0) process.exit(mpRes.status || 1);
      console.log(`✓ Ready for Moon Player 3D SBS Window (_3D_LR): ${moonOutput}`);
    }

    if (formatMode === "mvhevc" || formatMode === "both") {
      let swiftInput = input;
      const ext = parsed.ext.toLowerCase();
      let swiftExactFramePts = false;
      if ((ext !== ".mov" && ext !== ".mp4") || Boolean(tempWavPath)) {
        swiftInput = path.join(tempDir, "intermediate-spatial.mov");
        const fpsInt = Math.max(1, Math.round(preset.fps));
        const ffArgs = ["-y", "-i", input];
        if (tempWavPath) ffArgs.push("-stream_loop", "-1", "-i", tempWavPath);
        if ((ext === ".mov" || ext === ".mp4") && tempWavPath) {
          ffArgs.push("-map", "0:v:0", "-map", "1:a:0", "-c:v", "copy", "-c:a", "aac", "-b:a", "192k", "-shortest");
        } else {
          if (hasExactCaptureClock) {
            const capInt = Math.max(1, Math.round(resolvedCaptureFps));
            ffArgs.push("-vf", `settb=1/${capInt},setpts=N`);
            swiftExactFramePts = Math.abs(preset.fps - fpsInt) < 1e-3;
          }
          ffArgs.push(
            "-fps_mode", "cfr",
            "-r", String(preset.fps),
            "-c:v", "hevc_videotoolbox",
            "-bf", "0",
            "-g", "15",
            "-b:v", `${Math.max(220, Math.round(bitrateMbps * 3.2))}M`,
            "-tag:v", "hvc1",
            "-pix_fmt", "yuv420p"
          );
          if (tempWavPath) ffArgs.push("-map", "0:v:0", "-map", "1:a:0", "-c:a", "aac", "-b:a", "192k", "-shortest");
          else ffArgs.push(...buildSourceAudioPtsArgs(input), "-c:a", "aac", "-b:a", "192k");
        }
        ffArgs.push(swiftInput);
        const ffRes = spawnSync("ffmpeg", ffArgs, { stdio: "inherit" });
        if (ffRes.status !== 0) process.exit(ffRes.status || 1);
      }

      const swiftArgs = [
        swiftEncoderPath,
        ...(swiftExactFramePts ? ["--exact-frame-pts"] : []),
        swiftInput,
        mvhevcOutput,
        String(bitrateMbps),
        String(preset.eyeW),
        String(preset.eyeH),
        "spatial",
      ];
      const swRes = spawnSync("swift", swiftArgs, { stdio: "inherit" });
      if (swRes.status !== 0) process.exit(swRes.status || 1);
      console.log(`✓ Ready for Apple Vision Pro Spatial Video (Photos / Files MV-HEVC): ${mvhevcOutput}`);
    }
  } finally {
    fs.rmSync(tempDir, { recursive: true, force: true });
  }
}
