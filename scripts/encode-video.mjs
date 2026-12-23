#!/usr/bin/env node
// Node.js Video Encoding, Generative Ambient Soundtrack Synthesis & Transcoding Helper (FFmpeg CLI)
// Usage:
//   node scripts/encode-video.mjs <input.webm|frames/frame_%05d.png> [output.mp4]
// Options:
//   --fps <60>             Output framerate (default: 60)
//   --crf <16>             H.264 quality CRF, lower is higher quality (default: 16)
//   --scale <W:H>          Optional ffmpeg scale filter, e.g. 1920:-2 or 1280:-2
//   --bgm [mood]           Synthesize slow ambient music & mux as AAC 192k (cosmic|crystal|deep-sea|quantum|cathedral|auto)
//   --bgm-vol <0.72>       Ambient music volume 0.0..1.0 (default: 0.72)
//   --duration <sec>       Explicit duration in seconds for synthesized BGM (auto-detected via ffprobe if omitted)
//   --export-wav <out.wav> Standalone mode: synthesize slow ambient WAV file directly without video input
//   --gif                  Also export a 2-pass high-quality GIF alongside MP4

import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import {
  AMBIENT_MOODS,
  encodeWavBytes,
  resolveMoodForDemo,
  synthesizeAmbientTrack,
} from "../runtime/audio-synth.mjs";
import { buildHevcEncodeArgs } from "./platform-presets.mjs";

const args = process.argv.slice(2);
if (args.length === 0 || args.includes("-h") || args.includes("--help")) {
  console.log(`Lagopus Video & Generative Ambient Audio Encoder (FFmpeg CLI wrapper)
Usage:
  node scripts/encode-video.mjs <input.webm | frames/%05d.png> [output.mp4] [options]
  node scripts/encode-video.mjs --export-wav ambient.wav [--bgm cosmic] [--duration 30]

Options:
  --fps <60>             Output framerate (default: 60)
  --crf <16>             H.264 quality CRF (default: 16)
  --hevc / --10bit       Use Apple VideoToolbox 10-bit Main10 HEVC (hvc1, anti-banding)
  --hdr                  Encode 10-bit ITU-R BT.2100 Rec.2020 HLG HDR (Main 10 yuv420p10le)
  --scale <W:H>          Scale filter, e.g. 1920:-2
  --bgm [mood]           Generate & mux slow ambient BGM (${AMBIENT_MOODS.filter((m) => m !== "mute").join("|")})
  --bgm-vol <0.72>       BGM volume 0.0..1.0 (default: 0.72)
  --duration <sec>       Override BGM duration in seconds
  --export-wav <out.wav> Export standalone stereo 48kHz WAV soundtrack
  --gif                  Also export high-quality 2-pass GIF`);
  process.exit(0);
}

const positional = [];
let fps = "60";
let crf = "16";
let scale = null;
let makeGif = false;
let bgmMood = null;
let bgmVol = 0.72;
let explicitDuration = null;
let exportWavPath = null;
let useHevc10 = false;
let useHdr = false;

for (let i = 0; i < args.length; i++) {
  const a = args[i];
  if (a === "--fps" && args[i + 1]) {
    fps = args[++i];
  } else if (a === "--crf" && args[i + 1]) {
    crf = args[++i];
  } else if (a === "--hevc" || a === "--10bit") {
    useHevc10 = true;
  } else if (a === "--hdr") {
    useHevc10 = true;
    useHdr = true;
  } else if (a === "--scale" && args[i + 1]) {
    scale = args[++i];
  } else if (a === "--bgm") {
    const next = args[i + 1];
    if (next && !next.startsWith("-")) {
      bgmMood = args[++i];
    } else {
      bgmMood = "auto";
    }
  } else if (a === "--bgm-vol" && args[i + 1]) {
    const v = Number(args[++i]);
    bgmVol = Number.isFinite(v) ? Math.max(0, Math.min(1, v)) : 0.72;
  } else if (a === "--duration" && args[i + 1]) {
    const d = Number(args[++i]);
    explicitDuration = Number.isFinite(d) && d > 0 ? d : 10;
  } else if (a === "--export-wav" && args[i + 1]) {
    exportWavPath = args[++i];
  } else if (a === "--gif") {
    makeGif = true;
  } else if (!a.startsWith("-")) {
    positional.push(a);
  }
}

// Standalone WAV synthesis mode
if (exportWavPath) {
  const dur = explicitDuration || 30;
  const track = synthesizeAmbientTrack({
    durationSec: dur,
    sampleRate: 48000,
    mood: bgmMood || "cosmic",
    volume: bgmVol,
  });
  const wav = encodeWavBytes(track.left, track.right, track.sampleRate);
  fs.writeFileSync(exportWavPath, wav);
  console.log(`✓ Synthesized ${dur}s stereo 48kHz ambient WAV (${track.mood}): ${exportWavPath}`);
  process.exit(0);
}

const input = positional[0];
if (!input) {
  console.error("Error: missing input file or frame pattern.");
  process.exit(1);
}

const parsed = path.parse(input);
const output = positional[1] || path.join(parsed.dir || ".", `${parsed.name}-encoded.mp4`);
const isImageSeq = /%\d*d/.test(input);

function probeDurationSec(filePath) {
  if (isImageSeq) return null;
  const pr = spawnSync(
    "ffprobe",
    ["-v", "error", "-show_entries", "format=duration", "-of", "default=noprint_wrappers=1:nokey=1", filePath],
    { encoding: "utf8" }
  );
  if (pr.status === 0 && pr.stdout) {
    const d = Number(pr.stdout.trim());
    if (Number.isFinite(d) && d > 0.2) return d;
  }
  return null;
}

function inferDemoIdFromFilename(name) {
  const lower = name.toLowerCase();
  for (const id of [
    "blackhole-lens",
    "lorenz-attractor",
    "mesh-nebula",
    "crystal-sculpture",
    "prism-chamber",
    "kleinian-limit",
    "apollonian-twist",
    "hyperbolic-dome",
    "water-scatter",
    "curl-aurora",
    "gyroid-cathedral",
    "cyclone-sphere",
    "quantum-orbital",
    "hopf-fibration",
    "quaternion-julia",
    "fractal-zoom",
    "dsl-kaleido-prism",
    "tyndall-beams",
    "ribbon-prism",
  ]) {
    if (lower.includes(id)) return id;
  }
  return "";
}

let tempDir = null;
let tempWavPath = null;
if (bgmMood && bgmMood !== "mute") {
  const probedDur = probeDurationSec(input);
  const dur = explicitDuration || probedDur || 32;
  const demoHint = inferDemoIdFromFilename(parsed.name);
  const resolved = resolveMoodForDemo(demoHint, bgmMood);
  const loopable = !probedDur || Boolean(explicitDuration && probedDur > explicitDuration);
  const track = synthesizeAmbientTrack({
    durationSec: loopable ? Math.max(12, dur) + 2.5 : dur,
    sampleRate: 48000,
    mood: resolved,
    demoId: demoHint,
    volume: bgmVol,
    seamlessLoop: loopable,
  });
  tempDir = fs.mkdtempSync(path.join(os.tmpdir(), "lagopus-bgm-"));
  tempWavPath = path.join(tempDir, "bgm.wav");
  fs.writeFileSync(tempWavPath, encodeWavBytes(track.left, track.right, track.sampleRate));
  console.log(`♪ Synthesized ${track.durationSec.toFixed(1)}s ambient soundtrack (mood: ${track.mood})`);
}

const vfParts = [];
if (isImageSeq) {
  vfParts.push(`setpts=N/(${fps}*TB)`);
}
if (scale) {
  vfParts.push(`scale=${scale}:flags=lanczos`);
} else {
  vfParts.push("pad=ceil(iw/2)*2:ceil(ih/2)*2");
}

const gop = String(Math.max(24, Math.round(Number(fps) || 60)));
const ffmpegArgs = ["-y"];
if (isImageSeq) {
  ffmpegArgs.push("-framerate", fps);
}
ffmpegArgs.push("-i", input);
if (tempWavPath) {
  // Loop BGM seamlessly so video is never truncated by a shorter audio track; -shortest ends on video end
  ffmpegArgs.push("-stream_loop", "-1", "-i", tempWavPath);
}

if (useHevc10) {
  let targetW = null;
  let targetH = null;
  if (scale && scale.includes(":")) {
    const idx = scale.indexOf(":");
    const sw = scale.slice(0, idx).trim();
    const sh = scale.slice(idx + 1).trim();
    if (sw && sh) {
      targetW = sw;
      targetH = sh;
    }
  }
  const extraVf = isImageSeq ? [`setpts=N/(${fps}*TB)`] : [];
  ffmpegArgs.push(
    ...buildHevcEncodeArgs({
      targetW,
      targetH,
      fps: Number(fps) || 60,
      bitrateMbps: useHdr ? 55 : 45,
      bitDepth: 10,
      hdr: useHdr,
      extraVfPrefix: extraVf,
    })
  );
} else {
  ffmpegArgs.push(
    "-fps_mode", "cfr",
    "-r", fps,
    "-vf", vfParts.join(","),
    "-c:v", "libx264",
    "-profile:v", "high",
    "-level:v", "5.2",
    "-preset", "slow",
    "-crf", crf,
    "-maxrate", "48M",
    "-bufsize", "96M",
    "-g", gop,
    "-pix_fmt", "yuv420p"
  );
}

if (tempWavPath) {
  ffmpegArgs.push("-map", "0:v:0", "-map", "1:a:0", "-c:a", "aac", "-b:a", "192k", "-shortest");
} else if (!isImageSeq) {
  // Preserve any embedded Opus/AAC soundtrack already muxed into the input WebM
  ffmpegArgs.push("-c:a", "aac", "-b:a", "192k");
}

ffmpegArgs.push("-movflags", "+faststart", output);

console.log(`> ffmpeg ${ffmpegArgs.join(" ")}`);
let res;
try {
  res = spawnSync("ffmpeg", ffmpegArgs, { stdio: "inherit" });
} finally {
  if (tempDir && fs.existsSync(tempDir)) {
    fs.rmSync(tempDir, { recursive: true, force: true });
  }
}

if (res.error) {
  console.error("Failed to run ffmpeg. Install via `brew install ffmpeg`.");
  process.exit(1);
}
if (res.status !== 0) {
  process.exit(res.status || 1);
}
console.log(`\n✓ Encoded MP4: ${output}`);

if (makeGif) {
  const gifOut = output.replace(/\.[^.]+$/, ".gif");
  const gifScale = scale ? `scale=${scale}:flags=lanczos` : "scale=960:-1:flags=lanczos";
  const gifFilter = `fps=24,${gifScale},split[s0][s1];[s0]palettegen=max_colors=256[p];[s1][p]paletteuse=dither=bayer:bayer_scale=3`;
  const gifArgs = ["-y", "-i", output, "-vf", gifFilter, gifOut];
  console.log(`> ffmpeg ${gifArgs.join(" ")}`);
  const gRes = spawnSync("ffmpeg", gifArgs, { stdio: "inherit" });
  if (gRes.status === 0) {
    console.log(`✓ Encoded GIF: ${gifOut}`);
  }
}
