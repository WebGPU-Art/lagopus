#!/usr/bin/env node
// Apple Vision Pro (1st-Gen M2) VR360 MV-HEVC Encoder CLI
// Converts a Lagopus Over-Under (Top=Left, Bottom=Right) 360°×180° Equirectangular video (.webm/.mp4/.mov)
// into a native Apple Vision Pro VR360 MV-HEVC .mov (Equirectangular APMP, 360° HFOV, 63mm IPD + AAC BGM).
//
// Usage:
//   node scripts/encode-vr360.mjs <input_ou.webm|mp4|mov> [output_vr360.mov] [options]
// Options:
//   --preset <60fps-6k|90fps-4k|60fps-4k>  Vision Pro M2 preset (default: 60fps-6k = 5760x2880/eye max Micro-OLED 360°)
//   --format <mvhevc|moonplayer|both>       Output format (default: mvhevc; moonplayer outputs *_360_TB.mp4 HEVC)
//   --bitrate <Mbps>                        Override video bitrate in Mbps
//   --bgm [mood]                            Synthesize & mux slow ambient soundtrack (auto|cosmic|crystal|deep-sea|quantum|cathedral)
//   --bgm-vol <0.72>                        BGM volume 0.0..1.0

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
import { buildHevcEncodeArgs, buildSourceAudioPtsArgs, probeWebmCaptureFps } from "./platform-presets.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const swiftEncoderPath = path.join(__dirname, "encode-vr180-mvhevc.swift");

// Curated VR360 presets tuned for Apple Vision Pro M2, YouTube VR & Quest
export const VR360_PRESETS = {
  "60fps-4k": {
    eyeW: 4096,
    eyeH: 2048,
    fps: 60,
    bitrateMbps: 75,
    desc: "Recommended M2 Vision Pro 360° balance (4096x2048/eye, 60fps, 75 Mbps)",
  },
  "90fps-4k": {
    eyeW: 3840,
    eyeH: 1920,
    fps: 90,
    bitrateMbps: 95,
    desc: "Silky 90Hz OLED native refresh 360° (3840x1920/eye, 90fps, 95 Mbps)",
  },
  "youtube-6k60": {
    eyeW: 5760,
    eyeH: 2880,
    fps: 60,
    bitrateMbps: 110,
    desc: "YouTube VR 360° 6K60 Stereo Master (5760x5760 OU, 60fps, 10-bit HEVC + st3d/sv3d)",
  },
  "60fps-6k": {
    eyeW: 5760,
    eyeH: 2880,
    fps: 60,
    bitrateMbps: 125,
    desc: "6K Vision Pro 360° (5760x2880/eye, 5760x5760 OU, 60fps, 125 Mbps)",
  },
  "60fps-8k": {
    eyeW: 5888,
    eyeH: 2944,
    fps: 60,
    bitrateMbps: 68,
    desc: "Vision Pro M2 Ultra-Smooth 8K-Class 35MP Stereo 360° (5888x2944/eye, 5888x5888 OU, Level 6.0 5s-GOP VBV 68 Mbps)",
  },
  "60fps-8k-max": {
    eyeW: 5952,
    eyeH: 2976,
    fps: 60,
    bitrateMbps: 95,
    desc: "AV1 Level 6.3 / HEVC Level 6.1 Max-Pixel Stereoscopic 360° Master (5952x2976/eye, 5952x5952 OU = 35.4MP, 60fps, 95 Mbps)",
  },
};

function printHelp() {
  console.log(`Lagopus Apple Vision Pro VR360 MV-HEVC Encoder
Usage:
  node scripts/encode-vr360.mjs <input_ou.webm|mp4|mov> [output_vr360.mov] [options]

Presets (tuned for 1st-Gen Apple Vision Pro M2 Micro-OLED ~3660x3200/eye):
  --preset 60fps-6k   ${VR360_PRESETS["60fps-6k"].desc}  [default]
  --preset 90fps-4k   ${VR360_PRESETS["90fps-4k"].desc}
  --preset 60fps-4k   ${VR360_PRESETS["60fps-4k"].desc}

Options:
  --format <mode>     mvhevc (Vision Pro Files/Photos .mov) [default],
                      moonplayer (10-bit HEVC hvc1 *_360_TB.mp4 + YouTube VR st3d/sv3d),
                      or both
  --hdr               Encode ITU-R BT.2100 Rec.2020 HLG 10-bit HDR (Main 10 p010le)
  --10bit / --8bit    Select 10-bit Main10 (default: 10-bit anti-banding) or legacy 8-bit SDR
  --bitrate <Mbps>    Override video bitrate in Mbps
  --bgm [mood]        Synthesize slow ambient BGM if input has no audio (auto|cosmic|crystal|deep-sea|quantum|cathedral|ethereal)
  --bgm-vol <0.72>    BGM volume 0.0..1.0`);
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  if (args.length === 0 || args.includes("-h") || args.includes("--help")) {
    printHelp();
    process.exit(0);
  }

  const positional = [];
  let presetName = "60fps-6k";
  let formatMode = "mvhevc";
  let bitrateOverride = null;
  let captureFpsOverride = null;
  let bgmMood = null;
  let bgmVol = 0.72;
  let hdr = false;
  let bitDepth = 10;

  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (a === "--preset" && args[i + 1]) {
      presetName = args[++i];
    } else if (a === "--format" && args[i + 1]) {
      formatMode = args[++i].toLowerCase();
    } else if (a === "--bitrate" && args[i + 1]) {
      const b = Number(args[++i]);
      if (Number.isFinite(b) && b > 5) bitrateOverride = b;
    } else if ((a === "--capture-fps" || a === "--source-fps") && args[i + 1]) {
      const f = Number(args[++i]);
      if (Number.isFinite(f) && f > 0) captureFpsOverride = f;
    } else if (a === "--hdr") {
      hdr = true;
      bitDepth = 10;
    } else if (a === "--10bit") {
      bitDepth = 10;
    } else if (a === "--8bit") {
      bitDepth = 8;
    } else if (a === "--bgm") {
      const next = args[i + 1];
      bgmMood = next && !next.startsWith("-") ? args[++i] : "auto";
    } else if (a === "--bgm-vol" && args[i + 1]) {
      const v = Number(args[++i]);
      bgmVol = Number.isFinite(v) ? Math.max(0, Math.min(1, v)) : 0.72;
    } else if (!a.startsWith("-")) {
      positional.push(a);
    }
  }

  const preset = VR360_PRESETS[presetName];
  if (!preset) {
    console.error(`Unknown preset "${presetName}". Valid: ${Object.keys(VR360_PRESETS).join(", ")}`);
    process.exit(1);
  }
  if (!["mvhevc", "moonplayer", "both"].includes(formatMode)) {
    console.error(`Unknown format "${formatMode}". Valid: mvhevc, moonplayer, both`);
    process.exit(1);
  }
  if (hdr && (formatMode === "mvhevc" || formatMode === "both")) {
    console.error(
      "Error: --hdr (10-bit Rec.2020 HLG) is supported with --format moonplayer (.mp4); native MV-HEVC .mov splitter uses 8-bit SDR. Pass --format moonplayer with --hdr, or omit --hdr for MV-HEVC."
    );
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
      : path.join(baseOutDir, `${baseStem}-visionpro-vr360.mov`);
  const moonOutput =
    outArg && formatMode === "moonplayer" && outArg.toLowerCase().endsWith(".mp4")
      ? outArg
      : path.join(
          baseOutDir,
          baseStem.endsWith("_360_TB") ? `${baseStem}.mp4` : `${baseStem}_360_TB.mp4`
        );
  const bitrateMbps = bitrateOverride || preset.bitrateMbps;
  const isWebmInput = parsed.ext.toLowerCase() === ".webm";
  const resolvedCaptureFps = isWebmInput
    ? captureFpsOverride || probeWebmCaptureFps(input)
    : null;
  const hasExactCaptureClock =
    isWebmInput &&
    resolvedCaptureFps !== null &&
    Math.abs(resolvedCaptureFps - Math.round(resolvedCaptureFps)) < 1e-3;

  const tempDir = fs.mkdtempSync(path.join(os.tmpdir(), "lagopus-vr360-"));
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
      console.log(`♪ Synthesized ambient BGM (${track.mood}) for VR360 track`);
    }

    if (formatMode === "moonplayer" || formatMode === "both") {
      const targetW = preset.eyeW;
      const targetH = preset.eyeH * 2;
      const mpArgs = ["-y", "-i", input];
      if (tempWavPath) {
        mpArgs.push("-stream_loop", "-1", "-i", tempWavPath);
      }
      mpArgs.push(
        ...buildHevcEncodeArgs({
          targetW,
          targetH,
          fps: preset.fps,
          captureFps: resolvedCaptureFps,
          bitrateMbps,
          bitDepth,
          hdr,
          exactFramePts: hasExactCaptureClock,
        }),
        "-movflags",
        "+faststart"
      );
      if (tempWavPath) {
        mpArgs.push("-map", "0:v:0", "-map", "1:a:0", "-c:a", "aac", "-b:a", "192k", "-shortest");
      } else {
        mpArgs.push(...buildSourceAudioPtsArgs(input), "-c:a", "aac", "-b:a", "192k");
      }
      const stagingMp4 = `${moonOutput}.enc-tmp-${process.pid}.mp4`;
      mpArgs.push(stagingMp4);
      console.log(`> ffmpeg ${mpArgs.join(" ")}`);
      const mpRes = spawnSync("ffmpeg", mpArgs, { stdio: "inherit" });
      if (mpRes.status !== 0) {
        try { if (fs.existsSync(stagingMp4)) fs.unlinkSync(stagingMp4); } catch (_e) {}
        process.exit(mpRes.status || 1);
      }
      try {
        injectSpatialMetadataFile(stagingMp4, stagingMp4, { mode: "vr360" });
        fs.renameSync(stagingMp4, moonOutput);
      } catch (err) {
        try { if (fs.existsSync(stagingMp4)) fs.unlinkSync(stagingMp4); } catch (_e) {}
        throw err;
      }
      console.log(
        `✓ Ready for YouTube VR / Quest / Moon Player VR360 (${hdr ? "10-bit HLG HDR" : `${bitDepth}-bit`} + st3d/sv3d): ${moonOutput}`
      );
    }

    if (formatMode === "mvhevc" || formatMode === "both") {
      let swiftInput = input;
      const ext = parsed.ext.toLowerCase();
      const needsIntermediate = (ext !== ".mov" && ext !== ".mp4") || Boolean(tempWavPath);
      let swiftExactFramePts = false;

      if (needsIntermediate) {
        swiftInput = path.join(tempDir, "intermediate-ou.mov");
        const fpsInt = Math.max(1, Math.round(preset.fps));
        const ffArgs = ["-y", "-i", input];
        if (tempWavPath) {
          ffArgs.push("-stream_loop", "-1", "-i", tempWavPath);
        }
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
            "-b:v", `${Math.max(240, Math.round(bitrateMbps * 3.0))}M`,
            "-tag:v", "hvc1",
            "-pix_fmt", "yuv420p"
          );
          if (tempWavPath) {
            ffArgs.push("-map", "0:v:0", "-map", "1:a:0", "-c:a", "aac", "-b:a", "192k", "-shortest");
          } else {
            ffArgs.push(...buildSourceAudioPtsArgs(input), "-c:a", "aac", "-b:a", "192k");
          }
        }
        ffArgs.push(swiftInput);

        console.log(`> ffmpeg ${ffArgs.join(" ")}`);
        const ffRes = spawnSync("ffmpeg", ffArgs, { stdio: "inherit" });
        if (ffRes.status !== 0) {
          process.exit(ffRes.status || 1);
        }
      }

      const swiftArgs = [
        swiftEncoderPath,
        ...(swiftExactFramePts ? ["--exact-frame-pts"] : []),
        swiftInput,
        mvhevcOutput,
        String(bitrateMbps),
        String(preset.eyeW),
        String(preset.eyeH),
        "vr360",
      ];
      console.log(`> swift ${swiftArgs.join(" ")}`);
      const swRes = spawnSync("swift", swiftArgs, { stdio: "inherit" });
      if (swRes.status !== 0) {
        process.exit(swRes.status || 1);
      }
      console.log(`\n✓ Ready for Apple Vision Pro Files/Photos 360° (MV-HEVC): ${mvhevcOutput}`);
    }
  } finally {
    fs.rmSync(tempDir, { recursive: true, force: true });
  }
}
