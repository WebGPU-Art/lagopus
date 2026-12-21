// Browser-Direct WebGPU Canvas Video Recorder & PNG Snapshot Utility (Zero Dependencies)
// Uses native MediaRecorder + canvas.captureStream() with MP4 (H.264) / WebM (VP9) auto-selection.

import { paint_lagopus_tree_$x_ as paintLagopusTree } from "./js-out/lagopus.core.gpu.mjs";
import { MiniWebmMuxer } from "./webm-muxer.mjs";

const PREFERRED_MIME_TYPES = [
  { mime: "video/mp4;codecs=avc1.640028", ext: "mp4", label: "MP4 (H.264)" },
  { mime: "video/mp4;codecs=avc1", ext: "mp4", label: "MP4 (H.264)" },
  { mime: "video/mp4", ext: "mp4", label: "MP4" },
  { mime: "video/webm;codecs=vp9", ext: "webm", label: "WebM (VP9)" },
  { mime: "video/webm;codecs=vp8", ext: "webm", label: "WebM (VP8)" },
  { mime: "video/webm", ext: "webm", label: "WebM" },
];

export function pickSupportedVideoFormat() {
  if (typeof MediaRecorder === "undefined") {
    return null;
  }
  for (const item of PREFERRED_MIME_TYPES) {
    if (MediaRecorder.isTypeSupported(item.mime)) {
      return item;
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
  onTick = null,
  onStop = null,
} = {}) {
  if (isRecording()) return false;
  if (!canvas || typeof canvas.captureStream !== "function") {
    throw new Error("Canvas captureStream() is not supported in this browser.");
  }

  const fmt = pickSupportedVideoFormat();
  if (!fmt) {
    throw new Error("MediaRecorder is not supported in this browser.");
  }

  const sessionChunks = [];
  const sessionStream = canvas.captureStream(fps);
  const sessionFmt = fmt;
  const sessionPrefix = prefix;

  const options = {
    videoBitsPerSecond: Math.round(bitrateMbps * 1_000_000),
  };
  if (sessionFmt.mime) {
    options.mimeType = sessionFmt.mime;
  }

  const sessionRecorder = new MediaRecorder(sessionStream, options);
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
    sessionStream.getTracks().forEach((t) => t.stop());
    const blob = new Blob(sessionChunks, {
      type: sessionFmt.mime || "video/webm",
    });
    const filename = `${sessionPrefix}-${formatTimestamp()}.${sessionFmt.ext}`;
    if (blob.size > 0) {
      triggerDownload(blob, filename);
    }
    if (recorder === sessionRecorder) {
      recorder = null;
    }
    recordingBusy = false;
    if (onStop) onStop(filename, blob.size);
  };

  recordingStartMs = performance.now();
  sessionRecorder.start(250);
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
  // Paint synchronously right before toBlob so the WebGPU swapchain frame is populated
  paintLagopusTree();
  canvas.toBlob((blob) => {
    if (!blob) return;
    triggerDownload(blob, `${prefix}-${formatTimestamp()}.png`);
  }, "image/png");
}

// Expose global automation hook for headless scripts or console usage
// Also supports deterministic fixed-dt stepping for zero-drop offline frame capture!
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

// WebCodecs Offline Frame-Exact Video Renderer (Supports Native 4K UHD 3840x2160, Zero Dropped Frames!)
export async function renderOfflineWebCodecsVideo({
  durationSec = 6,
  fps = 60,
  width: targetWidth = null,
  height: targetHeight = null,
  bitrateMbps = 24,
  prefix = "lagopus-offline",
  stepFn = null,
  onProgress = null,
} = {}) {
  if (typeof VideoEncoder === "undefined" || typeof VideoFrame === "undefined") {
    throw new Error("WebCodecs VideoEncoder is not supported in this browser");
  }
  const canvas = document.querySelector("canvas");
  if (!canvas) throw new Error("Canvas not found");

  const useResize =
    targetWidth &&
    targetHeight &&
    typeof window !== "undefined" &&
    typeof window.__lagopusSetExportSize === "function";

  const width = (useResize ? targetWidth : canvas.width) & ~1;
  const height = (useResize ? targetHeight : canvas.height) & ~1;
  const totalFrames = Math.max(1, Math.round(durationSec * fps));
  const frameDurationUs = Math.round(1_000_000 / fps);
  const dt = 1.0 / fps;

  // Pick highest supported VP9 level for requested resolution (Level 5.1 supports 4K 3840x2160@60fps)
  const vp9Candidates = ["vp09.00.51.08", "vp09.00.50.08", "vp09.00.41.08", "vp09.00.31.08", "vp09.00.10.08"];
  let chosenCodec = "vp09.00.51.08";
  const baseCfg = {
    width,
    height,
    bitrate: Math.round(bitrateMbps * 1_000_000),
    framerate: fps,
  };
  for (const codec of vp9Candidates) {
    try {
      const support = await VideoEncoder.isConfigSupported({ ...baseCfg, codec });
      if (support && support.supported) {
        chosenCodec = codec;
        break;
      }
    } catch (_e) {}
  }

  const muxer = new MiniWebmMuxer({ width, height, fps, codecId: "V_VP9" });

  let encodeError = null;
  const encoder = new VideoEncoder({
    output: (chunk) => {
      const buf = new Uint8Array(chunk.byteLength);
      chunk.copyTo(buf);
      muxer.addVideoChunk(buf, chunk.timestamp, chunk.type === "key");
    },
    error: (err) => {
      encodeError = err;
    },
  });

  encoder.configure({ ...baseCfg, codec: chosenCodec });

  if (useResize) {
    window.__lagopusSetExportSize(width, height);
  }
  try {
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

      // MUST capture VideoFrame synchronously in the same JS turn before microtask/compositor clears swapchain!
      const frame = new VideoFrame(canvas, {
        timestamp: timestampUs,
        duration: exactDurationUs,
      });
      encoder.encode(frame, { keyFrame: i % fps === 0 });
      frame.close();

      // Now pace GPU queue & encoder queue cleanly before rendering the next 4K frame
      if (typeof window !== "undefined" && typeof window.__lagopusWaitGpuIdle === "function") {
        await window.__lagopusWaitGpuIdle();
      }
      if (encoder.encodeQueueSize > 3) {
        await encoder.flush();
      }
      if (onProgress) onProgress(i + 1, totalFrames);
    }

    await encoder.flush();
    encoder.close();
    if (encodeError) throw encodeError;
  } finally {
    if (useResize) {
      window.__lagopusSetExportSize(null);
    }
  }

  const webmBytes = muxer.finalize();
  const blob = new Blob([webmBytes], { type: "video/webm" });
  const filename = `${prefix}-${formatTimestamp()}.webm`;
  triggerDownload(blob, filename);
  return { filename, bytes: blob.size, frames: totalFrames, width, height, fps };
}

if (typeof window !== "undefined") {
  window.__lagopusRecorder = {
    start: startCanvasRecording,
    stop: stopCanvasRecording,
    snapshot: captureCanvasPng,
    captureDeterministicFrames,
    renderOfflineWebCodecsVideo,
    isRecording,
    getFormat: pickSupportedVideoFormat,
  };
}
