#!/usr/bin/env node
// Apple Vision Pro (1st-Gen M2) VR180 MV-HEVC Encoder CLI
// Converts a Lagopus Side-by-Side (SBS) VR180 video (.webm/.mp4/.mov) into a native
// Apple Vision Pro VR180 MV-HEVC .mov (HalfEquirectangular APMP, 180° HFOV, 63mm IPD + AAC BGM).
//
// Usage:
//   node scripts/encode-vr180.mjs <input_sbs.webm|mp4|mov> [output_vr180.mov] [options]
// Options:
//   --preset <60fps-8k|90fps-6k|90fps-4k>  Vision Pro M2 preset (default: 60fps-8k = 3840x3840/eye max Micro-OLED clarity)
//   --format <mvhevc|moonplayer|both>       Output format (default: mvhevc; moonplayer outputs *_180_LR.mp4 HEVC)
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

// Curated presets tuned for Vision Pro M2, YouTube VR, Quest & DeoVR
export const VR180_PRESETS = {
  "90fps-4k": {
    eyeW: 2048,
    eyeH: 2048,
    fps: 90,
    bitrateMbps: 55,
    desc: "Fast preview / silky 90Hz (2048x2048/eye, 90fps, 55 Mbps)",
  },
  "90fps-6k": {
    eyeW: 2880,
    eyeH: 2880,
    fps: 90,
    bitrateMbps: 90,
    desc: "Recommended M2 Vision Pro sweet spot (2880x2880/eye, 90fps, 90 Mbps)",
  },
  "deovr-6k90": {
    eyeW: 2880,
    eyeH: 2880,
    fps: 90,
    bitrateMbps: 90,
    desc: "DeoVR 6K 90fps High-Refresh Stereo (5760x2880 SBS, 90fps, 10-bit HEVC + st3d/sv3d)",
  },
  "youtube-5k60": {
    eyeW: 2880,
    eyeH: 2880,
    fps: 60,
    bitrateMbps: 68,
    desc: "YouTube VR 5.7K60 Balanced (5760x2880 SBS, 60fps, 10-bit HEVC + st3d/sv3d)",
  },
  "youtube-8k60": {
    eyeW: 3840,
    eyeH: 3840,
    fps: 60,
    bitrateMbps: 68,
    desc: "YouTube VR / Moon Player UHD 8K60 Ultra-Smooth Master (7680x3840 SBS, 60fps, Level 6.0 bf=2 5s-GOP VBV 68 Mbps)",
  },
  "60fps-8k": {
    eyeW: 3840,
    eyeH: 3840,
    fps: 60,
    bitrateMbps: 68,
    desc: "UHD 8K Vision Pro / Moon Player Ultra-Smooth Master (3840x3840/eye, 7680x3840 SBS, 60fps, Level 6.0 VBV 68 Mbps)",
  },
  "90fps-8k": {
    eyeW: 3840,
    eyeH: 3840,
    fps: 90,
    bitrateMbps: 92,
    desc: "UHD 8K 90Hz High-Refresh Vision Pro / DeoVR (3840x3840/eye, 7680x3840 SBS, 90fps, VBV 92 Mbps)",
  },
  "60fps-8k-max": {
    eyeW: 4096,
    eyeH: 4096,
    fps: 60,
    bitrateMbps: 74,
    desc: "DCI 8K+ Ultra-Smooth Clarity (4096x4096/eye, 8192x4096 SBS, 60fps, Level 6.0 bf=2 5s-GOP VBV 74 Mbps)",
  },
  "90fps-8k-max": {
    eyeW: 4096,
    eyeH: 4096,
    fps: 90,
    bitrateMbps: 125,
    desc: "DCI 8K+ 90Hz Ultra Master (4096x4096/eye, 8192x4096 SBS, 90fps, VBV 125 Mbps)",
  },
};

function printHelp() {
  console.log(`Lagopus Apple Vision Pro VR180 MV-HEVC Encoder
Usage:
  node scripts/encode-vr180.mjs <input_sbs.webm|mp4|mov> [output_vr180.mov] [options]

Presets (tuned for 1st-Gen Apple Vision Pro M2 Micro-OLED ~3660x3200/eye):
  --preset 60fps-8k   ${VR180_PRESETS["60fps-8k"].desc}  [default]
  --preset 90fps-6k   ${VR180_PRESETS["90fps-6k"].desc}
  --preset 90fps-4k   ${VR180_PRESETS["90fps-4k"].desc}

Options:
  --format <mode>     mvhevc (Vision Pro Files/Photos .mov) [default],
                      moonplayer (10-bit HEVC hvc1 *_180_LR.mp4 + YouTube VR st3d/sv3d),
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
  let presetName = "60fps-8k";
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

  const preset = VR180_PRESETS[presetName];
  if (!preset) {
    console.error(`Unknown preset "${presetName}". Valid: ${Object.keys(VR180_PRESETS).join(", ")}`);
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
      : path.join(baseOutDir, `${baseStem}-visionpro-vr180.mov`);
  const moonOutput =
    outArg && formatMode === "moonplayer" && outArg.toLowerCase().endsWith(".mp4")
      ? outArg
      : path.join(
          baseOutDir,
          baseStem.endsWith("_180_LR") ? `${baseStem}.mp4` : `${baseStem}_180_LR.mp4`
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

  const tempDir = fs.mkdtempSync(path.join(os.tmpdir(), "lagopus-vr180-"));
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
      console.log(`♪ Synthesized ambient BGM (${track.mood}) for VR180 track`);
    }

    if (formatMode === "moonplayer" || formatMode === "both") {
      const targetW = preset.eyeW * 2;
      const targetH = preset.eyeH;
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
        injectSpatialMetadataFile(stagingMp4, stagingMp4, { mode: "vr180" });
        fs.renameSync(stagingMp4, moonOutput);
      } catch (err) {
        try { if (fs.existsSync(stagingMp4)) fs.unlinkSync(stagingMp4); } catch (_e) {}
        throw err;
      }
      console.log(
        `✓ Ready for YouTube VR / DeoVR / Quest / Moon Player (${hdr ? "10-bit HLG HDR" : `${bitDepth}-bit`} + st3d/sv3d): ${moonOutput}`
      );
    }

    if (formatMode === "mvhevc" || formatMode === "both") {
      let swiftInput = input;
      const ext = parsed.ext.toLowerCase();
      const needsIntermediate = (ext !== ".mov" && ext !== ".mp4") || Boolean(tempWavPath);
      let swiftExactFramePts = false;

      if (needsIntermediate) {
        swiftInput = path.join(tempDir, "intermediate-sbs.mov");
        const fpsInt = Math.max(1, Math.round(preset.fps));
        const ffArgs = ["-y", "-i", input];
        if (tempWavPath) {
          ffArgs.push("-stream_loop", "-1", "-i", tempWavPath);
        }
        if ((ext === ".mov" || ext === ".mp4") && tempWavPath) {
          // Direct MOV/MP4 with BGM: remux video losslessly without altering source fractional/VFR timestamps!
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
      ];
      console.log(`> swift ${swiftArgs.join(" ")}`);
      const swRes = spawnSync("swift", swiftArgs, { stdio: "inherit" });
      if (swRes.status !== 0) {
        process.exit(swRes.status || 1);
      }
      console.log(`\n✓ Ready for Apple Vision Pro Files/Photos (MV-HEVC): ${mvhevcOutput}`);
    }
  } finally {
    fs.rmSync(tempDir, { recursive: true, force: true });
  }
}
