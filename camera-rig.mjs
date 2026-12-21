// Lagopus Camera Rig — Keyframe Bookmarks & Smooth Catmull-Rom Spline Autopilot
// Drives pure Calcit lagopus.core.perspective camera atoms without interfering with manual Gamepad/Touch control.

import {
  get_viewer_position_js as getViewerPosition,
  set_viewer_position_js_$x_ as setViewerPosition,
  get_viewer_forward_js as getViewerForward,
  set_viewer_forward_js_$x_ as setViewerForward,
  get_viewer_upward_js as getViewerUpward,
  set_viewer_upward_js_$x_ as setViewerUpward,
  get_viewer_scale as getViewerScale,
  set_viewer_scale_$x_ as setViewerScale,
  move_viewer_by_$x_ as moveViewerBy,
  rotate_glance_by_$x_ as rotateGlanceBy,
  spin_glance_by_$x_ as spinGlanceBy,
  change_scale_by_$x_ as changeScaleBy,
} from "./js-out/lagopus.core.perspective.mjs";
import { threshold } from "./js-out/lagopus.core.state.mjs";
import { paint_lagopus_tree_$x_ as paintLagopusTree } from "./js-out/lagopus.core.gpu.mjs";

let keyframes = [];
let autopilotEnabled = false;
let autopilotPhase = 0;
let autopilotSpeed = 0.08;
let autopilotMode = "manual"; // "manual" | "forward-glide"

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
  const pos = getViewerPosition().slice();
  const fwd = getViewerForward().slice();
  const up = getViewerUpward().slice();
  const scale = getViewerScale();
  const target = [pos[0] + fwd[0] * 600, pos[1] + fwd[1] * 600, pos[2] + fwd[2] * 600];
  keyframes.push({ pos, fwd, target, up, scale });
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
    autopilotMode = "manual";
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
 * 10-keyframe ultra-calm, level-horizon flight path deep INTO the colossal Lorenz Attractor
 * (LORENZ_SCALE = 58 -> ~2,600-unit wingspan, making the viewer feel genuinely tiny inside).
 * Wide-radius gentle turns (~118s/loop) so heading rotates imperceptibly slowly while steadily gliding forward.
 */
export function startLorenzFlythrough() {
  keyframes = [
    // 1. Immersive front-left approach framing the towering left wing arches at balanced cathedral distance
    { pos: [-440, 50, 1180], target: [-240, 70, -80], up: [0, 1, 0], scale: 1.0 },
    // 2. Gliding smoothly along the inner left vortex corridor without colliding into the core
    { pos: [-680, 140, 680], target: [-180, 80, -320], up: [-0.012, 0.9999, 0], scale: 1.0 },
    // 3. Drifting through the broad central saddle gallery with comfortable clearance on both flanks
    { pos: [-180, 110, 260], target: [320, 70, -360], up: [0.010, 0.9999, 0], scale: 1.0 },
    // 4. Sweeping smoothly beside the colossal right-wing spiral arches
    { pos: [480, 140, -120], target: [420, 60, -680], up: [0.014, 0.9999, 0], scale: 1.0 },
    // 5. Emerging gracefully around the outer right flank while keeping the wing grand in frame
    { pos: [920, 180, -640], target: [220, 70, -280], up: [0.012, 0.9999, 0], scale: 1.0 },
    // 6. Calm sweeping curve behind the structure at balanced vista distance (never drifting too far away)
    { pos: [640, 210, -1140], target: [-80, 60, -40], up: [0.008, 0.9999, 0], scale: 1.0 },
    // 7. Rear cathedral vista showcasing both luminous wings filling the viewport
    { pos: [-220, 190, -1180], target: [40, 60, 140], up: [0, 1, 0], scale: 1.0 },
    // 8. Gently curving back along the upper-left canyon arches
    { pos: [-880, 160, -760], target: [-240, 70, 280], up: [-0.012, 0.9999, 0], scale: 1.0 },
    // 9. Cruising calmly along the towering outer-left arches on the return leg
    { pos: [-900, 90, 220], target: [-120, 50, 520], up: [-0.010, 0.9999, 0], scale: 1.0 },
    // 10. Settling smoothly back onto the front approach corridor
    { pos: [-660, 45, 920], target: [-240, 65, 80], up: [-0.006, 0.9999, 0], scale: 1.0 },
  ];
  autopilotMode = "forward-glide";
  autopilotPhase = 0;
  autopilotSpeed = 0.055; // 10 keyframes / 0.055 ~= 182s per full colossal tour — ultra-calm, steady drift
  autopilotEnabled = true;
  tickCameraAutopilot(0);
  return true;
}

export function getCameraState() {
  return {
    pos: getViewerPosition().slice(),
    fwd: getViewerForward().slice(),
    up: getViewerUpward().slice(),
    scale: getViewerScale(),
  };
}

export function applyCameraState(state) {
  if (!state) return;
  if (Array.isArray(state.pos) && state.pos.length === 3) setViewerPosition(state.pos.slice());
  if (Array.isArray(state.fwd) && state.fwd.length === 3) setViewerForward(vNorm(state.fwd));
  if (Array.isArray(state.up) && state.up.length === 3) setViewerUpward(vNorm(state.up));
  if (typeof state.scale === "number" && state.scale > 0.05) setViewerScale(state.scale);
}

/** Sample Catmull-Rom position at an arbitrary wrapped phase */
function sampleSplinePos(phase) {
  const n = keyframes.length;
  const wrapped = ((phase % n) + n) % n;
  const i1 = Math.floor(wrapped) % n;
  const t = wrapped - Math.floor(wrapped);
  const i0 = (i1 - 1 + n) % n;
  const i2 = (i1 + 1) % n;
  const i3 = (i1 + 2) % n;
  return catmullRomVec3(keyframes[i0].pos, keyframes[i1].pos, keyframes[i2].pos, keyframes[i3].pos, t);
}

function keyframeTarget(k) {
  if (k.target) return k.target;
  const f = k.fwd || [0, 0, -1];
  return [k.pos[0] + f[0] * 600, k.pos[1] + f[1] * 600, k.pos[2] + f[2] * 600];
}

function keyframeFwd(k) {
  if (k.fwd) return k.fwd;
  if (k.target) {
    return vNorm([k.target[0] - k.pos[0], k.target[1] - k.pos[1], k.target[2] - k.pos[2]]);
  }
  return [0, 0, -1];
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

  let fwd;
  if (autopilotMode === "forward-glide") {
    // Blend natural forward flight tangent (55%) with gentle gaze toward upcoming glowing attractor core (45%)
    // so the camera glides forward smoothly and turns naturally without dizzying swings
    const aheadPos = sampleSplinePos(autopilotPhase + 0.06);
    const tangent = vNorm([aheadPos[0] - pos[0], aheadPos[1] - pos[1], aheadPos[2] - pos[2]]);
    const target = catmullRomVec3(
      keyframeTarget(k0),
      keyframeTarget(k1),
      keyframeTarget(k2),
      keyframeTarget(k3),
      t
    );
    const toTarget = vNorm([target[0] - pos[0], target[1] - pos[1], target[2] - pos[2]]);
    fwd = vNorm([
      tangent[0] * 0.55 + toTarget[0] * 0.45,
      tangent[1] * 0.55 + toTarget[1] * 0.45,
      tangent[2] * 0.55 + toTarget[2] * 0.45,
    ]);
  } else {
    fwd = vNorm(catmullRomVec3(keyframeFwd(k0), keyframeFwd(k1), keyframeFwd(k2), keyframeFwd(k3), t));
  }

  const rawUp = vNorm(catmullRomVec3(k0.up, k1.up, k2.up, k3.up, t));
  // Re-orthogonalize upward vector against forward, keeping horizon steady
  const right = vNorm(vCross(fwd, rawUp));
  const up = vNorm(vCross(right, fwd));
  const scale = Math.max(0.2, catmullRom(k0.scale, k1.scale, k2.scale, k3.scale, t));

  setViewerPosition(pos);
  setViewerForward(fwd);
  setViewerUpward(up);
  setViewerScale(scale);
}

/**
 * Focus-aware Gamepad 3D camera controller (pure Calcit perspective engine).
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
  const scale = getViewerScale();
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
