// Browser-Direct WebGPU Canvas Video Recorder & PNG Snapshot Utility (Zero Dependencies)
// Uses native MediaRecorder + canvas.captureStream() with MP4 (H.264) / WebM (VP9) auto-selection.

import { paintLagopusTree } from "@triadica/lagopus/lib/paint.mjs";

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

if (typeof window !== "undefined") {
  window.__lagopusRecorder = {
    start: startCanvasRecording,
    stop: stopCanvasRecording,
    snapshot: captureCanvasPng,
    captureDeterministicFrames,
    isRecording,
    getFormat: pickSupportedVideoFormat,
  };
}
