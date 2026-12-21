// Lagopus Camera Rig — Keyframe Bookmarks & Smooth Catmull-Rom Spline Autopilot
// Drives @triadica/lagopus camera atoms without interfering with manual Gamepad/Touch control.

import {
  atomViewerPosition,
  atomViewerForward,
  atomViewerUpward,
  atomViewerScale,
  moveViewerBy,
  rotateGlanceBy,
  spinGlanceBy,
  changeScaleBy,
} from "@triadica/lagopus/lib/perspective.mjs";
import { threshold } from "@triadica/lagopus/lib/config.mjs";
import { paintLagopusTree } from "@triadica/lagopus/lib/paint.mjs";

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

/**
 * 6-keyframe cinematic multi-angle fly-through around & right through the Lorenz Attractor:
 * Front establishing -> Close saddle dive -> High top-down figure-8 -> Rear-right swoop -> Low underbelly -> Side profile
 */
export function startLorenzFlythrough() {
  const lookAtCenter = (pos, target = [0, 0, 0]) =>
    vNorm([target[0] - pos[0], target[1] - pos[1], target[2] - pos[2]]);

  keyframes = [
    // 1. Wide front butterfly establishing view
    { pos: [0, 30, 440], fwd: lookAtCenter([0, 30, 440]), up: [0, 1, 0], scale: 1.05 },
    // 2. Swoop right through the glowing saddle between the twin wings!
    { pos: [45, 18, 125], fwd: lookAtCenter([45, 18, 125], [-30, 15, -80]), up: [0.12, 0.99, 0], scale: 1.18 },
    // 3. Climb high above for a sweeping top-down figure-8 overview
    { pos: [210, 330, -190], fwd: lookAtCenter([210, 330, -190]), up: [0, 0.35, 0.94], scale: 1.0 },
    // 4. Sweeping rear-side view of both glowing vortices
    { pos: [-290, 95, -310], fwd: lookAtCenter([-290, 95, -310]), up: [-0.1, 0.99, 0], scale: 1.06 },
    // 5. Dive underneath looking upward through the luminous butterfly wings
    { pos: [-160, -245, 140], fwd: lookAtCenter([-160, -245, 140]), up: [0, 0.5, -0.86], scale: 1.08 },
    // 6. Side profile banking smoothly back toward front
    { pos: [380, -40, 210], fwd: lookAtCenter([380, -40, 210]), up: [0.08, 0.99, 0], scale: 1.04 },
  ];
  autopilotPhase = 0;
  autopilotSpeed = 1.0; // 6 keyframes / 1.0 = exact 6.0-second seamless full-angle tour!
  autopilotEnabled = true;
  tickCameraAutopilot(0);
  return true;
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

/**
 * Focus-aware Gamepad 3D camera controller (replaces un-gated @triadica/lagopus loadGamepadControl).
 * Only moves the 3D camera when the Canvas Floating Menu is CLOSED, preventing dual-input conflicts.
 */
export function pollCameraGamepad(isMenuOpen) {
  if (isMenuOpen) return;
  if (typeof navigator === "undefined" || !navigator.getGamepads) return;
  const pads = navigator.getGamepads();
  let pad = null;
  for (let i = 0; i < pads.length; i++) {
    if (pads[i] && pads[i].connected) {
      pad = pads[i];
      break;
    }
  }
  if (!pad) return;

  let moved = false;
  const dead = (x) => {
    if (Math.abs(x || 0) > threshold) {
      moved = true;
      return x;
    }
    return 0;
  };
  const btn = (idx) => (pad.buttons[idx] ? pad.buttons[idx].value : 0);
  const scale = atomViewerScale.deref();
  const speedy = btn(4) > 0.5 || btn(5) > 0.5 ? 8 : 1;
  const faster = speedy > 4 ? 4 : 1;
  const ss = speedy / scale;

  const leftX = pad.axes[0] || 0;
  const leftY = pad.axes[1] || 0;
  const rightX = pad.axes[2] || 0;
  const rightY = pad.axes[3] || 0;

  moveViewerBy(dead(rightX) * 10 * ss, -dead(rightY) * 10 * ss, dead(leftY) * 10 * ss);
  rotateGlanceBy(-0.1 * faster * dead(leftX), 0.05 * faster * dead(btn(12) - btn(13)));
  spinGlanceBy(0.1 * faster * dead(btn(15) - btn(14)));

  if (btn(6) > 0.5) {
    moved = true;
    changeScaleBy(0.01 * speedy);
  }
  if (btn(7) > 0.5) {
    moved = true;
    changeScaleBy(-0.01 * speedy);
  }
  if (moved) {
    autopilotEnabled = false;
    paintLagopusTree();
  }
}
