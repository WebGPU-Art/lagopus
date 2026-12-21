// Browser-Direct WebGPU Canvas Video Recorder & PNG Snapshot Utility (Zero Dependencies)
// Uses native MediaRecorder + canvas.captureStream() with MP4 (H.264) / WebM (VP9) auto-selection.

import { paintLagopusTree } from "@triadica/lagopus/lib/paint.mjs";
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
let recordedChunks = [];
let activeStream = null;
let recordingStartMs = 0;
let timerInterval = null;
let currentFormat = null;
let currentPrefix = "lagopus";

export function isRecording() {
  return recorder !== null && recorder.state === "recording";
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

  currentFormat = fmt;
  currentPrefix = prefix;
  recordedChunks = [];
  activeStream = canvas.captureStream(fps);

  const options = {
    videoBitsPerSecond: Math.round(bitrateMbps * 1_000_000),
  };
  if (fmt.mime) {
    options.mimeType = fmt.mime;
  }

  recorder = new MediaRecorder(activeStream, options);
  recorder.ondataavailable = (ev) => {
    if (ev.data && ev.data.size > 0) {
      recordedChunks.push(ev.data);
    }
  };
  recorder.onstop = () => {
    if (timerInterval) {
      clearInterval(timerInterval);
      timerInterval = null;
    }
    if (activeStream) {
      activeStream.getTracks().forEach((t) => t.stop());
      activeStream = null;
    }
    const blob = new Blob(recordedChunks, {
      type: currentFormat.mime || "video/webm",
    });
    const filename = `${currentPrefix}-${formatTimestamp()}.${currentFormat.ext}`;
    if (blob.size > 0) {
      triggerDownload(blob, filename);
    }
    recorder = null;
    if (onStop) onStop(filename, blob.size);
  };

  recordingStartMs = performance.now();
  recorder.start(250);
  if (onTick) {
    onTick(0);
    timerInterval = setInterval(() => {
      onTick(Math.floor((performance.now() - recordingStartMs) / 1000));
    }, 250);
  }
  return true;
}

export function stopCanvasRecording() {
  if (!isRecording()) return false;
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
  for (let i = 0; i < frameCount; i++) {
    if (stepFn) stepFn(dt, i * dt);
    else paintLagopusTree();
    await new Promise((resolve) => {
      canvas.toBlob((blob) => {
        if (blob) blobs.push(blob);
        resolve();
      }, "image/png");
    });
    if (onProgress) onProgress(i + 1, frameCount);
  }
  return { prefix, fps, blobs };
}

// WebCodecs Offline Frame-Exact 60fps Video Renderer (Zero Dropped Frames!)
export async function renderOfflineWebCodecsVideo({
  durationSec = 3,
  fps = 60,
  bitrateMbps = 18,
  prefix = "lagopus-offline",
  stepFn = null,
  onProgress = null,
} = {}) {
  if (typeof VideoEncoder === "undefined" || typeof VideoFrame === "undefined") {
    throw new Error("WebCodecs VideoEncoder is not supported in this browser");
  }
  const canvas = document.querySelector("canvas");
  if (!canvas) throw new Error("Canvas not found");

  // Ensure even dimensions for VP9 encoding
  const width = canvas.width & ~1;
  const height = canvas.height & ~1;
  const totalFrames = Math.max(1, Math.round(durationSec * fps));
  const frameDurationUs = Math.round(1_000_000 / fps);
  const dt = 1.0 / fps;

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

  encoder.configure({
    codec: "vp09.00.10.08",
    width,
    height,
    bitrate: Math.round(bitrateMbps * 1_000_000),
    framerate: fps,
  });

  for (let i = 0; i < totalFrames; i++) {
    if (encodeError) throw encodeError;
    if (stepFn) stepFn(dt, i * dt);
    else if (typeof window !== "undefined" && window.__lagopusStepFrame) {
      window.__lagopusStepFrame(dt, i * dt);
    } else {
      paintLagopusTree();
    }

    const frame = new VideoFrame(canvas, {
      timestamp: i * frameDurationUs,
      duration: frameDurationUs,
    });
    encoder.encode(frame, { keyFrame: i % fps === 0 });
    frame.close();

    // Yield periodically so UI progress updates smoothly and encoder queue drains
    if (encoder.encodeQueueSize > 8) {
      await encoder.flush();
    } else if (i % 4 === 0) {
      await new Promise((r) => setTimeout(r, 0));
    }
    if (onProgress) onProgress(i + 1, totalFrames);
  }

  await encoder.flush();
  encoder.close();
  if (encodeError) throw encodeError;

  const webmBytes = muxer.finalize();
  const blob = new Blob([webmBytes], { type: "video/webm" });
  const filename = `${prefix}-${formatTimestamp()}.webm`;
  triggerDownload(blob, filename);
  return { filename, bytes: blob.size, frames: totalFrames };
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
