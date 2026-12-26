// Browser-Direct WebGPU Canvas Video + Generative Ambient Audio Recorder & WebCodecs 4K Exporter
// Supports:
//   1. Live 60fps MediaRecorder (Canvas video + live Web Audio generative ambient BGM track)
//   2. Offline frame-exact 4K60 WebCodecs VideoEncoder (VP9) + AudioEncoder (Opus) dual-track .webm muxing
//   3. Standalone 48kHz 16-bit stereo RIFF .wav ambient soundtrack export

import { paint_lagopus_tree_$x_ as paintLagopusTree } from "../js-out/lagopus.core.gpu.mjs";
import {
  buildAv1CodecPrivate,
  extractAv1SequenceHeaderObu,
  MiniWebmMuxer,
} from "./webm-muxer.mjs";
import {
  synthesizeAmbientTrack,
  encodeWavBytes,
  resolveMoodForDemo,
  sharedAmbientAudio,
} from "./audio-synth.mjs";

const PREFERRED_MIME_TYPES = [
  { mime: "video/mp4;codecs=avc1.640028", avMime: "video/mp4;codecs=avc1.640028,mp4a.40.2", ext: "mp4", label: "MP4 (H.264)" },
  { mime: "video/mp4;codecs=avc1", avMime: "video/mp4", ext: "mp4", label: "MP4 (H.264)" },
  { mime: "video/mp4", avMime: "video/mp4", ext: "mp4", label: "MP4" },
  { mime: "video/webm;codecs=vp9", avMime: "video/webm;codecs=vp9,opus", ext: "webm", label: "WebM (VP9)" },
  { mime: "video/webm;codecs=vp8", avMime: "video/webm;codecs=vp8,opus", ext: "webm", label: "WebM (VP8)" },
  { mime: "video/webm", avMime: "video/webm", ext: "webm", label: "WebM" },
];

export function pickSupportedVideoFormat(withAudio = false) {
  if (typeof MediaRecorder === "undefined") {
    return null;
  }
  if (withAudio) {
    for (const item of PREFERRED_MIME_TYPES) {
      if (item.avMime && MediaRecorder.isTypeSupported(item.avMime)) {
        return { mime: item.avMime, ext: item.ext, label: item.label };
      }
    }
  }
  for (const item of PREFERRED_MIME_TYPES) {
    if (MediaRecorder.isTypeSupported(item.mime)) {
      return { mime: item.mime, ext: item.ext, label: item.label };
    }
  }
  return { mime: "", ext: "webm", label: "WebM" };
}

function triggerDownload(blob, filename) {
  const url = URL.createObjectURL(blob);
  const a = document.createElement("a");
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 4000);
}

function formatTimestamp() {
  const d = new Date();
  const pad = (n) => String(n).padStart(2, "0");
  return `${d.getFullYear()}${pad(d.getMonth() + 1)}${pad(d.getDate())}-${pad(d.getHours())}${pad(d.getMinutes())}${pad(d.getSeconds())}`;
}

let recorder = null;
let recordingBusy = false;
let recordingStartMs = 0;
let timerInterval = null;

export function isRecording() {
  return recordingBusy || (recorder !== null && recorder.state === "recording");
}

export function startCanvasRecording({
  canvas = document.querySelector("canvas"),
  fps = 60,
  bitrateMbps = 16,
  prefix = "lagopus",
  demoId = "",
  includeAudio = true,
  onTick = null,
  onStop = null,
} = {}) {
  if (isRecording()) return false;
  if (!canvas || typeof canvas.captureStream !== "function") {
    throw new Error("Canvas captureStream() is not supported in this browser.");
  }

  if (demoId) sharedAmbientAudio.setDemo(demoId);
  let audioTrack = null;
  let audioReleased = false;
  const releaseAudioOnce = () => {
    if (audioTrack && !audioReleased) {
      audioReleased = true;
      sharedAmbientAudio.releaseRecordingTrack();
    }
  };
  if (includeAudio && sharedAmbientAudio.effectiveMood() !== "mute") {
    audioTrack = sharedAmbientAudio.acquireRecordingTrack();
  }

  let sessionStream = null;
  let sessionRecorder = null;
  let sessionFmt = null;
  let attachedAudio = false;
  const sessionChunks = [];
  const sessionPrefix = prefix;

  try {
    const fmt = pickSupportedVideoFormat(Boolean(audioTrack));
    if (!fmt) {
      throw new Error("MediaRecorder is not supported in this browser.");
    }

    sessionStream = canvas.captureStream(fps);
    if (audioTrack) {
      sessionStream.addTrack(audioTrack);
      attachedAudio = true;
    }

    sessionFmt = fmt;
    try {
      const options = {
        videoBitsPerSecond: Math.round(bitrateMbps * 1_000_000),
      };
      if (attachedAudio) {
        options.audioBitsPerSecond = 128_000;
      }
      if (sessionFmt.mime) {
        options.mimeType = sessionFmt.mime;
      }
      sessionRecorder = new MediaRecorder(sessionStream, options);
    } catch (_err) {
      // Graceful fallback to video-only stream if browser rejects combined AV codec container
      if (attachedAudio) {
        sessionStream.removeTrack(audioTrack);
        releaseAudioOnce();
        attachedAudio = false;
      }
      sessionFmt = pickSupportedVideoFormat(false);
      const fallbackOpts = { videoBitsPerSecond: Math.round(bitrateMbps * 1_000_000) };
      if (sessionFmt && sessionFmt.mime) fallbackOpts.mimeType = sessionFmt.mime;
      sessionRecorder = new MediaRecorder(sessionStream, fallbackOpts);
    }

    recorder = sessionRecorder;
    recordingBusy = true;

    sessionRecorder.ondataavailable = (ev) => {
      if (ev.data && ev.data.size > 0) {
        sessionChunks.push(ev.data);
      }
    };
    sessionRecorder.onstop = () => {
      if (timerInterval) {
        clearInterval(timerInterval);
        timerInterval = null;
      }
      sessionStream.getVideoTracks().forEach((t) => t.stop());
      releaseAudioOnce();
      const blob = new Blob(sessionChunks, {
        type: (sessionFmt && sessionFmt.mime) || "video/webm",
      });
      const filename = `${sessionPrefix}-${formatTimestamp()}.${(sessionFmt && sessionFmt.ext) || "webm"}`;
      if (blob.size > 0) {
        triggerDownload(blob, filename);
      }
      if (recorder === sessionRecorder) {
        recorder = null;
      }
      recordingBusy = false;
      if (onStop) onStop(filename, blob.size, attachedAudio);
    };

    recordingStartMs = performance.now();
    sessionRecorder.start(250);
  } catch (setupErr) {
    if (sessionStream) {
      sessionStream.getVideoTracks().forEach((t) => t.stop());
    }
    releaseAudioOnce();
    if (recorder === sessionRecorder) {
      recorder = null;
    }
    recordingBusy = false;
    throw setupErr;
  }
  if (onTick) {
    onTick(0);
    timerInterval = setInterval(() => {
      onTick(Math.floor((performance.now() - recordingStartMs) / 1000));
    }, 250);
  }
  return true;
}

export function stopCanvasRecording() {
  if (!recorder || recorder.state !== "recording") return false;
  recorder.stop();
  return true;
}

export function captureCanvasPng(prefix = "lagopus") {
  const canvas = document.querySelector("canvas");
  if (!canvas) return;
  paintLagopusTree();
  canvas.toBlob((blob) => {
    if (!blob) return;
    triggerDownload(blob, `${prefix}-${formatTimestamp()}.png`);
  }, "image/png");
}

export function exportAmbientWav({
  durationSec = 30,
  mood = sharedAmbientAudio.mood,
  demoId = sharedAmbientAudio.demoId,
  volume = sharedAmbientAudio.volume,
  prefix = "lagopus-ambient",
} = {}) {
  const resolved = resolveMoodForDemo(demoId, mood);
  const effectiveMood = resolved === "mute" ? "cosmic" : resolved;
  const track = synthesizeAmbientTrack({
    durationSec,
    sampleRate: 48000,
    mood: effectiveMood,
    demoId,
    volume: Math.max(0.25, volume),
    fadeInSec: 1.8,
    fadeOutSec: 2.5,
  });
  const wavBytes = encodeWavBytes(track.left, track.right, track.sampleRate);
  const blob = new Blob([wavBytes], { type: "audio/wav" });
  const filename = `${prefix}-${track.mood}-${formatTimestamp()}.wav`;
  triggerDownload(blob, filename);
  return { filename, bytes: blob.size, mood: track.mood, durationSec };
}

export async function captureDeterministicFrames({
  frameCount = 120,
  fps = 60,
  stepFn = null,
  onProgress = null,
  prefix = "lagopus-seq",
} = {}) {
  const canvas = document.querySelector("canvas");
  if (!canvas) throw new Error("Canvas not found");
  const dt = 1.0 / fps;
  const blobs = [];
  const wasRunning =
    typeof window !== "undefined" && typeof window.__lagopusPauseLoop === "function"
      ? window.__lagopusPauseLoop()
      : false;
  try {
    for (let i = 0; i < frameCount; i++) {
      if (stepFn) stepFn(dt, i * dt);
      else if (typeof window !== "undefined" && window.__lagopusStepFrame) {
        window.__lagopusStepFrame(dt, i * dt);
      } else {
        paintLagopusTree();
      }
      await new Promise((resolve) => {
        canvas.toBlob((blob) => {
          if (blob) blobs.push(blob);
          resolve();
        }, "image/png");
      });
      if (onProgress) onProgress(i + 1, frameCount);
    }
  } finally {
    if (typeof window !== "undefined" && typeof window.__lagopusResumeLoop === "function") {
      window.__lagopusResumeLoop(wasRunning);
    }
  }
  return { prefix, fps, blobs };
}

// Helper: Encode stereo Float32 ambient audio into WebCodecs Opus chunks for MiniWebmMuxer
async function encodeOfflineOpusAudio(muxer, { durationSec, demoId, mood, volume }) {
  const resolvedMood = resolveMoodForDemo(demoId, mood);
  if (
    resolvedMood === "mute" ||
    volume <= 0.001 ||
    typeof AudioEncoder === "undefined" ||
    typeof AudioData === "undefined"
  ) {
    return { encoded: false, mood: resolvedMood };
  }

  const audioCfg = {
    codec: "opus",
    sampleRate: 48000,
    numberOfChannels: 2,
    bitrate: 128_000,
  };
  try {
    const sup = await AudioEncoder.isConfigSupported(audioCfg);
    if (!sup || !sup.supported) {
      return { encoded: false, mood: resolvedMood };
    }
  } catch (_e) {
    return { encoded: false, mood: resolvedMood };
  }

  const track = synthesizeAmbientTrack({
    durationSec,
    sampleRate: 48000,
    mood: resolvedMood,
    demoId,
    volume,
    fadeInSec: Math.min(1.5, durationSec * 0.2),
    fadeOutSec: Math.min(2.0, durationSec * 0.25),
  });

  let audioErr = null;
  let codecPrivate = null;
  const pendingAudioChunks = [];
  let aEncoder = null;
  try {
    aEncoder = new AudioEncoder({
      output: (chunk, meta) => {
        if (meta && meta.decoderConfig && meta.decoderConfig.description) {
          codecPrivate = meta.decoderConfig.description;
        }
        const buf = new Uint8Array(chunk.byteLength);
        chunk.copyTo(buf);
        pendingAudioChunks.push({ buf, timestamp: chunk.timestamp });
      },
      error: (err) => {
        audioErr = err;
      },
    });

    aEncoder.configure(audioCfg);

    // Feed 20ms (960 frames @ 48kHz) f32-planar AudioData packets
    const frameSize = 960;
    const totalSamples = track.left.length;
    for (let offset = 0; offset < totalSamples; offset += frameSize) {
      if (audioErr || aEncoder.state !== "configured") break;
      const count = Math.min(frameSize, totalSamples - offset);
      const planar = new Float32Array(count * 2);
      planar.set(track.left.subarray(offset, offset + count), 0);
      planar.set(track.right.subarray(offset, offset + count), count);

      const ad = new AudioData({
        format: "f32-planar",
        sampleRate: 48000,
        numberOfFrames: count,
        numberOfChannels: 2,
        timestamp: Math.round((offset * 1_000_000) / 48000),
        data: planar,
      });
      try {
        aEncoder.encode(ad);
      } finally {
        ad.close();
      }
    }

    if (!audioErr && aEncoder.state === "configured") {
      await aEncoder.flush();
    }
  } catch (err) {
    audioErr = err;
  } finally {
    if (aEncoder && aEncoder.state !== "closed") {
      try {
        aEncoder.close();
      } catch (_e) {}
    }
  }
  if (audioErr || pendingAudioChunks.length === 0) {
    return { encoded: false, mood: resolvedMood };
  }
  if (codecPrivate) {
    muxer.setAudioCodecPrivate(codecPrivate);
  }
  for (const item of pendingAudioChunks) {
    muxer.addAudioChunk(item.buf, item.timestamp);
  }
  return { encoded: true, mood: resolvedMood };
}

let offlineExportLock = false;

// WebCodecs Offline Frame-Exact Video + Generative Ambient Audio Renderer (4K UHD 3840x2160@60fps)
export async function renderOfflineWebCodecsVideo({
  durationSec = 6,
  fps = 60,
  width: targetWidth = null,
  height: targetHeight = null,
  bitrateMbps = 24,
  hdr = false,
  ssaa = 1,
  shutter = 0.5,
  prefix = "lagopus-offline",
  demoId = sharedAmbientAudio.demoId,
  includeAudio = true,
  audioMood = sharedAmbientAudio.mood,
  audioVolume = sharedAmbientAudio.volume,
  stepFn = null,
  onProgress = null,
} = {}) {
  if (typeof VideoEncoder === "undefined" || typeof VideoFrame === "undefined") {
    throw new Error("WebCodecs VideoEncoder is not supported in this browser");
  }
  if (offlineExportLock) {
    throw new Error("Another offline WebCodecs video export is already in progress");
  }
  const canvas = document.querySelector("canvas");
  if (!canvas) throw new Error("Canvas not found");

  offlineExportLock = true;
  try {
  const useResize =
    targetWidth &&
    targetHeight &&
    typeof window !== "undefined" &&
    typeof window.__lagopusSetExportSize === "function";

  const width = (useResize ? targetWidth : canvas.width) & ~1;
  const height = (useResize ? targetHeight : canvas.height) & ~1;
  const totalFrames = Math.max(1, Math.round(durationSec * fps));
  const dt = 1.0 / fps;
  const is8KPlus = width * height >= 7680 * 3840;
  const minCaptureMbps = is8KPlus ? 240 : hdr ? 95 : 44;
  const effectiveBitrateMbps = Math.max(bitrateMbps, minCaptureMbps);

  // Pick highest supported codec:
  // - For height > 4352 (e.g., 5888x5888 or 5952x5952 8K-class Stereo VR360 Over-Under), VP9 Level 6.2 caps height at 4352,
  //   so we automatically include AV1 Level 6.3 (av01.0.19M.08 / V_AV1) which supports up to 35,651,584 luma samples @ 60fps.
  const needsTall8K = height > 4352 || width > 8192;
  const codecCandidates = hdr
    ? [
        "vp09.02.62.10",
        "vp09.02.61.10",
        "vp09.02.60.10",
        "vp09.02.52.10",
        "vp09.02.51.10",
        "vp09.02.50.10",
        "vp09.02.41.10",
      ]
    : needsTall8K
      ? [
          "av01.0.19M.08",
          "av01.0.18M.08",
          "av01.0.17M.08",
          "vp09.00.62.08",
        ]
      : [
          "vp09.00.62.08",
          "vp09.00.61.08",
          "vp09.00.60.08",
          "vp09.00.52.08",
          "vp09.00.51.08",
          "vp09.00.50.08",
          "vp09.00.41.08",
          "vp09.00.31.08",
          "vp09.00.10.08",
          "av01.0.19M.08",
        ];
  let chosenCodec = null;
  const baseCfg = {
    width,
    height,
    bitrate: Math.round(effectiveBitrateMbps * 1_000_000),
    framerate: fps,
  };
  for (const codec of codecCandidates) {
    try {
      const support = await VideoEncoder.isConfigSupported({ ...baseCfg, codec });
      if (support && support.supported) {
        chosenCodec = codec;
        break;
      }
    } catch (_e) {}
  }
  if (!chosenCodec) {
    if (hdr) {
      throw new Error("10-bit VP9 Profile 2 (vp09.02.*.10) is not supported by this browser for HDR capture");
    }
    if (needsTall8K) {
      throw new Error(`No WebCodecs encoder (AV1 Level 6.3) supports ${width}x${height} @ ${fps}fps`);
    }
    chosenCodec = "vp09.00.51.08";
  }

  const webmCodecId = chosenCodec.startsWith("av01.") ? "V_AV1" : "V_VP9";
  const muxer = new MiniWebmMuxer({
    width,
    height,
    fps,
    codecId: webmCodecId,
    hdr: Boolean(hdr),
    audioSampleRate: 48000,
    audioChannels: 2,
  });

  // Synthesize & Opus-encode the slow generative ambient soundtrack first
  let audioResult = { encoded: false, mood: "mute" };
  if (includeAudio) {
    audioResult = await encodeOfflineOpusAudio(muxer, {
      durationSec,
      demoId,
      mood: audioMood,
      volume: audioVolume,
    });
  }

  let encodeError = null;
  let capturedAv1Config = false;
  const encoder = new VideoEncoder({
    output: (chunk, meta) => {
      const buf = new Uint8Array(chunk.byteLength);
      chunk.copyTo(buf);
      if (webmCodecId === "V_AV1" && !capturedAv1Config) {
        const desc = meta && meta.decoderConfig && meta.decoderConfig.description;
        if (desc && desc.byteLength >= 4) {
          muxer.setVideoCodecPrivate(
            desc instanceof Uint8Array
              ? desc
              : new Uint8Array(desc.buffer || desc, desc.byteOffset || 0, desc.byteLength)
          );
          capturedAv1Config = true;
        } else if (chunk.type === "key") {
          const seqObu = extractAv1SequenceHeaderObu(buf);
          if (seqObu) {
            muxer.setVideoCodecPrivate(buildAv1CodecPrivate({ hdr: Boolean(hdr), seqHeaderObu: seqObu }));
            capturedAv1Config = true;
          }
        }
      }
      muxer.addVideoChunk(buf, chunk.timestamp, chunk.type === "key");
    },
    error: (err) => {
      encodeError = err;
    },
  });

  encoder.configure({ ...baseCfg, codec: chosenCodec });

  const prevHdr =
    typeof window !== "undefined" && typeof window.__lagopusGetHdrMode === "function"
      ? window.__lagopusGetHdrMode()
      : false;
  const prevSsaa =
    typeof window !== "undefined" && typeof window.__lagopusGetSsaa === "function"
      ? window.__lagopusGetSsaa()
      : { samples: 1, shutter: 0.5 };

  if (typeof window !== "undefined" && typeof window.__lagopusSetHdrMode === "function") {
    window.__lagopusSetHdrMode(Boolean(hdr));
  }
  if (typeof window !== "undefined" && typeof window.__lagopusSetSsaa === "function") {
    window.__lagopusSetSsaa(ssaa, shutter);
  }
  if (useResize) {
    window.__lagopusSetExportSize(width, height);
  }
  try {
    if (typeof window !== "undefined" && typeof window.__lagopusWaitSceneReady === "function") {
      await window.__lagopusWaitSceneReady();
    }
    for (let i = 0; i < totalFrames; i++) {
      if (encodeError) throw encodeError;
      const timestampUs = Math.round((i * 1_000_000) / fps);
      const nextTimestampUs = Math.round(((i + 1) * 1_000_000) / fps);
      const exactDurationUs = nextTimestampUs - timestampUs;

      if (stepFn) stepFn(dt, i * dt);
      else if (typeof window !== "undefined" && window.__lagopusStepFrame) {
        window.__lagopusStepFrame(dt, i * dt);
      } else {
        paintLagopusTree();
      }

      // Snapshot `new VideoFrame(canvas)` synchronously in the same JS turn while WebGPU's
      // `context.getCurrentTexture()` IOSurface is still bound (before yielding to Blink's compositor!).
      let frame = null;
      if (
        hdr &&
        typeof window !== "undefined" &&
        typeof window.__lagopusCreateHdrVideoFrame === "function"
      ) {
        frame = await window.__lagopusCreateHdrVideoFrame(timestampUs, exactDurationUs);
      }
      if (!frame) {
        frame = new VideoFrame(canvas, {
          timestamp: timestampUs,
          duration: exactDurationUs,
        });
      }
      encoder.encode(frame, { keyFrame: i % (fps * 5) === 0 });
      frame.close();

      // Now wait for GPU execution + VideoEncoder dequeue + next animation-frame swapchain rotation
      // BEFORE Frame i+1 renders, without calling encoder.flush() mid-stream!
      if (typeof window !== "undefined" && typeof window.__lagopusWaitGpuIdle === "function") {
        await window.__lagopusWaitGpuIdle();
      }
      // Give macOS WindowServer a guaranteed 10ms GPU breathing slot after heavy 4K/8K frames so desktop UI never stutters
      if (width * height >= 3840 * 2160) {
        await new Promise((resolve) => setTimeout(resolve, 10));
      }
      while (encoder.encodeQueueSize > 1 && !encodeError && encoder.state === "configured") {
        await new Promise((resolve) => {
          let settled = false;
          const done = () => {
            if (!settled) {
              settled = true;
              resolve();
            }
          };
          encoder.addEventListener("dequeue", done, { once: true });
          setTimeout(done, 8);
        });
      }
      // Wait for next animation-frame swapchain rotation with a bounded fallback so hidden tabs never stall export
      await new Promise((resolve) => {
        if (typeof document !== "undefined" && document.hidden) {
          setTimeout(resolve, 0);
          return;
        }
        let settled = false;
        let rafId = 0;
        const timerId = setTimeout(() => {
          if (!settled) {
            settled = true;
            if (rafId && typeof cancelAnimationFrame === "function") cancelAnimationFrame(rafId);
            resolve();
          }
        }, 24);
        rafId = requestAnimationFrame(() => {
          if (!settled) {
            settled = true;
            clearTimeout(timerId);
            resolve();
          }
        });
      });
      if (onProgress) onProgress(i + 1, totalFrames);
    }

    await encoder.flush();
    if (encodeError) throw encodeError;
  } finally {
    if (encoder.state !== "closed") {
      try {
        encoder.close();
      } catch (_e) {}
    }
    if (typeof window !== "undefined" && typeof window.__lagopusSetHdrMode === "function") {
      window.__lagopusSetHdrMode(prevHdr);
    }
    if (typeof window !== "undefined" && typeof window.__lagopusSetSsaa === "function") {
      window.__lagopusSetSsaa(prevSsaa.samples, prevSsaa.shutter);
    }
    if (useResize) {
      window.__lagopusSetExportSize(null);
    }
  }

  const blobParts = muxer.finalizeParts();
  muxer.chunks = [];
  const blob = new Blob(blobParts, { type: "video/webm" });
  const filename = `${prefix}-${formatTimestamp()}.webm`;
  triggerDownload(blob, filename);
  return {
    filename,
    bytes: blob.size,
    frames: totalFrames,
    width,
    height,
    fps,
    codec: chosenCodec,
    hdr: Boolean(hdr),
    ssaa: Math.max(1, Math.round(Number(ssaa) || 1)),
    hasAudio: audioResult.encoded,
    audioMood: audioResult.mood,
  };
  } finally {
    offlineExportLock = false;
  }
}

// WebCodecs Offline VR180 Stereoscopic Side-by-Side (Half-Equirectangular ODS) Exporter
// Tuned for Apple Vision Pro M2: defaults to 90fps (matches 90Hz OLED) at 2048x2048/eye (4096x2048 SBS)
// or pass eyeSize: 2880 (5760x2880 @ 90fps) / eyeSize: 3840, fps: 60 (7680x3840 @ 60fps).
export async function renderOfflineVR180Video({
  durationSec = 8,
  fps = 90,
  eyeSize = 2048,
  ipd = 18.0,
  bitrateMbps = 44,
  hdr = false,
  ssaa = 1,
  shutter = 0.5,
  prefix = "lagopus-vr180",
  demoId = sharedAmbientAudio.demoId,
  includeAudio = true,
  audioMood = sharedAmbientAudio.mood,
  audioVolume = sharedAmbientAudio.volume,
  stepFn = null,
  onProgress = null,
} = {}) {
  const prevMode =
    typeof window !== "undefined" && typeof window.__lagopusGetVrMode === "function"
      ? window.__lagopusGetVrMode()
      : "off";
  if (typeof window !== "undefined" && typeof window.__lagopusSetVrMode === "function") {
    window.__lagopusSetVrMode("vr180", ipd);
  } else if (typeof window !== "undefined" && typeof window.__lagopusSetVr180Mode === "function") {
    window.__lagopusSetVr180Mode(true, ipd);
  }
  try {
    return await renderOfflineWebCodecsVideo({
      durationSec,
      fps,
      width: eyeSize * 2,
      height: eyeSize,
      bitrateMbps,
      hdr,
      ssaa,
      shutter,
      prefix: `${prefix}-${fps}fps`,
      demoId,
      includeAudio,
      audioMood,
      audioVolume,
      stepFn,
      onProgress,
    });
  } finally {
    if (typeof window !== "undefined" && typeof window.__lagopusSetVrMode === "function") {
      window.__lagopusSetVrMode(prevMode);
    } else if (typeof window !== "undefined" && typeof window.__lagopusSetVr180Mode === "function") {
      window.__lagopusSetVr180Mode(prevMode === "vr180");
    }
  }
}

// WebCodecs Offline VR360 Stereoscopic Over-Under (360° x 180° Full-Equirectangular ODS) Exporter
// Layout: Top Half = Left Eye (eyeWidth x eyeWidth/2), Bottom Half = Right Eye (eyeWidth x eyeWidth/2)
// Total frame is square (eyeWidth x eyeWidth), matching industry-standard 3D-360 Over-Under.
// Tuned for Apple Vision Pro M2: eyeWidth 4096 (4096x2048/eye) @ 60fps or 3840 (3840x1920/eye) @ 90fps.
export async function renderOfflineVR360Video({
  durationSec = 8,
  fps = 60,
  eyeWidth = 2048,
  ipd = 18.0,
  bitrateMbps = 44,
  hdr = false,
  ssaa = 1,
  shutter = 0.5,
  prefix = "lagopus-vr360",
  demoId = sharedAmbientAudio.demoId,
  includeAudio = true,
  audioMood = sharedAmbientAudio.mood,
  audioVolume = sharedAmbientAudio.volume,
  stepFn = null,
  onProgress = null,
} = {}) {
  const prevMode =
    typeof window !== "undefined" && typeof window.__lagopusGetVrMode === "function"
      ? window.__lagopusGetVrMode()
      : "off";
  if (typeof window !== "undefined" && typeof window.__lagopusSetVrMode === "function") {
    window.__lagopusSetVrMode("vr360", ipd);
  }
  try {
    return await renderOfflineWebCodecsVideo({
      durationSec,
      fps,
      width: eyeWidth,
      height: eyeWidth, // Over-Under: 2 stacked 2:1 equirectangular eyes -> W x (W/2 + W/2) = W x W
      bitrateMbps,
      hdr,
      ssaa,
      shutter,
      prefix: `${prefix}-${fps}fps`,
      demoId,
      includeAudio,
      audioMood,
      audioVolume,
      stepFn,
      onProgress,
    });
  } finally {
    if (typeof window !== "undefined" && typeof window.__lagopusSetVrMode === "function") {
      window.__lagopusSetVrMode(prevMode);
    }
  }
}

// WebCodecs Offline Apple Spatial Video (Rectilinear Perspective Stereo Window, SBS) Exporter
// Renders Left/Right rectilinear perspective views side-by-side (eyeW*2 x eyeH) for native visionOS Spatial Video MV-HEVC.
export async function renderOfflineSpatialVideo({
  durationSec = 8,
  fps = 60,
  eyeW = 1920,
  eyeH = 1080,
  ipd = 18.0,
  bitrateMbps = 36,
  hdr = false,
  ssaa = 1,
  shutter = 0.5,
  prefix = "lagopus-spatial",
  demoId = sharedAmbientAudio.demoId,
  includeAudio = true,
  audioMood = sharedAmbientAudio.mood,
  audioVolume = sharedAmbientAudio.volume,
  stepFn = null,
  onProgress = null,
} = {}) {
  const prevMode =
    typeof window !== "undefined" && typeof window.__lagopusGetVrMode === "function"
      ? window.__lagopusGetVrMode()
      : "off";
  if (typeof window !== "undefined" && typeof window.__lagopusSetVrMode === "function") {
    window.__lagopusSetVrMode("spatial", ipd);
  }
  try {
    return await renderOfflineWebCodecsVideo({
      durationSec,
      fps,
      width: eyeW * 2,
      height: eyeH,
      bitrateMbps,
      hdr,
      ssaa,
      shutter,
      prefix: `${prefix}-${fps}fps`,
      demoId,
      includeAudio,
      audioMood,
      audioVolume,
      stepFn,
      onProgress,
    });
  } finally {
    if (typeof window !== "undefined" && typeof window.__lagopusSetVrMode === "function") {
      window.__lagopusSetVrMode(prevMode);
    }
  }
}

if (typeof window !== "undefined") {
  window.__lagopusRecorder = {
    start: startCanvasRecording,
    stop: stopCanvasRecording,
    snapshot: captureCanvasPng,
    exportAmbientWav,
    captureDeterministicFrames,
    renderOfflineWebCodecsVideo,
    renderOfflineVR180Video,
    renderOfflineVR360Video,
    renderOfflineSpatialVideo,
    isRecording,
    getFormat: pickSupportedVideoFormat,
    ambientAudio: sharedAmbientAudio,
  };
}
