// Lagopus Camera Rig — Keyframe Bookmarks & Smooth Catmull-Rom Spline Autopilot
// Drives @triadica/lagopus camera atoms without interfering with manual Gamepad/Touch control.

import {
  atomViewerPosition,
  atomViewerForward,
  atomViewerUpward,
  atomViewerScale,
} from "@triadica/lagopus/lib/perspective.mjs";

let keyframes = [];
let autopilotEnabled = false;
let autopilotPhase = 0;
let autopilotSpeed = 0.08;

function vNorm(v) {
  const l = Math.hypot(v[0], v[1], v[2]) || 1;
  return [v[0] / l, v[1] / l, v[2] / l];
}

function vCross(a, b) {
  return [
    a[1] * b[2] - a[2] * b[1],
    a[2] * b[0] - a[0] * b[2],
    a[0] * b[1] - a[1] * b[0],
  ];
}

function catmullRom(p0, p1, p2, p3, t) {
  const t2 = t * t;
  const t3 = t2 * t;
  return (
    0.5 *
    (2 * p1 +
      (-p0 + p2) * t +
      (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 +
      (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
  );
}

function catmullRomVec3(a, b, c, d, t) {
  return [
    catmullRom(a[0], b[0], c[0], d[0], t),
    catmullRom(a[1], b[1], c[1], d[1], t),
    catmullRom(a[2], b[2], c[2], d[2], t),
  ];
}

export function captureCameraBookmark() {
  const pos = atomViewerPosition.deref().slice();
  const fwd = atomViewerForward.deref().slice();
  const up = atomViewerUpward.deref().slice();
  const scale = atomViewerScale.deref();
  keyframes.push({ pos, fwd, up, scale });
  return keyframes.length;
}

export function clearCameraBookmarks() {
  keyframes = [];
  autopilotEnabled = false;
}

export function getCameraBookmarkCount() {
  return keyframes.length;
}

export function isAutopilotEnabled() {
  return autopilotEnabled;
}

export function setAutopilotEnabled(enabled) {
  autopilotEnabled = Boolean(enabled);
  if (autopilotEnabled && keyframes.length < 2) {
    // Generate a graceful 4-point cinematic orbital loop if user hasn't bookmarked yet
    const r = 560;
    keyframes = [
      { pos: [0, 80, r], fwd: vNorm([0, -80, -r]), up: [0, 1, 0], scale: 1.0 },
      { pos: [r * 0.85, 160, r * 0.35], fwd: vNorm([-r * 0.85, -160, -r * 0.35]), up: [0, 1, 0], scale: 1.05 },
      { pos: [-r * 0.7, -90, r * 0.65], fwd: vNorm([r * 0.7, 90, -r * 0.65]), up: [0, 1, 0], scale: 0.95 },
      { pos: [-r * 0.5, 190, -r * 0.75], fwd: vNorm([r * 0.5, -190, r * 0.75]), up: [0, 1, 0], scale: 1.08 },
    ];
  }
  return autopilotEnabled;
}

export function getCameraState() {
  return {
    pos: atomViewerPosition.deref().slice(),
    fwd: atomViewerForward.deref().slice(),
    up: atomViewerUpward.deref().slice(),
    scale: atomViewerScale.deref(),
  };
}

export function applyCameraState(state) {
  if (!state) return;
  if (Array.isArray(state.pos) && state.pos.length === 3) atomViewerPosition.reset(state.pos.slice());
  if (Array.isArray(state.fwd) && state.fwd.length === 3) atomViewerForward.reset(vNorm(state.fwd));
  if (Array.isArray(state.up) && state.up.length === 3) atomViewerUpward.reset(vNorm(state.up));
  if (typeof state.scale === "number" && state.scale > 0.05) atomViewerScale.reset(state.scale);
}

/** Advance Catmull-Rom spline camera by dtSec when autopilot is active */
export function tickCameraAutopilot(dtSec) {
  if (!autopilotEnabled || keyframes.length < 2) return;
  const n = keyframes.length;
  autopilotPhase = (autopilotPhase + dtSec * autopilotSpeed) % n;
  const i1 = Math.floor(autopilotPhase) % n;
  const t = autopilotPhase - Math.floor(autopilotPhase);
  const i0 = (i1 - 1 + n) % n;
  const i2 = (i1 + 1) % n;
  const i3 = (i1 + 2) % n;

  const k0 = keyframes[i0], k1 = keyframes[i1], k2 = keyframes[i2], k3 = keyframes[i3];
  const pos = catmullRomVec3(k0.pos, k1.pos, k2.pos, k3.pos, t);
  const fwd = vNorm(catmullRomVec3(k0.fwd, k1.fwd, k2.fwd, k3.fwd, t));
  const rawUp = vNorm(catmullRomVec3(k0.up, k1.up, k2.up, k3.up, t));
  // Re-orthogonalize upward vector against forward
  const right = vNorm(vCross(fwd, rawUp));
  const up = vNorm(vCross(right, fwd));
  const scale = Math.max(0.2, catmullRom(k0.scale, k1.scale, k2.scale, k3.scale, t));

  atomViewerPosition.reset(pos);
  atomViewerForward.reset(fwd);
  atomViewerUpward.reset(up);
  atomViewerScale.reset(scale);
}
