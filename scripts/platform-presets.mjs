// Canonical Multi-Platform Publishing Presets & Hardware 10-bit / HLG HDR VideoToolbox Filter Builder
// Shared across render-vr.mjs, encode-vr180.mjs, encode-vr360.mjs, and encode-video.mjs.

import { spawnSync } from "node:child_process";

// Returns audio filter args (`["-af", "asetpts=PTS-STARTPTS"]`) ONLY when the source audio stream starts
// at a negative PTS (such as WebM Opus `-0.0065s` pre-skip), preserving intentional positive A/V offsets.
export function buildSourceAudioPtsArgs(inputPath) {
  try {
    const pr = spawnSync(
      "ffprobe",
      [
        "-v",
        "error",
        "-select_streams",
        "a:0",
        "-show_entries",
        "stream=start_time",
        "-of",
        "default=noprint_wrappers=1:nokey=1",
        inputPath,
      ],
      { encoding: "utf8" }
    );
    if (pr.status === 0) {
      const st = Number((pr.stdout || "").trim().split(/\s+/)[0]);
      if (Number.isFinite(st) && st < -1e-6) {
        return ["-af", "asetpts=PTS-STARTPTS"];
      }
    }
  } catch (_e) {}
  return [];
}

// Probe the effective integer capture frame rate of a WebCodecs `.webm` capture via container packet count / duration
// when `--capture-fps` was not explicitly supplied on the CLI. Returns null if indeterminate or non-integer.
export function probeWebmCaptureFps(inputPath) {
  try {
    const pr = spawnSync(
      "ffprobe",
      [
        "-v",
        "error",
        "-select_streams",
        "v:0",
        "-count_packets",
        "-show_entries",
        "stream=nb_read_packets:format=duration",
        "-of",
        "json",
        inputPath,
      ],
      { encoding: "utf8" }
    );
    if (pr.status === 0 && pr.stdout) {
      const parsed = JSON.parse(pr.stdout);
      const pkts = Number(parsed?.streams?.[0]?.nb_read_packets);
      const dur = Number(parsed?.format?.duration);
      if (Number.isFinite(pkts) && pkts > 1 && Number.isFinite(dur) && dur > 0.05) {
        const rawFps = pkts / dur;
        const rounded = Math.round(rawFps);
        if (rounded >= 1 && Math.abs(rawFps - rounded) <= 0.6) {
          return rounded;
        }
      }
    }
  } catch (_e) {}
  return null;
}

export const PLATFORM_PRESETS = {
  "youtube-vr": {
    id: "youtube-vr",
    mode: "vr180",
    vrPreset: "60fps-8k",
    eyeW: 3840,
    eyeH: 3840,
    fps: 60, // Native 60fps UHD 8K (HEVC Level 6.0) — butter-smooth hardware decode on Vision Pro M2 / Moon Player & YouTube VR
    bitrateMbps: 88,
    bitDepth: 10,
    ssaa: 2,
    format: "moonplayer",
    suffix: "youtube-vr180-8k_180_LR",
    desc: "YouTube VR / Moon Player UHD 8K 60fps Smooth Master (7680x3840 SBS, 3840x3840/eye, Level 6.0 VBV 88Mbps, 10-bit HEVC)",
  },
  "youtube-vr360": {
    id: "youtube-vr360",
    mode: "vr360",
    vrPreset: "60fps-8k",
    eyeW: 5888,
    eyeH: 2944,
    fps: 60,
    bitrateMbps: 95,
    bitDepth: 10,
    ssaa: 2,
    format: "moonplayer",
    suffix: "youtube-vr360-8k_360_TB",
    desc: "Vision Pro M2 / YouTube VR 360° 35MP Level-6.0 Smooth Master (5888x5888 OU, 60fps, VBV 95Mbps, 10-bit HEVC + st3d/sv3d)",
  },
  deovr: {
    id: "deovr",
    mode: "vr180",
    vrPreset: "90fps-8k",
    eyeW: 3840,
    eyeH: 3840,
    fps: 90, // DeoVR natively supports 8K 90fps HEVC streaming
    bitrateMbps: 175,
    bitDepth: 10,
    ssaa: 2,
    format: "moonplayer",
    suffix: "deovr-8k90_180_LR",
    desc: "DeoVR 8K 90fps High-Refresh Stereo (7680x3840 SBS, 90fps, 2x SSAA, 10-bit Main10 HEVC + st3d/sv3d)",
  },
  visionpro: {
    id: "visionpro",
    mode: "vr180",
    vrPreset: "60fps-8k-max",
    eyeW: 4096,
    eyeH: 4096,
    fps: 60,
    bitrateMbps: 175,
    bitDepth: 10,
    ssaa: 2,
    format: "both",
    suffix: "visionpro-8k-max",
    desc: "Apple Vision Pro DCI 8K+ Maximum Micro-OLED Clarity (4096x4096/eye = 8192x4096, 60fps, 2x SSAA, MV-HEVC .mov + 10-bit MP4)",
  },
  "youtube-8k": {
    id: "youtube-8k",
    mode: "2d",
    width: 7680,
    height: 4320,
    fps: 60,
    bitrateMbps: 82,
    bitDepth: 10,
    ssaa: 2,
    format: "mp4",
    suffix: "8k60",
    desc: "Flatscreen UHD 8K60 16:9 Smooth Master (7680x4320, 60fps, HEVC Level 6.0 B-pyramid VBV 82Mbps, 2x SSAA, 10-bit)",
  },
  "youtube-4k": {
    id: "youtube-4k",
    mode: "2d",
    width: 3840,
    height: 2160,
    fps: 60,
    bitrateMbps: 55,
    bitDepth: 10,
    ssaa: 4,
    format: "mp4",
    suffix: "youtube-4k60",
    desc: "YouTube / Vimeo 4K60 16:9 Master (3840x2160, 60fps, 4x Halton SSAA, 10-bit Main10 HEVC, supports --hdr)",
  },
  "bilibili-4k": {
    id: "bilibili-4k",
    mode: "2d",
    width: 3840,
    height: 2160,
    fps: 60,
    bitrateMbps: 45,
    bitDepth: 10,
    ssaa: 4,
    format: "mp4",
    suffix: "bilibili-4k60",
    desc: "Bilibili 4K60 臻彩/HDR Master (3840x2160, 60fps, 4x Halton SSAA, 45Mbps 10-bit Main10 HEVC, supports --hdr)",
  },
  shorts: {
    id: "shorts",
    mode: "portrait",
    width: 2160,
    height: 3840,
    fps: 60,
    bitrateMbps: 42,
    bitDepth: 10,
    ssaa: 4,
    format: "mp4",
    suffix: "shorts-9x16-4k60",
    desc: "Shorts / Xiaohongshu / Douyin / Reels Vertical 9:16 4K60 (2160x3840, portrait FOV, 4x SSAA, 10-bit HEVC)",
  },
};

export const PLATFORM_ALIASES = {
  "youtube-vr180": "youtube-vr",
  ytvr: "youtube-vr",
  quest: "youtube-vr",
  youtube: "youtube-4k",
  vimeo: "youtube-4k",
  "vimeo-4k": "youtube-4k",
  bilibili: "bilibili-4k",
  bili: "bilibili-4k",
  portrait: "shorts",
  "shorts-9x16": "shorts",
  xiaohongshu: "shorts",
  xhs: "shorts",
  douyin: "shorts",
  reels: "shorts",
  tiktok: "shorts",
};

export function resolvePlatformPreset(name) {
  if (!name) return null;
  const key = String(name).trim().toLowerCase();
  const canonical = PLATFORM_ALIASES[key] || key;
  return PLATFORM_PRESETS[canonical] || null;
}

/**
 * Build FFmpeg video filter + Apple Silicon VideoToolbox HEVC Main10 / HLG HDR arguments.
 * - `hdr = true`: ITU-R BT.2100 Rec.2020 HLG (`arib-std-b67`) 10-bit Main10 (`yuv420p10le`)
 *   Inverts Chrome VP9's BT.709 RGB->YUV matrix via `gbrp10le` to recover exact shader `[R'_2020, G'_2020, B'_2020]`
 *   electrical HLG code values, then encodes with exact `bt2020nc` matrix + VUI / MP4 `colr` tags.
 * - `hdr = false, bitDepth = 10`: 10-bit SDR BT.709 Main10 (`yuv420p10le`) — eliminates dark-gradient color banding!
 * - `hdr = false, bitDepth = 8`: Legacy 8-bit SDR BT.709 (`yuv420p`).
 */
export function buildHevcEncodeArgs({
  targetW = null,
  targetH = null,
  fps = 60,
  captureFps = null,
  bitrateMbps = 50,
  bitDepth = 10,
  hdr = false,
  exactFramePts = false,
  extraVfPrefix = [],
} = {}) {
  const use10Bit = Boolean(hdr) || Number(bitDepth) >= 10;
  const wExpr = targetW ? String(targetW) : "ceil(iw/2)*2";
  const hExpr = targetH ? String(targetH) : "ceil(ih/2)*2";
  // Enable Apple VideoToolbox hardware B-frame pyramid (-bf 2), 5-second GOP (-g 5*fps, avoiding 2s IDR decode spikes),
  // and strict VBV peak cap for uniform packet sizes and zero hitching on macOS QuickTime / IINA / Vision Pro Moon Player!
  const maxRateMbps = Math.max(bitrateMbps + 8, Math.round(bitrateMbps * 1.22));
  const bufSizeMbps = Math.max(bitrateMbps + 16, Math.round(bitrateMbps * 1.65));
  const fpsInt = Math.max(1, Math.round(fps));
  const srcFpsNum = Number(captureFps);
  const hasValidCaptureFps =
    Number.isFinite(srcFpsNum) && srcFpsNum > 0 && Math.abs(srcFpsNum - Math.round(srcFpsNum)) < 1e-3;
  const captureFpsInt = hasValidCaptureFps ? Math.max(1, Math.round(srcFpsNum)) : fpsInt;
  const gopFrames = Math.max(60, fpsInt * 5);
  const vf =
    exactFramePts && (captureFps === null || hasValidCaptureFps)
      ? [`settb=1/${captureFpsInt}`, "setpts=N", ...extraVfPrefix]
      : [...extraVfPrefix];

  if (hdr) {
    vf.push(
      `scale=${wExpr}:${hExpr}:flags=lanczos`,
      "format=p010le",
      "setparams=range=tv:color_primaries=bt2020:color_trc=arib-std-b67:colorspace=bt2020nc"
    );
    return [
      "-vf",
      vf.join(","),
      "-fps_mode",
      "cfr",
      "-r",
      String(fps),
      "-c:v",
      "hevc_videotoolbox",
      "-profile:v",
      "main10",
      "-bf",
      "2",
      "-b:v",
      `${bitrateMbps}M`,
      "-maxrate",
      `${maxRateMbps}M`,
      "-bufsize",
      `${bufSizeMbps}M`,
      "-g",
      String(gopFrames),
      "-tag:v",
      "hvc1",
      "-color_range",
      "tv",
      "-color_primaries",
      "bt2020",
      "-color_trc",
      "arib-std-b67",
      "-colorspace",
      "bt2020nc",
    ];
  }

  if (targetW && targetH) {
    vf.push(`scale=${targetW}:${targetH}:out_range=tv:flags=lanczos`);
  } else {
    vf.push("pad=ceil(iw/2)*2:ceil(ih/2)*2", "scale=iw:ih:out_range=tv");
  }
  if (use10Bit) {
    vf.push("format=p010le", "setparams=range=tv:color_primaries=bt709:color_trc=bt709:colorspace=bt709");
  }

  const out = [
    "-vf",
    vf.join(","),
    "-fps_mode",
    "cfr",
    "-r",
    String(fps),
    "-c:v",
    "hevc_videotoolbox",
  ];
  if (use10Bit) {
    out.push("-profile:v", "main10");
  } else {
    out.push("-pix_fmt", "yuv420p");
  }
  out.push(
    "-bf",
    "2",
    "-b:v",
    `${bitrateMbps}M`,
    "-maxrate",
    `${maxRateMbps}M`,
    "-bufsize",
    `${bufSizeMbps}M`,
    "-g",
    String(gopFrames),
    "-tag:v",
    "hvc1",
    "-color_range",
    "tv",
    "-color_primaries",
    "bt709",
    "-color_trc",
    "bt709",
    "-colorspace",
    "bt709"
  );
  return out;
}
