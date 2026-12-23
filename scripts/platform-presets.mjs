// Canonical Multi-Platform Publishing Presets & Hardware 10-bit / HLG HDR VideoToolbox Filter Builder
// Shared across render-vr.mjs, encode-vr180.mjs, encode-vr360.mjs, and encode-video.mjs.

export const PLATFORM_PRESETS = {
  "youtube-vr": {
    id: "youtube-vr",
    mode: "vr180",
    vrPreset: "youtube-8k60",
    eyeW: 3840,
    eyeH: 3840,
    fps: 60, // YouTube caps at 60fps; native 60fps avoids server-side 90->60 frame-drop judder
    bitrateMbps: 100,
    bitDepth: 10,
    ssaa: 2,
    format: "moonplayer",
    suffix: "youtube-vr180_180_LR",
    desc: "YouTube VR / Meta Quest TV 8K60 Master (7680x3840 SBS, 60fps, 2x SSAA, 10-bit Main10 HEVC + st3d/sv3d)",
  },
  "youtube-vr360": {
    id: "youtube-vr360",
    mode: "vr360",
    vrPreset: "youtube-6k60",
    eyeW: 5760,
    eyeH: 2880,
    fps: 60,
    bitrateMbps: 110,
    bitDepth: 10,
    ssaa: 2,
    format: "moonplayer",
    suffix: "youtube-vr360_360_TB",
    desc: "YouTube VR 360° 6K60 Stereo Master (5760x5760 OU, 60fps, 2x SSAA, 10-bit Main10 HEVC + st3d/sv3d)",
  },
  deovr: {
    id: "deovr",
    mode: "vr180",
    vrPreset: "deovr-6k90",
    eyeW: 2880,
    eyeH: 2880,
    fps: 90, // DeoVR natively supports 90fps HEVC streaming
    bitrateMbps: 90,
    bitDepth: 10,
    ssaa: 2,
    format: "moonplayer",
    suffix: "deovr-6k90_180_LR",
    desc: "DeoVR 6K 90fps High-Refresh Stereo (5760x2880 SBS, 90fps, 2x SSAA, 10-bit Main10 HEVC + st3d/sv3d)",
  },
  visionpro: {
    id: "visionpro",
    mode: "vr180",
    vrPreset: "90fps-6k",
    eyeW: 2880,
    eyeH: 2880,
    fps: 90,
    bitrateMbps: 90,
    bitDepth: 10,
    ssaa: 2,
    format: "both",
    suffix: "visionpro-6k90",
    desc: "Apple Vision Pro M2 6K 90fps Native MV-HEVC .mov + 10-bit _180_LR.mp4",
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
  bitrateMbps = 50,
  bitDepth = 10,
  hdr = false,
  extraVfPrefix = [],
} = {}) {
  const use10Bit = Boolean(hdr) || Number(bitDepth) >= 10;
  const wExpr = targetW ? String(targetW) : "ceil(iw/2)*2";
  const hExpr = targetH ? String(targetH) : "ceil(ih/2)*2";
  const vf = [...extraVfPrefix];

  if (hdr) {
    vf.push(
      "format=gbrp10le",
      `scale=${wExpr}:${hExpr}:out_color_matrix=bt2020:out_range=tv:flags=lanczos`,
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
      "-b:v",
      `${bitrateMbps}M`,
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
    "-b:v",
    `${bitrateMbps}M`,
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
