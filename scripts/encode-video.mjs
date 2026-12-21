#!/usr/bin/env node
// Node.js Video Encoding & Transcoding Helper for Lagopus Recordings (uses local ffmpeg)
// Usage:
//   node scripts/encode-video.mjs <input.webm|frames/frame_%05d.png> [output.mp4]
// Options:
//   --fps <60>        Output framerate (default: 60)
//   --crf <16>        H.264 quality CRF, lower is higher quality (default: 16)
//   --scale <W:H>     Optional ffmpeg scale filter, e.g. 1920:-2 or 1280:-2
//   --gif             Also export a 2-pass high-quality GIF alongside MP4

import { spawnSync } from "node:child_process";
import path from "node:path";

const args = process.argv.slice(2);
if (args.length === 0 || args.includes("-h") || args.includes("--help")) {
  console.log(`Lagopus Video Encoder (FFmpeg CLI wrapper)
Usage:
  node scripts/encode-video.mjs <input.webm | frames/%05d.png> [output.mp4] [--fps 60] [--crf 16] [--scale 1920:-2] [--gif]

Examples:
  node scripts/encode-video.mjs ~/Downloads/prism-chamber.webm
  node scripts/encode-video.mjs ~/Downloads/water.webm out.mp4 --crf 15 --scale 1920:-2
  node scripts/encode-video.mjs ~/Downloads/demo.webm out.mp4 --gif`);
  process.exit(0);
}

const positional = [];
let fps = "60";
let crf = "16";
let scale = null;
let makeGif = false;

for (let i = 0; i < args.length; i++) {
  const a = args[i];
  if (a === "--fps" && args[i + 1]) {
    fps = args[++i];
  } else if (a === "--crf" && args[i + 1]) {
    crf = args[++i];
  } else if (a === "--scale" && args[i + 1]) {
    scale = args[++i];
  } else if (a === "--gif") {
    makeGif = true;
  } else if (!a.startsWith("-")) {
    positional.push(a);
  }
}

const input = positional[0];
if (!input) {
  console.error("Error: missing input file or frame pattern.");
  process.exit(1);
}

const parsed = path.parse(input);
const output = positional[1] || path.join(parsed.dir || ".", `${parsed.name}-encoded.mp4`);
const isImageSeq = /%\d*d/.test(input);

const vfParts = [];
if (isImageSeq) {
  // For raw image sequences, assign exact constant frame timestamps by index N
  vfParts.push(`setpts=N/(${fps}*TB)`);
}
if (scale) {
  vfParts.push(`scale=${scale}:flags=lanczos`);
} else {
  // Ensure even dimensions required by yuv420p H.264
  vfParts.push("pad=ceil(iw/2)*2:ceil(ih/2)*2");
}

const gop = String(Math.max(24, Math.round(Number(fps) || 60)));
const ffmpegArgs = ["-y"];
if (isImageSeq) {
  ffmpegArgs.push("-framerate", fps);
}
ffmpegArgs.push("-i", input);
ffmpegArgs.push(
  "-fps_mode", "cfr",
  "-r", fps,
  "-vf", vfParts.join(","),
  "-c:v", "libx264",
  "-profile:v", "high",
  "-level:v", "5.2",
  "-preset", "slow",
  "-crf", crf,
  // Cap VBV peak bitrate to 48Mbps / 96M buffer so 4K60 hardware decoders never stall!
  "-maxrate", "48M",
  "-bufsize", "96M",
  "-g", gop,
  "-pix_fmt", "yuv420p",
  "-movflags", "+faststart",
  output
);

console.log(`> ffmpeg ${ffmpegArgs.join(" ")}`);
const res = spawnSync("ffmpeg", ffmpegArgs, { stdio: "inherit" });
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
