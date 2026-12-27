// Standalone WebGL2 + WebXR 90Hz 6DoF Spatial Rubik's Cube & Vector Card Player
// Designed for Apple Vision Pro Safari (`immersive-ar` Passthrough & `immersive-vr` Studio Dome)
// and Desktop Browser preview. Completely decoupled from the WebGPU `optics-host.mjs` pipeline;
// driven from the `:webxr` entry in `calcit.cirru` (`lagopus.webxr.main`).

import { computeCardTokenUvRect, decodeLgpaRle, renderSceneCardCanvas } from "./scene-cards.mjs";

// ============================================================================
// 1. Quaternion, Matrix4 & Smooth Interpolation Utilities
// ============================================================================
export function smootherstep01(x) {
  const t = Math.max(0, Math.min(1, x));
  return t * t * t * (t * (t * 6 - 15) + 10);
}

export function quatAxisAngle(ax, ay, az, angle) {
  const len = Math.hypot(ax, ay, az) || 1;
  const ha = angle * 0.5;
  const s = Math.sin(ha) / len;
  return [ax * s, ay * s, az * s, Math.cos(ha)];
}

export function quatNormalize(q) {
  const n = Math.hypot(q[0], q[1], q[2], q[3]) || 1;
  return [q[0] / n, q[1] / n, q[2] / n, q[3] / n];
}

export function quatMul(a, b) {
  return [
    a[3] * b[0] + b[3] * a[0] + (a[1] * b[2] - a[2] * b[1]),
    a[3] * b[1] + b[3] * a[1] + (a[2] * b[0] - a[0] * b[2]),
    a[3] * b[2] + b[3] * a[2] + (a[0] * b[1] - a[1] * b[0]),
    a[3] * b[3] - (a[0] * b[0] + a[1] * b[1] + a[2] * b[2]),
  ];
}

export function quatRotVec3(q, v) {
  const qx = q[0], qy = q[1], qz = q[2], qw = q[3];
  const vx = v[0], vy = v[1], vz = v[2];
  const tx = 2 * (qy * vz - qz * vy);
  const ty = 2 * (qz * vx - qx * vz);
  const tz = 2 * (qx * vy - qy * vx);
  return [
    vx + qw * tx + (qy * tz - qz * ty),
    vy + qw * ty + (qz * tx - qx * tz),
    vz + qw * tz + (qx * ty - qy * tx),
  ];
}

export function mat4Identity() {
  const m = new Float32Array(16);
  m[0] = 1; m[5] = 1; m[10] = 1; m[15] = 1;
  return m;
}

export function mat4Multiply(out, a, b) {
  const a00 = a[0], a01 = a[1], a02 = a[2], a03 = a[3];
  const a10 = a[4], a11 = a[5], a12 = a[6], a13 = a[7];
  const a20 = a[8], a21 = a[9], a22 = a[10], a23 = a[11];
  const a30 = a[12], a31 = a[13], a32 = a[14], a33 = a[15];

  for (let c = 0; c < 4; c++) {
    const b0 = b[c * 4 + 0];
    const b1 = b[c * 4 + 1];
    const b2 = b[c * 4 + 2];
    const b3 = b[c * 4 + 3];
    out[c * 4 + 0] = a00 * b0 + a10 * b1 + a20 * b2 + a30 * b3;
    out[c * 4 + 1] = a01 * b0 + a11 * b1 + a21 * b2 + a31 * b3;
    out[c * 4 + 2] = a02 * b0 + a12 * b1 + a22 * b2 + a32 * b3;
    out[c * 4 + 3] = a03 * b0 + a13 * b1 + a23 * b2 + a33 * b3;
  }
  return out;
}

export function mat4Perspective(out, fovyRad, aspect, near, far) {
  const f = 1.0 / Math.tan(fovyRad * 0.5);
  out.fill(0);
  out[0] = f / Math.max(aspect, 1e-4);
  out[5] = f;
  out[10] = (far + near) / (near - far);
  out[11] = -1;
  out[14] = (2 * far * near) / (near - far);
  return out;
}

export function mat4LookAt(out, eye, target, up) {
  let zx = eye[0] - target[0], zy = eye[1] - target[1], zz = eye[2] - target[2];
  const zn = Math.hypot(zx, zy, zz) || 1;
  zx /= zn; zy /= zn; zz /= zn;

  let xx = up[1] * zz - up[2] * zy;
  let xy = up[2] * zx - up[0] * zz;
  let xz = up[0] * zy - up[1] * zx;
  const xn = Math.hypot(xx, xy, xz) || 1;
  xx /= xn; xy /= xn; xz /= xn;

  const yx = zy * xz - zz * xy;
  const yy = zz * xx - zx * xz;
  const yz = zx * xy - zy * xx;

  out[0] = xx; out[1] = yx; out[2] = zx; out[3] = 0;
  out[4] = xy; out[5] = yy; out[6] = zy; out[7] = 0;
  out[8] = xz; out[9] = yz; out[10] = zz; out[11] = 0;
  out[12] = -(xx * eye[0] + xy * eye[1] + xz * eye[2]);
  out[13] = -(yx * eye[0] + yy * eye[1] + yz * eye[2]);
  out[14] = -(zx * eye[0] + zy * eye[1] + zz * eye[2]);
  out[15] = 1;
  return out;
}

export function mat4FromTrs(out, pos, quat, scaleVec) {
  const x = quat[0], y = quat[1], z = quat[2], w = quat[3];
  const x2 = x + x, y2 = y + y, z2 = z + z;
  const xx = x * x2, xy = x * y2, xz = x * z2;
  const yy = y * y2, yz = y * z2, zz = z * z2;
  const wx = w * x2, wy = w * y2, wz = w * z2;
  const sx = scaleVec[0], sy = scaleVec[1], sz = scaleVec[2];

  out[0] = (1 - (yy + zz)) * sx;
  out[1] = (xy + wz) * sx;
  out[2] = (xz - wy) * sx;
  out[3] = 0;
  out[4] = (xy - wz) * sy;
  out[5] = (1 - (xx + zz)) * sy;
  out[6] = (yz + wx) * sy;
  out[7] = 0;
  out[8] = (xz + wy) * sz;
  out[9] = (yz - wx) * sz;
  out[10] = (1 - (xx + yy)) * sz;
  out[11] = 0;
  out[12] = pos[0];
  out[13] = pos[1];
  out[14] = pos[2];
  out[15] = 1;
  return out;
}

export function mat4PlanarReflection(out, planePoint, planeNormal) {
  const nx = planeNormal[0], ny = planeNormal[1], nz = planeNormal[2];
  const d = -(nx * planePoint[0] + ny * planePoint[1] + nz * planePoint[2]);
  out[0] = 1 - 2 * nx * nx;
  out[1] = -2 * ny * nx;
  out[2] = -2 * nz * nx;
  out[3] = 0;
  out[4] = -2 * nx * ny;
  out[5] = 1 - 2 * ny * ny;
  out[6] = -2 * nz * ny;
  out[7] = 0;
  out[8] = -2 * nx * nz;
  out[9] = -2 * ny * nz;
  out[10] = 1 - 2 * nz * nz;
  out[11] = 0;
  out[12] = -2 * nx * d;
  out[13] = -2 * ny * d;
  out[14] = -2 * nz * d;
  out[15] = 1;
  return out;
}

export function mat4Invert(out, m) {
  const a00 = m[0], a01 = m[1], a02 = m[2], a03 = m[3];
  const a10 = m[4], a11 = m[5], a12 = m[6], a13 = m[7];
  const a20 = m[8], a21 = m[9], a22 = m[10], a23 = m[11];
  const a30 = m[12], a31 = m[13], a32 = m[14], a33 = m[15];

  const b00 = a00 * a11 - a01 * a10;
  const b01 = a00 * a12 - a02 * a10;
  const b02 = a00 * a13 - a03 * a10;
  const b03 = a01 * a12 - a02 * a11;
  const b04 = a01 * a13 - a03 * a11;
  const b05 = a02 * a13 - a03 * a12;
  const b06 = a20 * a31 - a21 * a30;
  const b07 = a20 * a32 - a22 * a30;
  const b08 = a20 * a33 - a23 * a30;
  const b09 = a21 * a32 - a22 * a31;
  const b10 = a21 * a33 - a23 * a31;
  const b11 = a22 * a33 - a23 * a32;

  let det = b00 * b11 - b01 * b10 + b02 * b09 + b03 * b08 - b04 * b07 + b05 * b06;
  if (Math.abs(det) < 1e-10) {
    out.set(mat4Identity());
    return out;
  }
  det = 1.0 / det;

  out[0] = (a11 * b11 - a12 * b10 + a13 * b09) * det;
  out[1] = (a02 * b10 - a01 * b11 - a03 * b09) * det;
  out[2] = (a31 * b05 - a32 * b04 + a33 * b03) * det;
  out[3] = (a22 * b04 - a21 * b05 - a23 * b03) * det;
  out[4] = (a12 * b08 - a10 * b11 - a13 * b07) * det;
  out[5] = (a00 * b11 - a02 * b08 + a03 * b07) * det;
  out[6] = (a32 * b02 - a30 * b05 - a33 * b01) * det;
  out[7] = (a20 * b05 - a22 * b02 + a23 * b01) * det;
  out[8] = (a10 * b10 - a11 * b08 + a13 * b06) * det;
  out[9] = (a01 * b08 - a00 * b10 - a03 * b06) * det;
  out[10] = (a30 * b04 - a31 * b02 + a33 * b00) * det;
  out[11] = (a21 * b02 - a20 * b04 - a23 * b00) * det;
  out[12] = (a11 * b07 - a10 * b09 - a12 * b06) * det;
  out[13] = (a00 * b09 - a01 * b07 + a02 * b06) * det;
  out[14] = (a31 * b01 - a30 * b03 - a32 * b00) * det;
  out[15] = (a20 * b03 - a21 * b01 + a22 * b00) * det;
  return out;
}

// ============================================================================
// 2. Ray-Plane / 3D Oriented Quad Hit-Testing (Vision Pro Gaze/Pinch & Mouse)
// ============================================================================
export function intersectRayPlaneRect(rayOrigin, rayDir, center, rightAxis, upAxis, halfW, halfH) {
  const nx = rightAxis[1] * upAxis[2] - rightAxis[2] * upAxis[1];
  const ny = rightAxis[2] * upAxis[0] - rightAxis[0] * upAxis[2];
  const nz = rightAxis[0] * upAxis[1] - rightAxis[1] * upAxis[0];
  const denom = rayDir[0] * nx + rayDir[1] * ny + rayDir[2] * nz;
  if (Math.abs(denom) < 1e-5) return null;
  const dx = center[0] - rayOrigin[0];
  const dy = center[1] - rayOrigin[1];
  const dz = center[2] - rayOrigin[2];
  const t = (dx * nx + dy * ny + dz * nz) / denom;
  if (t <= 0.02) return null;
  const hx = rayOrigin[0] + rayDir[0] * t - center[0];
  const hy = rayOrigin[1] + rayDir[1] * t - center[1];
  const hz = rayOrigin[2] + rayDir[2] * t - center[2];
  const lx = hx * rightAxis[0] + hy * rightAxis[1] + hz * rightAxis[2];
  const ly = hx * upAxis[0] + hy * upAxis[1] + hz * upAxis[2];
  if (Math.abs(lx) > halfW || Math.abs(ly) > halfH) return null;
  return {
    t,
    localX: lx,
    localY: ly,
    u: lx / (halfW * 2) + 0.5,
    v: 0.5 - ly / (halfH * 2),
    point: [rayOrigin[0] + rayDir[0] * t, rayOrigin[1] + rayDir[1] * t, rayOrigin[2] + rayDir[2] * t],
  };
}

export function computeSpatialStageLayout(anchorOrigin = [0, 1.32, 0], anchorYaw = 0, stageDist = 1.02) {
  const cy = Math.cos(anchorYaw);
  const sy = Math.sin(anchorYaw);
  const fwd = [-sy, 0, -cy];
  const right = [cy, 0, -sy];
  const up = [0, 1, 0];

  const stageCenter = [
    anchorOrigin[0] + fwd[0] * stageDist,
    anchorOrigin[1] - 0.02,
    anchorOrigin[2] + fwd[2] * stageDist,
  ];

  const addOffset = (ox, oy, oz) => [
    stageCenter[0] + right[0] * ox + up[0] * oy - fwd[0] * oz,
    stageCenter[1] + right[1] * ox + up[1] * oy - fwd[1] * oz,
    stageCenter[2] + right[2] * ox + up[2] * oy - fwd[2] * oz,
  ];

  // Right-side card (+0.60m) tilted inward toward the viewer at (0,0,0):
  // cardNormal = cardRight × up = (-st, 0, +ct) in stage-local coordinates!
  const tilt = 0.34;
  const ct = Math.cos(tilt), st = Math.sin(tilt);
  const cardRight = [
    right[0] * ct - fwd[0] * st,
    0,
    right[2] * ct - fwd[2] * st,
  ];

  // Dock tilted upward (28 deg) for effortless Vision Pro eye-gaze & hand-pinch
  const dockTilt = 0.48;
  const cd = Math.cos(dockTilt), sd = Math.sin(dockTilt);
  const dockUp = [
    up[0] * cd + fwd[0] * sd,
    up[1] * cd + fwd[1] * sd,
    up[2] * cd + fwd[2] * sd,
  ];

  const puzzleCtr = addOffset(0.0, 0.01, 0.0);
  const mirrorCtr = addOffset(-0.38, -0.11, 0.16);
  const toViewer = [-fwd[0], 0.08, -fwd[2]];
  const toPuz = [
    puzzleCtr[0] - mirrorCtr[0],
    puzzleCtr[1] - mirrorCtr[1],
    puzzleCtr[2] - mirrorCtr[2],
  ];
  const lp = Math.hypot(toPuz[0], toPuz[1], toPuz[2]) || 1;
  const tvn = Math.hypot(toViewer[0], toViewer[1], toViewer[2]) || 1;
  const mx = toViewer[0] / tvn + toPuz[0] / lp;
  const my = toViewer[1] / tvn + toPuz[1] / lp;
  const mz = toViewer[2] / tvn + toPuz[2] / lp;
  const mn = Math.hypot(mx, my, mz) || 1;
  const mirrorNormal = [mx / mn, my / mn, mz / mn];
  let mrX = up[1] * mirrorNormal[2] - up[2] * mirrorNormal[1];
  let mrY = up[2] * mirrorNormal[0] - up[0] * mirrorNormal[2];
  let mrZ = up[0] * mirrorNormal[1] - up[1] * mirrorNormal[0];
  const mrN = Math.hypot(mrX, mrY, mrZ) || 1;
  const mirrorRight = [mrX / mrN, mrY / mrN, mrZ / mrN];
  const mirrorUp = [
    mirrorNormal[1] * mirrorRight[2] - mirrorNormal[2] * mirrorRight[1],
    mirrorNormal[2] * mirrorRight[0] - mirrorNormal[0] * mirrorRight[2],
    mirrorNormal[0] * mirrorRight[1] - mirrorNormal[1] * mirrorRight[0],
  ];

  return {
    fwd,
    right,
    up,
    puzzleCtr,
    unitM: 0.078,
    mirrorCtr,
    mirrorRad: 0.105,
    mirrorNormal,
    mirrorRight,
    mirrorUp,
    cardCtr: addOffset(0.60, 0.01, 0.06),
    cardRight,
    cardUp: up,
    cardHalf: [0.28, 0.178],
    dockCtr: addOffset(0.0, -0.34, -0.10),
    dockRight: right,
    dockUp,
    dockHalf: [0.44, 0.098],
    tableCtr: addOffset(0.0, -0.44, 0.04),
    tableRight: right,
    tableUp: [fwd[0], fwd[1], fwd[2]],
    tableHalf: [1.15, 0.68],
  };
}

export function projectRayDeltaToStageAxes(rayDir, prevRayDir, stage) {
  const dx = rayDir[0] - prevRayDir[0];
  const dy = rayDir[1] - prevRayDir[1];
  const dz = rayDir[2] - prevRayDir[2];
  const dRight = dx * stage.right[0] + dy * stage.right[1] + dz * stage.right[2];
  const dUp = dx * stage.up[0] + dy * stage.up[1] + dz * stage.up[2];
  return { dRight, dUp };
}

export function hitTestCardInteractive(rayOrigin, rayDir, stage, chapter) {
  if (!chapter) return null;
  const hit = intersectRayPlaneRect(
    rayOrigin,
    rayDir,
    stage.cardCtr,
    stage.cardRight,
    stage.cardUp,
    stage.cardHalf[0],
    stage.cardHalf[1]
  );
  if (!hit) return null;
  const tokens = Array.isArray(chapter.formulaTokens) ? chapter.formulaTokens : [];
  if (tokens.length > 0) {
    const hasCap = Boolean(chapter.formulaCaption);
    for (let i = 0; i < tokens.length; i++) {
      const rect = computeCardTokenUvRect(i, tokens.length, hasCap);
      if (hit.u >= rect.u0 && hit.u <= rect.u1 && hit.v >= rect.v0 && hit.v <= rect.v1) {
        const tokText = typeof tokens[i] === "string" ? tokens[i] : tokens[i]?.text;
        if (tokText) {
          return { kind: "card-token", tokenIndex: i, moveToken: tokText, point: hit.point, t: hit.t };
        }
      }
    }
  }
  return { kind: "card-surface", point: hit.point, t: hit.t };
}

// ============================================================================
// 3. Exact 3x3x3 Rubik's Cube Kinetic State Machine (WCA Group Moves)
// ============================================================================
// Standard right-handed WCA face turns:
//   R (+X): -90 deg around +X    L (-X): +90 deg around +X
//   U (+Y): -90 deg around +Y    D (-Y): +90 deg around +Y
//   F (+Z): -90 deg around +Z    B (-Z): +90 deg around +Z
const WCA_MOVE_TABLE = {
  R:  { axis: 0, layer:  1, angle: -Math.PI * 0.5 },
  "R'": { axis: 0, layer:  1, angle:  Math.PI * 0.5 },
  R2: { axis: 0, layer:  1, angle: -Math.PI },
  L:  { axis: 0, layer: -1, angle:  Math.PI * 0.5 },
  "L'": { axis: 0, layer: -1, angle: -Math.PI * 0.5 },
  L2: { axis: 0, layer: -1, angle:  Math.PI },
  U:  { axis: 1, layer:  1, angle: -Math.PI * 0.5 },
  "U'": { axis: 1, layer:  1, angle:  Math.PI * 0.5 },
  U2: { axis: 1, layer:  1, angle: -Math.PI },
  D:  { axis: 1, layer: -1, angle:  Math.PI * 0.5 },
  "D'": { axis: 1, layer: -1, angle: -Math.PI * 0.5 },
  D2: { axis: 1, layer: -1, angle:  Math.PI },
  F:  { axis: 2, layer:  1, angle: -Math.PI * 0.5 },
  "F'": { axis: 2, layer:  1, angle:  Math.PI * 0.5 },
  F2: { axis: 2, layer:  1, angle: -Math.PI },
  B:  { axis: 2, layer: -1, angle:  Math.PI * 0.5 },
  "B'": { axis: 2, layer: -1, angle: -Math.PI * 0.5 },
  B2: { axis: 2, layer: -1, angle:  Math.PI },
  M:  { axis: 0, layer:  0, angle:  Math.PI * 0.5 },
  "M'": { axis: 0, layer:  0, angle: -Math.PI * 0.5 },
  E:  { axis: 1, layer:  0, angle:  Math.PI * 0.5 },
  S:  { axis: 2, layer:  0, angle: -Math.PI * 0.5 },
};

export function parseMovesList(moveStr) {
  if (!moveStr || typeof moveStr !== "string") return [];
  const cleaned = moveStr.replace(/[()[\],]/g, " ").replace(/’/g, "'");
  const out = [];
  for (const raw of cleaned.split(/\s+/)) {
    const tok = raw.trim();
    if (!tok) continue;
    if (WCA_MOVE_TABLE[tok]) {
      out.push({ token: tok, ...WCA_MOVE_TABLE[tok] });
    }
  }
  return out;
}

function axisUnit(axis) {
  if (axis === 0) return [1, 0, 0];
  if (axis === 1) return [0, 1, 0];
  return [0, 0, 1];
}

export class Cube3x3Model {
  constructor() {
    this.cubies = [];
    this.reset();
  }

  reset() {
    this.cubies = [];
    let id = 0;
    for (let iz = -1; iz <= 1; iz++) {
      for (let iy = -1; iy <= 1; iy++) {
        for (let ix = -1; ix <= 1; ix++) {
          // Face order: 0:+X(Red=5), 1:-X(Orange=6), 2:+Y(Yellow=1), 3:-Y(White=2), 4:+Z(Green=3), 5:-Z(Blue=4)
          const c0 = ix === 1 ? 5 : 0;
          const c1 = ix === -1 ? 6 : 0;
          const c2 = iy === 1 ? 1 : 0;
          const c3 = iy === -1 ? 2 : 0;
          const c4 = iz === 1 ? 3 : 0;
          const c5 = iz === -1 ? 4 : 0;
          const c012 = c0 | (c1 << 5) | (c2 << 10);
          const c345 = c3 | (c4 << 5) | (c5 << 10);
          const radSum = Math.abs(ix) + Math.abs(iy) + Math.abs(iz);
          // Badge: 1 = Supercube center orientation arrow, 2 = U-layer orientation dot
          const badge = radSum === 1 ? 1 : (iy === 1 && radSum === 3 ? 2 : 0);
          this.cubies.push({
            id: id++,
            home: [ix, iy, iz],
            pos: [ix, iy, iz],
            quat: [0, 0, 0, 1],
            c012,
            c345,
            radSum,
            badge,
          });
        }
      }
    }
  }

  isSolved() {
    for (const c of this.cubies) {
      if (
        Math.round(c.pos[0]) !== c.home[0] ||
        Math.round(c.pos[1]) !== c.home[1] ||
        Math.round(c.pos[2]) !== c.home[2]
      ) {
        return false;
      }
      if (c.radSum >= 2) {
        // Check orientation identity (q == +-I)
        if (Math.abs(c.quat[3]) < 0.999) return false;
      }
    }
    return true;
  }

  applyMoveInstant(moveSpec) {
    const { axis, layer, angle } = typeof moveSpec === "string" ? WCA_MOVE_TABLE[moveSpec] : moveSpec;
    const axVec = axisUnit(axis);
    const qTurn = quatAxisAngle(axVec[0], axVec[1], axVec[2], angle);
    for (const c of this.cubies) {
      if (Math.round(c.pos[axis]) === layer) {
        const rp = quatRotVec3(qTurn, c.pos);
        c.pos = [Math.round(rp[0]) || 0, Math.round(rp[1]) || 0, Math.round(rp[2]) || 0];
        c.quat = quatNormalize(quatMul(qTurn, c.quat));
      }
    }
  }

  applySequenceInstant(moveStr) {
    for (const m of parseMovesList(moveStr)) {
      this.applyMoveInstant(m);
    }
  }

  buildRenderPieces({
    globalQuat,
    activeMove = null,
    activeAngle = 0,
    explode = 0,
    xray = 0,
    spotlightMode = "all",
  }) {
    const pieces = [];
    // 1. Internal 6-axis brass hub + 3 steel shafts (always rendered inside when exploded or X-ray > 0.04)
    if (explode > 0.02 || xray > 0.04) {
      // Brass center block
      pieces.push({
        pos: quatRotVec3(globalQuat, [0, 0, 0]),
        quat: globalQuat,
        hext: [0.28, 0.28, 0.28],
        alpha: 0.98,
        shapeKind: 2,
        glowLvl: 2,
        badge: 0,
        c012: 8, // Brass
        c345: 0,
        mirrorMorph: 0,
      });
      const shaftSpecs = [
        [0.86, 0.11, 0.11],
        [0.11, 0.86, 0.11],
        [0.11, 0.11, 0.86],
      ];
      for (const hext of shaftSpecs) {
        pieces.push({
          pos: quatRotVec3(globalQuat, [0, 0, 0]),
          quat: globalQuat,
          hext,
          alpha: 0.96,
          shapeKind: 2,
          glowLvl: 0,
          badge: 0,
          c012: 9, // Steel
          c345: 0,
          mirrorMorph: 0,
        });
      }
    }

    const qSlice =
      activeMove && Math.abs(activeAngle) > 1e-4
        ? quatAxisAngle(...axisUnit(activeMove.axis), activeAngle)
        : null;

    for (const c of this.cubies) {
      if (c.radSum === 0) continue; // Core replaced by 6-axis spider above
      let p = [c.pos[0], c.pos[1], c.pos[2]];
      let q = c.quat;

      const inSlice = activeMove ? Math.round(c.pos[activeMove.axis]) === activeMove.layer : false;
      if (explode > 0.001) {
        const rBoost = c.radSum >= 3 ? 1.52 : c.radSum === 2 ? 1.28 : 1.04;
        const scale = explode * rBoost * 0.56;
        p = [p[0] * (1 + scale), p[1] * (1 + scale), p[2] * (1 + scale)];
      }
      if (inSlice && qSlice) {
        p = quatRotVec3(qSlice, p);
        q = quatNormalize(quatMul(qSlice, q));
      }

      // Determine pedagogical spotlight & X-Ray alpha
      let isSpotlight = true;
      let glowLvl = 0;
      if (spotlightMode === "centers-edges") {
        isSpotlight = c.radSum <= 2;
        glowLvl = c.radSum === 1 ? 3 : 0;
      } else if (spotlightMode === "top-right-slot") {
        isSpotlight = (Math.round(c.pos[0]) === 1 && Math.round(c.pos[1]) === 1) || inSlice;
        if (Math.round(c.pos[0]) === 1 && Math.round(c.pos[1]) === 1 && Math.round(c.pos[2]) === 1) {
          glowLvl = 3;
        }
      } else if (spotlightMode === "active-slice") {
        isSpotlight = inSlice || c.home[1] === 1;
        if (inSlice) glowLvl = 2;
      } else if (spotlightMode === "corners-only") {
        isSpotlight = c.radSum === 3 || c.radSum === 1;
        if (c.radSum === 3) glowLvl = 2;
      }

      let alpha = 0.98;
      if (xray > 0.02 && !isSpotlight) {
        alpha = Math.max(0.14, 0.96 - xray * 0.78);
      } else if (xray > 0.55 && c.radSum >= 2 && spotlightMode === "all") {
        // Gentle shell x-ray when user explicitly turns X-ray slider high in general view
        alpha = Math.max(0.24, 1.0 - (xray - 0.35) * 0.95);
      }

      pieces.push({
        pos: quatRotVec3(globalQuat, p),
        quat: quatNormalize(quatMul(globalQuat, q)),
        hext: [0.472, 0.472, 0.472],
        alpha,
        shapeKind: 1,
        glowLvl,
        badge: c.badge,
        c012: c.c012,
        c345: c.c345,
        mirrorMorph: 0,
      });
    }
    return pieces;
  }
}

// ============================================================================
// 4. Exact `timeline.lgtl` Binary Segment Evaluator (20.6-Min Synced Lecture)
// ============================================================================
export function evaluateLgtlTimelineFrame(f32Buf, tQuery, userQuatOffset = [0, 0, 0, 1], explodeBoost = 0, xrayGain = 1.0) {
  if (!f32Buf || f32Buf.length < 980) return null;
  const nSegs = Math.max(1, Math.round(f32Buf[0]));
  const strideVec4 = Math.max(244, Math.round(f32Buf[1]));
  const totalDur = Math.max(1.0, f32Buf[2]);
  const strideF32 = strideVec4 * 4;

  // Binary search segment index in [0 .. nSegs - 1]
  let lo = 0;
  let hi = nSegs - 1;
  for (let it = 0; it < 14 && lo < hi; it++) {
    const mid = (lo + hi + 1) >> 1;
    const segT0 = f32Buf[4 + mid * strideF32];
    if (tQuery < segT0) {
      hi = mid - 1;
    } else {
      lo = mid;
    }
  }

  const base = 4 + lo * strideF32;
  const t0 = f32Buf[base + 0];
  const t1 = f32Buf[base + 1];
  const sheetLayer = Math.round(f32Buf[base + 2]);
  const packedMeta = Math.round(f32Buf[base + 3]) >>> 0;

  const segU = smootherstep01((tQuery - t0) / Math.max(t1 - t0, 1e-4));
  const nPcs = Math.min(packedMeta & 63, 60);
  const mvAxis = (packedMeta >> 6) & 3;
  const arcMode = (packedMeta >> 8) & 15;

  const yaw = f32Buf[base + 4] + (f32Buf[base + 5] - f32Buf[base + 4]) * segU;
  const pitch = f32Buf[base + 6] + (f32Buf[base + 7] - f32Buf[base + 6]) * segU;
  const curAng = f32Buf[base + 8] + (f32Buf[base + 9] - f32Buf[base + 8]) * segU;
  const vTop = f32Buf[base + 10];
  const vBot = f32Buf[base + 11];
  const curExp = f32Buf[base + 12] + (f32Buf[base + 13] - f32Buf[base + 12]) * segU + explodeBoost * 0.65;
  const mirrorWeight = Math.max(0, Math.min(1, f32Buf[base + 14]));
  const mirrorMorph = f32Buf[base + 15];

  const qTimeline = quatNormalize(
    quatMul(quatAxisAngle(1, 0, 0, pitch), quatAxisAngle(0, 1, 0, yaw))
  );
  const qGlobal = quatNormalize(quatMul(userQuatOffset, qTimeline));
  const qSlice =
    Math.abs(curAng) > 1e-4 ? quatAxisAngle(...axisUnit(mvAxis), curAng) : null;

  const pieces = [];
  for (let i = 0; i < nPcs; i++) {
    const po = base + 16 + i * 16;
    let px = f32Buf[po + 0];
    let py = f32Buf[po + 1];
    let pz = f32Buf[po + 2];
    const rawAlpha = f32Buf[po + 3];

    const hx = f32Buf[po + 4];
    const hy = f32Buf[po + 5];
    const hz = f32Buf[po + 6];
    const flagsU = Math.round(f32Buf[po + 7]) >>> 0;
    const shapeKind = flagsU & 7;
    if (shapeKind === 0 || rawAlpha <= 0.01) continue;

    const inSlice = (flagsU & 8) !== 0;
    const glowLvl = (flagsU >> 4) & 7;
    const badge = (flagsU >> 7) & 31;

    let qPiece = quatNormalize([
      f32Buf[po + 8],
      f32Buf[po + 9],
      f32Buf[po + 10],
      f32Buf[po + 11],
    ]);
    const c012 = Math.round(f32Buf[po + 12]) >>> 0;
    const c345 = Math.round(f32Buf[po + 13]) >>> 0;
    const radMag = f32Buf[po + 14];

    if (curExp > 0.001 && radMag > 0.1) {
      const rBoost = radMag > 2.5 ? 1.56 : radMag > 1.5 ? 1.32 : 1.05;
      const sc = curExp * rBoost * 0.56;
      px += px * sc;
      py += py * sc;
      pz += pz * sc;
    }

    let cPos = [px, py, pz];
    if (inSlice && qSlice) {
      cPos = quatRotVec3(qSlice, cPos);
      qPiece = quatNormalize(quatMul(qSlice, qPiece));
    }

    let effAlpha = rawAlpha;
    if (rawAlpha < 0.78) {
      const xr = Math.max(0, Math.min(1.8, xrayGain));
      effAlpha = Math.max(0.08, Math.min(0.96, 0.92 + (rawAlpha - 0.92) * xr));
    }

    pieces.push({
      pos: quatRotVec3(qGlobal, cPos),
      quat: quatNormalize(quatMul(qGlobal, qPiece)),
      hext: [hx, hy, hz],
      alpha: effAlpha,
      shapeKind,
      glowLvl,
      badge,
      c012,
      c345,
      mirrorMorph,
    });
  }

  return {
    segmentIndex: lo,
    sheetLayer,
    vTop,
    vBot,
    progress01: Math.max(0, Math.min(1, tQuery / totalDur)),
    totalDur,
    mirrorWeight,
    arcMode,
    qGlobal,
    pieces,
  };
}

// ============================================================================
// 5. Procedural 3D Meshes & WebGL2 Shaders (90Hz MSAA True-3D Stereo Pipeline)
// ============================================================================
function buildBoxMeshData() {
  // 6 faces: 0:+X, 1:-X, 2:+Y, 3:-Y, 4:+Z, 5:-Z
  // Vertex attributes: pos(3), normal(3), uv(2), faceId(1) => 9 floats
  const faces = [
    { fid: 0, n: [ 1, 0, 0], u: [ 0, 0,-1], v: [0, 1, 0] },
    { fid: 1, n: [-1, 0, 0], u: [ 0, 0, 1], v: [0, 1, 0] },
    { fid: 2, n: [ 0, 1, 0], u: [ 1, 0, 0], v: [0, 0,-1] },
    { fid: 3, n: [ 0,-1, 0], u: [ 1, 0, 0], v: [0, 0, 1] },
    { fid: 4, n: [ 0, 0, 1], u: [ 1, 0, 0], v: [0, 1, 0] },
    { fid: 5, n: [ 0, 0,-1], u: [-1, 0, 0], v: [0, 1, 0] },
  ];
  const verts = [];
  const corners = [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]];
  for (const f of faces) {
    for (const [cu, cv] of corners) {
      const px = f.n[0] + f.u[0] * cu + f.v[0] * cv;
      const py = f.n[1] + f.u[1] * cu + f.v[1] * cv;
      const pz = f.n[2] + f.u[2] * cu + f.v[2] * cv;
      verts.push(px, py, pz, f.n[0], f.n[1], f.n[2], cu, cv, f.fid);
    }
  }
  return new Float32Array(verts);
}

function buildRegularPrismMeshData(sides, angleOffsetRad = 0) {
  // Centered along Z in [-1, +1]; XY circumradius = 1.0
  // Front face (+Z) gets faceId = 4, Back (-Z) gets faceId = 5, sides get faceId = 0
  const verts = [];
  const ring = [];
  for (let k = 0; k < sides; k++) {
    const a = angleOffsetRad + (k * Math.PI * 2) / sides;
    ring.push([Math.sin(a), Math.cos(a)]);
  }
  // Front (+Z) & Back (-Z) caps
  for (let k = 0; k < sides; k++) {
    const [x0, y0] = ring[k];
    const [x1, y1] = ring[(k + 1) % sides];
    // Front (+Z, CCW looking from +Z: center -> p1 -> p0 because sin/cos is CW)
    verts.push(0, 0, 1, 0, 0, 1, 0, 0, 4);
    verts.push(x1, y1, 1, 0, 0, 1, x1, y1, 4);
    verts.push(x0, y0, 1, 0, 0, 1, x0, y0, 4);
    // Back (-Z)
    verts.push(0, 0, -1, 0, 0, -1, 0, 0, 5);
    verts.push(x0, y0, -1, 0, 0, -1, x0, y0, 5);
    verts.push(x1, y1, -1, 0, 0, -1, x1, y1, 5);
    // Side quad
    const mx = (x0 + x1) * 0.5;
    const my = (y0 + y1) * 0.5;
    const mn = Math.hypot(mx, my) || 1;
    const nx = mx / mn, ny = my / mn;
    verts.push(x0, y0,  1, nx, ny, 0, -1,  1, 0);
    verts.push(x1, y1,  1, nx, ny, 0,  1,  1, 0);
    verts.push(x1, y1, -1, nx, ny, 0,  1, -1, 0);
    verts.push(x0, y0,  1, nx, ny, 0, -1,  1, 0);
    verts.push(x1, y1, -1, nx, ny, 0,  1, -1, 0);
    verts.push(x0, y0, -1, nx, ny, 0, -1, -1, 0);
  }
  return new Float32Array(verts);
}

function buildQuadMeshData() {
  // XY quad [-1..1]^2 with UV [0..1]^2 (v=0 top, v=1 bottom)
  return new Float32Array([
    // x, y, z, u, v
    -1, -1, 0, 0, 1,
     1, -1, 0, 1, 1,
     1,  1, 0, 1, 0,
    -1, -1, 0, 0, 1,
     1,  1, 0, 1, 0,
    -1,  1, 0, 0, 0,
  ]);
}

const PIECE_VERT_GLSL = `#version 300 es
precision highp float;

layout(location = 0) in vec3 a_pos;
layout(location = 1) in vec3 a_normal;
layout(location = 2) in vec2 a_uv;
layout(location = 3) in float a_faceId;

uniform mat4 u_viewProj;
uniform mat4 u_model;
uniform vec3 u_hext;
uniform float u_flipWinding;

out vec3 v_worldPos;
out vec3 v_worldNormal;
out vec3 v_localPos;
out vec2 v_uv;
flat out int v_faceId;

void main() {
  vec3 localScaled = a_pos * u_hext;
  vec4 wp = u_model * vec4(localScaled, 1.0);
  v_worldPos = wp.xyz;
  mat3 nMat = mat3(u_model);
  v_worldNormal = normalize(nMat * a_normal) * u_flipWinding;
  v_localPos = localScaled;
  v_uv = a_uv;
  v_faceId = int(a_faceId + 0.5);
  gl_Position = u_viewProj * wp;
}
`;

const PIECE_FRAG_GLSL = `#version 300 es
precision highp float;

in vec3 v_worldPos;
in vec3 v_worldNormal;
in vec3 v_localPos;
in vec2 v_uv;
flat in int v_faceId;

uniform vec3 u_eyePos;
uniform vec3 u_hext;
uniform float u_alpha;
uniform float u_time;
uniform float u_mirrorMorph;
uniform int u_shapeKind;
uniform int u_glowLvl;
uniform int u_badge;
uniform int u_c012;
uniform int u_c345;
uniform int u_clipMirror;
uniform vec3 u_mirrorCtr;
uniform vec3 u_mirrorNormal;
uniform float u_mirrorRad;

out vec4 outColor;

vec3 stickerPalette(int cid) {
  if (cid == 1)  return vec3(0.95, 0.74, 0.05); // U: Yellow
  if (cid == 2)  return vec3(0.93, 0.95, 0.97); // D: White
  if (cid == 3)  return vec3(0.05, 0.58, 0.22); // F: Green
  if (cid == 4)  return vec3(0.09, 0.31, 0.86); // B: Blue
  if (cid == 5)  return vec3(0.84, 0.08, 0.20); // R: Red
  if (cid == 6)  return vec3(0.96, 0.36, 0.04); // L: Orange
  if (cid == 7)  return vec3(0.68, 0.73, 0.80); // Brushed Mirror Silver
  if (cid == 8)  return vec3(0.76, 0.54, 0.16); // Core Spider Brass
  if (cid == 9)  return vec3(0.32, 0.38, 0.46); // Core Shaft Steel
  if (cid == 10) return vec3(0.48, 0.18, 0.78); // Megaminx Purple
  if (cid == 11) return vec3(0.06, 0.62, 0.56); // Teal
  if (cid == 12) return vec3(0.88, 0.28, 0.58); // Rose
  if (cid == 13) return vec3(0.42, 0.76, 0.10); // Lime
  if (cid == 14) return vec3(0.28, 0.64, 0.92); // Sky
  if (cid == 15) return vec3(0.91, 0.89, 0.83); // Ivory
  return vec3(0.036, 0.042, 0.058);             // Satin ABS Charcoal
}

float sdRoundBox2d(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + vec2(r);
  return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

float sdSegment2d(vec2 p, vec2 a, vec2 b) {
  vec2 pa = p - a;
  vec2 ba = b - a;
  float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
  return length(pa - ba * h);
}

float sdDigit7(vec2 p, int digit) {
  int masks[10] = int[10](63, 6, 91, 79, 102, 109, 125, 7, 127, 111);
  int m = masks[clamp(digit, 0, 9)];
  float w = 0.18;
  float h = 0.30;
  float d = 1e5;
  if ((m & 1) != 0)  d = min(d, sdSegment2d(p, vec2(-w,  h), vec2( w,  h)));
  if ((m & 2) != 0)  d = min(d, sdSegment2d(p, vec2( w,  h), vec2( w, 0.0)));
  if ((m & 4) != 0)  d = min(d, sdSegment2d(p, vec2( w, 0.0), vec2( w, -h)));
  if ((m & 8) != 0)  d = min(d, sdSegment2d(p, vec2(-w, -h), vec2( w, -h)));
  if ((m & 16) != 0) d = min(d, sdSegment2d(p, vec2(-w, 0.0), vec2(-w, -h)));
  if ((m & 32) != 0) d = min(d, sdSegment2d(p, vec2(-w,  h), vec2(-w, 0.0)));
  if ((m & 64) != 0) d = min(d, sdSegment2d(p, vec2(-w, 0.0), vec2( w, 0.0)));
  return d;
}

float sdTileNumber(vec2 uv, int num) {
  if (num <= 0) return 1e5;
  if (num < 10) {
    if (num == 1) return sdSegment2d(uv, vec2(0.0, 0.30), vec2(0.0, -0.30)) - 0.056;
    return sdDigit7(uv, num) - 0.055;
  }
  int tens = num / 10;
  int ones = num - tens * 10;
  vec2 uvs = vec2(uv.x * 1.24, uv.y * 1.04);
  float d1 = tens == 1
    ? sdSegment2d(uvs, vec2(-0.34, 0.30), vec2(-0.34, -0.30))
    : sdDigit7(uvs - vec2(-0.32, 0.0), tens);
  float d2 = ones == 1
    ? sdSegment2d(uvs, vec2(0.14, 0.30), vec2(0.14, -0.30))
    : sdDigit7(uvs - vec2(0.17, 0.0), ones);
  return (min(d1, d2) - 0.052) / 1.15;
}

int unpackFaceColor(int fid, int c012, int c345) {
  if (fid == 0) return c012 & 31;
  if (fid == 1) return (c012 >> 5) & 31;
  if (fid == 2) return (c012 >> 10) & 31;
  if (fid == 3) return c345 & 31;
  if (fid == 4) return (c345 >> 5) & 31;
  return (c345 >> 10) & 31;
}

vec3 shadeStudioPbr(vec3 albedo, vec3 n, vec3 v, float metallicIn, float roughIn) {
  float metallic = clamp(metallicIn, 0.0, 0.28);
  float rough = clamp(roughIn, 0.44, 0.96);
  vec3 lKey = normalize(vec3(0.42, 0.72, 0.55));
  vec3 lFill = normalize(vec3(-0.62, 0.25, 0.74));
  vec3 lRim = normalize(vec3(0.0, 0.58, -0.81));

  float ndl1 = max(dot(n, lKey), 0.0);
  float ndl2 = max(dot(n, lFill), 0.0);
  float ndl3 = max(dot(n, lRim), 0.0);

  vec3 h1 = normalize(lKey + v);
  float specExp = mix(28.0, 7.0, rough);
  float spec1 = pow(max(dot(n, h1), 0.0), specExp) * mix(0.14, 0.32, metallic);

  vec3 hemi = mix(vec3(0.15, 0.17, 0.23), vec3(0.34, 0.36, 0.40), n.y * 0.5 + 0.5);
  vec3 diff = albedo * (hemi + 0.74 * ndl1 + 0.30 * ndl2 + 0.18 * ndl3);
  vec3 f0 = mix(vec3(0.04), albedo, metallic);
  return diff + f0 * spec1;
}

vec3 acesTonemap(vec3 x) {
  const float a = 2.51;
  const float b = 0.03;
  const float c = 2.43;
  const float d = 0.59;
  const float e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

void main() {
  if (u_clipMirror == 1) {
    // Clip the virtual reflected image through the projected mirror disc plane (eye-ray/plane intersection)
    vec3 rayDir = v_worldPos - u_eyePos;
    float denom = dot(rayDir, u_mirrorNormal);
    if (abs(denom) < 1e-5) {
      discard;
    }
    float tPlane = dot(u_mirrorCtr - u_eyePos, u_mirrorNormal) / denom;
    if (tPlane <= 0.0 || tPlane > 1.0) {
      discard;
    }
    vec3 hitPt = u_eyePos + rayDir * tPlane;
    if (length(hitPt - u_mirrorCtr) > u_mirrorRad * 0.985) {
      discard;
    }
  }

  vec3 v = normalize(u_eyePos - v_worldPos);
  vec3 n = normalize(v_worldNormal);

  // Soft beveled normal rounding near cubie edges so reflections look tactile and non-jagged!
  if (u_shapeKind == 1 || u_shapeKind == 5) {
    float edgeX = smoothstep(0.84, 1.0, abs(v_uv.x)) * sign(v_uv.x);
    float edgeY = smoothstep(0.84, 1.0, abs(v_uv.y)) * sign(v_uv.y);
    vec3 tU = normalize(dFdx(v_worldPos) * sign(dFdx(v_uv.x) + 1e-6));
    vec3 tV = normalize(dFdy(v_worldPos) * sign(dFdy(v_uv.y) + 1e-6));
    if (length(tU) > 0.1 && length(tV) > 0.1) {
      n = normalize(n + (tU * edgeX + tV * edgeY) * 0.36);
    }
  }

  vec3 baseCol = vec3(0.036, 0.042, 0.058);
  float metallic = 0.08;
  float rough = 0.50;

  if (u_shapeKind == 2) {
    baseCol = stickerPalette(u_c012 & 31);
    metallic = 0.28;
    rough = 0.44;
  } else if (u_shapeKind == 1) {
    int cid = unpackFaceColor(v_faceId, u_c012, u_c345);
    float dSt = sdRoundBox2d(v_uv, vec2(0.81, 0.81), 0.14);
    if (u_mirrorMorph > 0.5) {
      baseCol = vec3(0.12, 0.14, 0.18);
      metallic = 0.28;
      rough = 0.44;
    }
    if (cid > 0 && dSt < 0.0) {
      vec3 stCol = stickerPalette(cid);
      if (u_mirrorMorph > 0.5) {
        stCol *= 0.94 + 0.06 * sin(v_uv.x * 95.0 + v_uv.y * 18.0);
      }
      if (u_badge == 1) {
        float dShaft = sdSegment2d(v_uv, vec2(0.0, -0.45), vec2(0.0, 0.36)) - 0.075;
        float dL = sdSegment2d(v_uv, vec2(0.0, 0.44), vec2(-0.28, 0.12)) - 0.075;
        float dR = sdSegment2d(v_uv, vec2(0.0, 0.44), vec2( 0.28, 0.12)) - 0.075;
        float inkW = 1.0 - smoothstep(-0.02, 0.02, min(dShaft, min(dL, dR)));
        stCol = mix(stCol, vec3(0.04, 0.06, 0.12), inkW * 0.92);
      } else if ((u_badge == 2 && v_faceId == 2) || (u_badge == 3 && (v_faceId == 2 || v_faceId == 3))) {
        float dotW = 1.0 - smoothstep(-0.02, 0.02, length(v_uv) - 0.20);
        stCol = mix(stCol, vec3(0.05, 0.08, 0.15), dotW * 0.85);
      }
      float aa = max(fwidth(dSt), 0.018);
      float edgeAa = smoothstep(-aa * 1.4, 0.0, dSt);
      baseCol = mix(stCol, baseCol, edgeAa);
      rough = 0.45;
    }
  } else if (u_shapeKind == 3) {
    int cid = u_c012 & 31;
    if (v_faceId == 4 && length(v_uv) < 0.78) {
      baseCol = stickerPalette(cid);
    }
  } else if (u_shapeKind == 4) {
    int cid = u_c012 & 31;
    if (v_faceId == 4) {
      float maxAp = -1e5;
      float minSpoke = 1e5;
      for (int k = 0; k < 5; k++) {
        float ang = float(k) * 1.25663706;
        float pr = dot(v_uv, vec2(sin(ang), cos(ang)));
        maxAp = max(maxAp, pr);
        minSpoke = min(minSpoke, abs(pr - 0.34));
      }
      if (maxAp < 0.74) {
        vec3 stCol = stickerPalette(cid);
        float seam = 1.0 - smoothstep(0.014, 0.030, minSpoke);
        baseCol = mix(stCol, vec3(0.03, 0.035, 0.05), seam);
      }
    }
  } else if (u_shapeKind == 5) {
    int cid = u_c012 & 31;
    float dTile = sdRoundBox2d(v_uv, vec2(0.88, 0.88), 0.14);
    if (v_faceId == 4 && dTile < 0.0) {
      vec3 stCol = stickerPalette(cid);
      if (u_badge > 0) {
        float dNum = sdTileNumber(v_uv, u_badge);
        float numW = 1.0 - smoothstep(-0.02, 0.02, dNum);
        vec3 numInk = cid == 5 ? vec3(0.98, 0.97, 0.95) : vec3(0.06, 0.09, 0.16);
        stCol = mix(stCol, numInk, numW);
      }
      baseCol = stCol;
    } else {
      baseCol = stickerPalette(cid) * 0.55;
    }
  }

  vec3 shaded = shadeStudioPbr(baseCol, n, v, metallic, rough);
  float fres = pow(1.0 - clamp(abs(dot(n, v)), 0.0, 1.0), 2.8);

  if (u_glowLvl >= 5) {
    float pulse = 0.65 + 0.35 * sin(u_time * 5.0);
    shaded += vec3(0.92, 0.16, 0.20) * (0.14 + 0.62 * fres) * pulse;
  } else if (u_glowLvl >= 3) {
    shaded += vec3(0.96, 0.90, 0.72) * (0.04 + 0.42 * fres);
  } else if (u_glowLvl >= 2) {
    shaded += vec3(0.94, 0.76, 0.28) * (0.03 + 0.26 * fres);
  }

  float outA = clamp(u_alpha, 0.0, 1.0);
  if (u_alpha < 0.68) {
    vec3 glass = mix(vec3(0.32, 0.44, 0.60), shaded, 0.58) + vec3(0.20, 0.30, 0.44) * fres;
    outA = clamp(u_alpha * 0.78 + fres * 0.26, 0.08, 0.56);
    vec3 srgbG = pow(acesTonemap(glass * 1.12), vec3(1.0 / 2.2));
    outColor = vec4(srgbG * outA, outA);
    return;
  }

  vec3 srgb = pow(acesTonemap(shaded * 1.12), vec3(1.0 / 2.2));
  outColor = vec4(srgb * outA, outA);
}
`;

const QUAD_VERT_GLSL = `#version 300 es
precision highp float;

layout(location = 0) in vec3 a_pos;
layout(location = 1) in vec2 a_uv;

uniform mat4 u_viewProj;
uniform vec3 u_center;
uniform vec3 u_right;
uniform vec3 u_up;
uniform vec2 u_halfSize;

out vec2 v_uv;
out vec3 v_worldPos;

void main() {
  vec3 wp = u_center + u_right * (a_pos.x * u_halfSize.x) + u_up * (a_pos.y * u_halfSize.y);
  v_worldPos = wp;
  v_uv = a_uv;
  gl_Position = u_viewProj * vec4(wp, 1.0);
}
`;

const QUAD_FRAG_GLSL = `#version 300 es
precision highp float;

in vec2 v_uv;
in vec3 v_worldPos;

uniform sampler2D u_tex;
uniform int u_kind; // 0 = Retina Lecture Card, 1 = 3D Dock UI, 2 = Mirror Disc Frame, 3 = Holographic Ring, 4 = Workbench/Dome, 5 = Reticle
uniform vec2 u_halfSize;
uniform vec2 u_activeRowV; // (vTop, vBot)
uniform float u_progress;
uniform float u_time;
uniform int u_arcMode;
uniform vec3 u_accent;

out vec4 outColor;

float sdRoundBox2d(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + vec2(r);
  return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
  vec2 pMetric = (v_uv - 0.5) * 2.0 * u_halfSize;

  if (u_kind == 0) {
    // Rounded Retina 3D Lecture Card with voice-synced active row bar & progress line
    float dBox = sdRoundBox2d(pMetric, u_halfSize, 0.032);
    float aa = max(fwidth(dBox), 0.0015);
    float alpha = 1.0 - smoothstep(-aa, aa, dBox);
    if (alpha <= 0.004) discard;

    vec4 texel = texture(u_tex, clamp(v_uv, 0.001, 0.999));
    vec3 col = texel.rgb;

    float vTop = u_activeRowV.x;
    float vBot = u_activeRowV.y;
    if (v_uv.y >= 0.39 && v_uv.y <= 0.965 && vBot > vTop) {
      float inY = smoothstep(vTop - 0.008, vTop + 0.004, v_uv.y) * (1.0 - smoothstep(vBot - 0.004, vBot + 0.008, v_uv.y));
      float inX = smoothstep(0.022, 0.028, v_uv.x) * (1.0 - smoothstep(0.972, 0.978, v_uv.x));
      col *= mix(0.91, 1.04, inY * inX);
      float leftBar = inY * smoothstep(0.020, 0.024, v_uv.x) * (1.0 - smoothstep(0.032, 0.036, v_uv.x));
      col = mix(col, vec3(0.98, 0.62, 0.06), leftBar * 0.94);
    }

    if (v_uv.y >= 0.975 && v_uv.y <= 0.986 && v_uv.x >= 0.03 && v_uv.x <= 0.97) {
      float uBar = (v_uv.x - 0.03) / 0.94;
      vec3 barCol = uBar <= u_progress ? vec3(0.14, 0.48, 0.96) : vec3(0.76, 0.75, 0.70);
      col = mix(col, barCol, 0.90);
    }

    // Subtle dark bezel rim
    float rim = smoothstep(-0.007, 0.0, dBox);
    col = mix(col, vec3(0.18, 0.24, 0.34), rim * 0.75);
    outColor = vec4(col * alpha, alpha);
    return;
  }

  if (u_kind == 1) {
    // 3D Spatial Control Dock
    float dBox = sdRoundBox2d(pMetric, u_halfSize, 0.026);
    float aa = max(fwidth(dBox), 0.0015);
    float boxMask = 1.0 - smoothstep(-aa, aa, dBox);
    if (boxMask <= 0.004) discard;
    vec4 texel = texture(u_tex, clamp(v_uv, 0.001, 0.999));
    float a = texel.a * boxMask;
    outColor = vec4(texel.rgb * a, a);
    return;
  }

  if (u_kind == 2) {
    // Rear-inspection Mirror Disc glass tint + brushed metallic bezel
    float r = length(pMetric);
    float rad = u_halfSize.x;
    float outer = rad * 1.075;
    float aa = max(fwidth(r), 0.002);
    if (r > outer + aa) discard;
    float outerMask = 1.0 - smoothstep(outer - aa, outer + aa, r);
    if (r >= rad - aa) {
      float bezelT = smoothstep(rad - aa, rad + aa, r);
      vec3 bezelCol = vec3(0.38, 0.45, 0.56) * (0.82 + 0.18 * v_uv.y);
      float a = mix(0.22, 0.96, bezelT) * outerMask * u_progress;
      outColor = vec4(bezelCol * a, a);
    } else {
      // Subtle dark mirror backing before reflected pieces draw over it
      float rimGlow = smoothstep(rad * 0.78, rad, r);
      vec3 glass = mix(vec3(0.035, 0.050, 0.082), vec3(0.12, 0.20, 0.34), rimGlow);
      float a = 0.86 * u_progress;
      outColor = vec4(glass * a, a);
    }
    return;
  }

  if (u_kind == 3) {
    // 3D Holographic Cycle Trajectory Ring
    vec2 pNorm = (v_uv - 0.5) * 2.0;
    float r = length(pNorm);
    float dr = abs(r - 0.82);
    if (dr > 0.16) discard;
    float ang = atan(pNorm.y, pNorm.x);
    float lobes = (u_arcMode == 1 || u_arcMode == 5) ? 4.0 : (u_arcMode == 6 ? 5.0 : 3.0);
    float wave = 0.55 + 0.45 * cos(ang * lobes - u_time * 5.2);
    float band = exp(-(dr * dr) / 0.0022);
    float a = clamp(band * wave * 0.78, 0.0, 0.92);
    outColor = vec4(u_accent * a, a * 0.35);
    return;
  }

  if (u_kind == 4) {
    // Rounded matte slate workbench floor with soft AO & subtle grid
    float dDesk = sdRoundBox2d(pMetric, u_halfSize, 0.24);
    float aa = max(fwidth(dDesk), 0.004);
    float mask = 1.0 - smoothstep(-aa, aa, dDesk);
    if (mask <= 0.004) discard;
    float gx = exp(-pow(abs(fract(pMetric.x * 4.5 + 0.5) - 0.5) * 42.0, 2.0));
    float gz = exp(-pow(abs(fract(pMetric.y * 4.5 + 0.5) - 0.5) * 42.0, 2.0));
    vec3 col = vec3(0.068, 0.084, 0.118) + vec3(0.028, 0.048, 0.078) * max(gx, gz) * 0.45;
    float rim = smoothstep(-0.045, -0.005, dDesk);
    col = mix(col, vec3(0.20, 0.32, 0.50), rim * 0.65);
    // Contact AO under centered puzzle (0.0) & right-side card (+0.60)
    float dPuz = length(pMetric - vec2(0.0, -0.04));
    float dCard = length((pMetric - vec2(0.60, 0.02)) * vec2(0.95, 1.8));
    float ao = (1.0 - 0.50 * exp(-dPuz * dPuz * 11.0)) * (1.0 - 0.36 * exp(-dCard * dCard * 9.0));
    float a = 0.94 * mask;
    outColor = vec4(col * ao * a, a);
    return;
  }

  // u_kind == 5: Gaze / Pinch 3D Laser Reticle Dot
  float r = length((v_uv - 0.5) * 2.0);
  if (r > 1.0) discard;
  float core = 1.0 - smoothstep(0.25, 0.55, r);
  float halo = exp(-r * r * 3.6) * 0.65;
  float a = clamp(core + halo, 0.0, 1.0);
  outColor = vec4(u_accent * a, a);
}
`;

function compileGlProgram(gl, vsSrc, fsSrc) {
  const compile = (type, src) => {
    const sh = gl.createShader(type);
    gl.shaderSource(sh, src);
    gl.compileShader(sh);
    if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
      const info = gl.getShaderInfoLog(sh);
      gl.deleteShader(sh);
      throw new Error(`WebGL2 shader compile error: ${info}`);
    }
    return sh;
  };
  const vs = compile(gl.VERTEX_SHADER, vsSrc);
  const fs = compile(gl.FRAGMENT_SHADER, fsSrc);
  const prog = gl.createProgram();
  gl.attachShader(prog, vs);
  gl.attachShader(prog, fs);
  gl.linkProgram(prog);
  gl.deleteShader(vs);
  gl.deleteShader(fs);
  if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
    throw new Error(`WebGL2 program link error: ${gl.getProgramInfoLog(prog)}`);
  }
  return prog;
}

// ============================================================================
// 6. 3D Spatial Control Dock Layout & Canvas2D Retina Texture Renderer
// ============================================================================
const DOCK_BUTTON_SLOTS = [
  { id: "prev",     u0: 0.020, u1: 0.122, v0: 0.36, v1: 0.90, icon: "⏮", label: "上一幕" },
  { id: "play",     u0: 0.132, u1: 0.248, v0: 0.36, v1: 0.90, icon: "⏯", label: "播放/暂停" },
  { id: "next",     u0: 0.258, u1: 0.360, v0: 0.36, v1: 0.90, icon: "⏭", label: "下一幕" },
  { id: "explode",  u0: 0.370, u1: 0.484, v0: 0.36, v1: 0.90, icon: "💥", label: "拆解炸开" },
  { id: "xray",     u0: 0.494, u1: 0.608, v0: 0.36, v1: 0.90, icon: "🔬", label: "X光透视" },
  { id: "sexy",     u0: 0.618, u1: 0.752, v0: 0.36, v1: 0.90, icon: "🔄", label: "R U R' U'" },
  { id: "recenter", u0: 0.762, u1: 0.866, v0: 0.36, v1: 0.90, icon: "🎯", label: "重置居中" },
  { id: "mode",     u0: 0.876, u1: 0.980, v0: 0.36, v1: 0.90, icon: "📚", label: "切换模式" },
];

function drawRoundRectPath(ctx, x, y, w, h, r) {
  const rr = Math.min(r, w * 0.5, h * 0.5);
  ctx.beginPath();
  ctx.moveTo(x + rr, y);
  ctx.arcTo(x + w, y, x + w, y + h, rr);
  ctx.arcTo(x + w, y + h, x, y + h, rr);
  ctx.arcTo(x, y + h, x, y, rr);
  ctx.arcTo(x, y, x + w, y, rr);
  ctx.closePath();
}

function renderDockCanvas(canvas, state) {
  const W = canvas.width;
  const H = canvas.height;
  const ctx = canvas.getContext("2d");
  ctx.clearRect(0, 0, W, H);

  // Frosted spatial glass background
  const grad = ctx.createLinearGradient(0, 0, 0, H);
  grad.addColorStop(0, "rgba(18, 28, 48, 0.90)");
  grad.addColorStop(1, "rgba(11, 18, 32, 0.94)");
  drawRoundRectPath(ctx, 4, 4, W - 8, H - 8, 38);
  ctx.fillStyle = grad;
  ctx.fill();
  ctx.lineWidth = 3;
  ctx.strokeStyle = "rgba(125, 211, 252, 0.35)";
  ctx.stroke();

  // Top timeline scrubber bar (v in [0.10 .. 0.28])
  const barX = Math.round(W * 0.03);
  const barW = Math.round(W * 0.76);
  const barY = Math.round(H * 0.12);
  const barH = Math.round(H * 0.13);
  drawRoundRectPath(ctx, barX, barY, barW, barH, barH * 0.5);
  ctx.fillStyle = "rgba(51, 65, 85, 0.85)";
  ctx.fill();

  const prog = Math.max(0, Math.min(1, state.progress01 || 0));
  const fillW = Math.max(barH, Math.round(barW * prog));
  drawRoundRectPath(ctx, barX, barY, fillW, barH, barH * 0.5);
  const barGrad = ctx.createLinearGradient(barX, 0, barX + barW, 0);
  barGrad.addColorStop(0, "#38bdf8");
  barGrad.addColorStop(1, "#3b82f6");
  ctx.fillStyle = barGrad;
  ctx.fill();

  // Status text on top-right
  ctx.font = `600 ${Math.round(H * 0.11)}px -apple-system, "PingFang SC", "Hiragino Sans GB", sans-serif`;
  ctx.fillStyle = "#e2e8f0";
  ctx.textAlign = "right";
  ctx.textBaseline = "middle";
  ctx.fillText(state.timeLabel || "交互卡片 1/6", W * 0.97, barY + barH * 0.5);

  // 7 Interactive 3D Spatial Buttons
  for (const btn of DOCK_BUTTON_SLOTS) {
    const bx = Math.round(btn.u0 * W);
    const bw = Math.round((btn.u1 - btn.u0) * W);
    const by = Math.round(btn.v0 * H);
    const bh = Math.round((btn.v1 - btn.v0) * H);
    const isHover = state.hoveredBtn === btn.id;
    const isActive =
      (btn.id === "play" && state.playing) ||
      (btn.id === "explode" && state.explode > 0.15) ||
      (btn.id === "xray" && state.xray > 0.15) ||
      (btn.id === "mode" && state.sourceMode === "lecture");

    drawRoundRectPath(ctx, bx, by, bw, bh, 22);
    if (isHover) {
      ctx.fillStyle = "rgba(56, 189, 248, 0.36)";
    } else if (isActive) {
      ctx.fillStyle = "rgba(37, 99, 235, 0.45)";
    } else {
      ctx.fillStyle = "rgba(30, 41, 59, 0.86)";
    }
    ctx.fill();
    ctx.lineWidth = isHover ? 4 : 2;
    ctx.strokeStyle = isHover
      ? "#7dd3fc"
      : isActive
        ? "rgba(96, 165, 250, 0.85)"
        : "rgba(148, 163, 184, 0.30)";
    ctx.stroke();

    let dynLabel = btn.label;
    let dynIcon = btn.icon;
    if (btn.id === "play") {
      dynIcon = state.playing ? "⏸" : "▶";
      dynLabel = state.playing ? "暂停演示" : "继续演示";
    } else if (btn.id === "explode") {
      dynLabel = `炸开 ${Math.round((state.explode || 0) * 100)}%`;
    } else if (btn.id === "xray") {
      dynLabel = state.xray > 0.15 ? "X光: 开启" : "X光: 关闭";
    } else if (btn.id === "mode") {
      dynLabel = state.sourceMode === "lecture" ? "20m 讲堂" : "轻量卡片";
    }

    ctx.textAlign = "center";
    ctx.fillStyle = "#f8fafc";
    ctx.font = `700 ${Math.round(bh * 0.31)}px -apple-system, "PingFang SC", sans-serif`;
    ctx.fillText(dynIcon, bx + bw * 0.5, by + bh * 0.36);

    ctx.fillStyle = isHover ? "#ffffff" : "#cbd5e1";
    ctx.font = `600 ${Math.round(bh * 0.22)}px -apple-system, "PingFang SC", "Hiragino Sans GB", sans-serif`;
    ctx.fillText(dynLabel, bx + bw * 0.5, by + bh * 0.74);
  }
}

// ============================================================================
// 7. Main WebXR Spatial Player Host (`createWebXrSpatialPlayer`)
// ============================================================================
export function createWebXrSpatialPlayer({ canvas, chapters = [], onUiStateChange = null }) {
  const gl = canvas.getContext("webgl2", {
    alpha: true,
    antialias: true,
    depth: true,
    premultipliedAlpha: true,
    xrCompatible: true,
    powerPreference: "high-performance",
  });
  if (!gl) {
    throw new Error("当前浏览器未启用 WebGL2，无法启动 WebXR 空间渲染管线。");
  }

  const anisoExt =
    gl.getExtension("EXT_texture_filter_anisotropic") ||
    gl.getExtension("WEBKIT_EXT_texture_filter_anisotropic");
  const maxAniso = anisoExt ? Math.min(16, gl.getParameter(anisoExt.MAX_TEXTURE_MAX_ANISOTROPY_EXT)) : 1;

  // Compile programs & upload static meshes
  const pieceProg = compileGlProgram(gl, PIECE_VERT_GLSL, PIECE_FRAG_GLSL);
  const quadProg = compileGlProgram(gl, QUAD_VERT_GLSL, QUAD_FRAG_GLSL);

  const pieceLoc = {
    viewProj: gl.getUniformLocation(pieceProg, "u_viewProj"),
    model: gl.getUniformLocation(pieceProg, "u_model"),
    hext: gl.getUniformLocation(pieceProg, "u_hext"),
    flipWinding: gl.getUniformLocation(pieceProg, "u_flipWinding"),
    eyePos: gl.getUniformLocation(pieceProg, "u_eyePos"),
    alpha: gl.getUniformLocation(pieceProg, "u_alpha"),
    time: gl.getUniformLocation(pieceProg, "u_time"),
    mirrorMorph: gl.getUniformLocation(pieceProg, "u_mirrorMorph"),
    shapeKind: gl.getUniformLocation(pieceProg, "u_shapeKind"),
    glowLvl: gl.getUniformLocation(pieceProg, "u_glowLvl"),
    badge: gl.getUniformLocation(pieceProg, "u_badge"),
    c012: gl.getUniformLocation(pieceProg, "u_c012"),
    c345: gl.getUniformLocation(pieceProg, "u_c345"),
    clipMirror: gl.getUniformLocation(pieceProg, "u_clipMirror"),
    mirrorCtr: gl.getUniformLocation(pieceProg, "u_mirrorCtr"),
    mirrorNormal: gl.getUniformLocation(pieceProg, "u_mirrorNormal"),
    mirrorRad: gl.getUniformLocation(pieceProg, "u_mirrorRad"),
  };

  const quadLoc = {
    viewProj: gl.getUniformLocation(quadProg, "u_viewProj"),
    center: gl.getUniformLocation(quadProg, "u_center"),
    right: gl.getUniformLocation(quadProg, "u_right"),
    up: gl.getUniformLocation(quadProg, "u_up"),
    halfSize: gl.getUniformLocation(quadProg, "u_halfSize"),
    tex: gl.getUniformLocation(quadProg, "u_tex"),
    kind: gl.getUniformLocation(quadProg, "u_kind"),
    activeRowV: gl.getUniformLocation(quadProg, "u_activeRowV"),
    progress: gl.getUniformLocation(quadProg, "u_progress"),
    time: gl.getUniformLocation(quadProg, "u_time"),
    arcMode: gl.getUniformLocation(quadProg, "u_arcMode"),
    accent: gl.getUniformLocation(quadProg, "u_accent"),
  };

  function createPieceVao(floatData) {
    const vao = gl.createVertexArray();
    const vbo = gl.createBuffer();
    gl.bindVertexArray(vao);
    gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
    gl.bufferData(gl.ARRAY_BUFFER, floatData, gl.STATIC_DRAW);
    const stride = 9 * 4;
    gl.enableVertexAttribArray(0);
    gl.vertexAttribPointer(0, 3, gl.FLOAT, false, stride, 0);
    gl.enableVertexAttribArray(1);
    gl.vertexAttribPointer(1, 3, gl.FLOAT, false, stride, 12);
    gl.enableVertexAttribArray(2);
    gl.vertexAttribPointer(2, 2, gl.FLOAT, false, stride, 24);
    gl.enableVertexAttribArray(3);
    gl.vertexAttribPointer(3, 1, gl.FLOAT, false, stride, 32);
    gl.bindVertexArray(null);
    return { vao, count: floatData.length / 9 };
  }

  const boxMesh = createPieceVao(buildBoxMeshData());
  const triPrismUpMesh = createPieceVao(buildRegularPrismMeshData(3, 0));
  const triPrismInvMesh = createPieceVao(buildRegularPrismMeshData(3, Math.PI));
  const pentPrismMesh = createPieceVao(buildRegularPrismMeshData(5, 0));

  const quadData = buildQuadMeshData();
  const quadVao = gl.createVertexArray();
  const quadVbo = gl.createBuffer();
  gl.bindVertexArray(quadVao);
  gl.bindBuffer(gl.ARRAY_BUFFER, quadVbo);
  gl.bufferData(gl.ARRAY_BUFFER, quadData, gl.STATIC_DRAW);
  gl.enableVertexAttribArray(0);
  gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 20, 0);
  gl.enableVertexAttribArray(1);
  gl.vertexAttribPointer(1, 2, gl.FLOAT, false, 20, 12);
  gl.bindVertexArray(null);

  // Create anisotropic mipmapped 2D texture helper
  function createMipTextureFromSource(imgOrCanvas) {
    const tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, imgOrCanvas);
    gl.generateMipmap(gl.TEXTURE_2D);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    if (anisoExt) {
      gl.texParameterf(gl.TEXTURE_2D, anisoExt.TEXTURE_MAX_ANISOTROPY_EXT, maxAniso);
    }
    gl.bindTexture(gl.TEXTURE_2D, null);
    return tex;
  }

  // Render all Calcit vector chapters to crisp 2816x1792 Retina mipmapped GPU textures on demand!
  const deckCardTextures = new Map();
  function getDeckCardTexture(idx) {
    if (deckCardTextures.has(idx)) return deckCardTextures.get(idx);
    const ch = chapters[idx] || chapters[0];
    if (!ch) return null;
    const cardCanvas = renderSceneCardCanvas(
      {
        theme: ch.theme || "paper",
        eyebrow: ch.actLabel || "WebXR 6DoF 空间数学讲堂",
        tagRight: ch.badge || `0${idx + 1}/0${chapters.length}`,
        title: ch.title,
        accent: ch.accent || "#2563eb",
        tokens: Array.isArray(ch.formulaTokens) && ch.formulaTokens.length > 0 ? ch.formulaTokens : null,
        formulaText: ch.formulaText || "",
        formulaCaption: ch.formulaCaption || "",
        rows: (ch.rows || []).map((r, rIdx) => ({
          badge: r.badge || String(rIdx + 1),
          heading: r.heading || r.title || "",
          body: r.body || "",
          meta: r.meta || "",
        })),
        footerLeft: "Vision Pro 原生 90Hz 6DoF 矢量图集渲染 (~40 PPD · 凑近无限清晰)",
        footerRight: `第 ${idx + 1} / ${chapters.length} 幕`,
      },
      2816,
      1792
    );
    const tex = createMipTextureFromSource(cardCanvas);
    deckCardTextures.set(idx, tex);
    return tex;
  }

  // Companion 20.6-min lecture assets (`timeline.lgtl` + `sheets.lgpa` + `voice.m4a`)
  const lectureAssets = {
    available: false,
    loading: false,
    timelineF32: null,
    lgpaDecoded: null,
    sheetTextures: new Map(),
    audioEl: null,
  };

  function getLectureSheetTexture(layerIdx) {
    if (!lectureAssets.lgpaDecoded) return getDeckCardTexture(0);
    const clamped = Math.max(0, Math.min(lectureAssets.lgpaDecoded.layers - 1, layerIdx));
    if (lectureAssets.sheetTextures.has(clamped)) {
      return lectureAssets.sheetTextures.get(clamped);
    }
    const { width, height, data } = lectureAssets.lgpaDecoded;
    const byteLen = width * height * 4;
    const slice = data.subarray(clamped * byteLen, (clamped + 1) * byteLen);
    const tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, width, height, 0, gl.RGBA, gl.UNSIGNED_BYTE, slice);
    gl.generateMipmap(gl.TEXTURE_2D);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    if (anisoExt) {
      gl.texParameterf(gl.TEXTURE_2D, anisoExt.TEXTURE_MAX_ANISOTROPY_EXT, maxAniso);
    }
    gl.bindTexture(gl.TEXTURE_2D, null);
    lectureAssets.sheetTextures.set(clamped, tex);
    return tex;
  }

  // 3D Control Dock dynamic canvas texture (1600x360 Retina)
  const dockCanvas = document.createElement("canvas");
  dockCanvas.width = 1600;
  dockCanvas.height = 360;
  const dockTex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, dockTex);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, dockCanvas.width, dockCanvas.height, 0, gl.RGBA, gl.UNSIGNED_BYTE, null);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  if (anisoExt) {
    gl.texParameterf(gl.TEXTURE_2D, anisoExt.TEXTURE_MAX_ANISOTROPY_EXT, maxAniso);
  }
  gl.bindTexture(gl.TEXTURE_2D, null);
  let lastDockSig = "";

  function syncDockTexture(sigObj) {
    const sig = JSON.stringify(sigObj);
    if (sig === lastDockSig) return;
    lastDockSig = sig;
    renderDockCanvas(dockCanvas, sigObj);
    gl.bindTexture(gl.TEXTURE_2D, dockTex);
    gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, gl.RGBA, gl.UNSIGNED_BYTE, dockCanvas);
    gl.generateMipmap(gl.TEXTURE_2D);
    gl.bindTexture(gl.TEXTURE_2D, null);
  }

  // Runtime state
  const cube = new Cube3x3Model();
  const state = {
    sourceMode: "deck", // "deck" (<50KB pure Calcit/vector) | "lecture" (20.6m voice + lgtl)
    chapterIdx: 0,
    playing: true,
    explode: 0.0,
    xray: 0.0,
    stageDist: 1.02, // intimate 1.02m centered tabletop distance in Vision Pro
    showBackdropInAr: false,
    userYaw: -0.52,
    userPitch: 0.38,
    camOrbitYaw: 0.0,
    camOrbitPitch: 0.06,
    moveQueue: [],
    currentMove: null,
    moveElapsed: 0,
    moveDuration: 0.56,
    chapterPauseTimer: 0,
    completedMovesInCycle: 0,
    totalMovesInCycle: 1,
    lectureFallbackTime: 0,
    xrSupportedAr: false,
    xrSupportedVr: false,
    xrActiveMode: null, // null | "immersive-ar" | "immersive-vr"
    hoveredBtn: null,
    reticleHit: null,
    statusNote: "就绪：支持桌面鼠标拖拽旋转、3D 面板点击，或在 Vision Pro Safari 一键进入 90Hz WebXR 空间体验。",
  };

  // Stage anchor in XR world space (captured from viewer's initial head pose & yaw so it appears right in front!)
  const stageAnchor = {
    initialized: false,
    origin: [0, 1.35, 0],
    yaw: 0,
  };

  function emitUiState() {
    if (typeof onUiStateChange === "function") {
      onUiStateChange({
        sourceMode: state.sourceMode,
        lectureAvailable: lectureAssets.available,
        lectureLoading: lectureAssets.loading,
        chapterIdx: state.chapterIdx,
        chapterCount: chapters.length,
        chapterTitle: chapters[state.chapterIdx]?.title || "",
        playing: state.playing,
        explode: state.explode,
        xray: state.xray,
        stageDist: state.stageDist,
        xrSupportedAr: state.xrSupportedAr,
        xrSupportedVr: state.xrSupportedVr,
        xrActiveMode: state.xrActiveMode,
        showBackdropInAr: state.showBackdropInAr,
        statusNote: state.statusNote,
      });
    }
  }

  let modeRequestId = 0;

  function loadChapter(idx) {
    modeRequestId += 1;
    if (state.sourceMode !== "deck") {
      if (lectureAssets.audioEl) {
        state.lectureFallbackTime = lectureAssets.audioEl.currentTime;
        lectureAssets.audioEl.pause();
      }
      state.sourceMode = "deck";
    }
    const safeIdx = ((idx % Math.max(1, chapters.length)) + chapters.length) % Math.max(1, chapters.length);
    state.chapterIdx = safeIdx;
    const ch = chapters[safeIdx];
    cube.reset();
    if (ch?.setupMoves) {
      cube.applySequenceInstant(ch.setupMoves);
    }
    const moves = parseMovesList(ch?.demoMoves || "R U R' U'");
    state.moveQueue = [...moves];
    state.totalMovesInCycle = Math.max(1, moves.length);
    state.completedMovesInCycle = 0;
    state.currentMove = null;
    state.moveElapsed = 0;
    state.chapterPauseTimer = 0.45;
    state.explode = typeof ch?.explode === "number" ? ch.explode : 0.0;
    state.xray = typeof ch?.xray === "number" ? ch.xray : 0.0;
    getDeckCardTexture(safeIdx);
    emitUiState();
  }

  if (chapters.length > 0) {
    loadChapter(0);
  }

  // Probe WebXR support (`immersive-ar` Mixed Reality & `immersive-vr` Full Dome)
  if (typeof navigator !== "undefined" && navigator.xr && typeof navigator.xr.isSessionSupported === "function") {
    Promise.all([
      navigator.xr.isSessionSupported("immersive-ar").catch(() => false),
      navigator.xr.isSessionSupported("immersive-vr").catch(() => false),
    ]).then(([arOk, vrOk]) => {
      state.xrSupportedAr = Boolean(arOk);
      state.xrSupportedVr = Boolean(vrOk);
      if (arOk || vrOk) {
        state.statusNote = `已检测到 WebXR 硬件支持（AR透视=${arOk ? "支持" : "否"}，VR沉浸=${vrOk ? "支持" : "否"}）— 点击右上角即可进入 90Hz 真 6DoF 空间视图！`;
      }
      emitUiState();
    });
  } else if (typeof window !== "undefined" && !window.isSecureContext) {
    state.statusNote = "提示：当前为非 HTTPS 局域网连接，Vision Pro Safari 需通过 HTTPS 才能启用 navigator.xr（请使用 yarn webxr:https 启动）。";
    emitUiState();
  }

  // Async background probe for optional 20.6-min full lecture companion files (`timeline.lgtl` + `sheets.lgpa` + `voice.m4a`)
  async function tryLoadFullLectureAssets() {
    if (lectureAssets.available || lectureAssets.loading) return lectureAssets.available;
    lectureAssets.loading = true;
    emitUiState();
    try {
      const tlResp = await fetch("./assets/demos/rubiks-tutor-vr/timeline.lgtl");
      if (!tlResp.ok) throw new Error("timeline.lgtl not found");
      const tlBuf = await tlResp.arrayBuffer();
      if (tlBuf.byteLength < 3920) throw new Error("timeline.lgtl too short");
      lectureAssets.timelineF32 = new Float32Array(tlBuf);

      const shResp = await fetch("./assets/demos/rubiks-tutor-vr/sheets.lgpa");
      if (shResp.ok) {
        const shBuf = await shResp.arrayBuffer();
        lectureAssets.lgpaDecoded = decodeLgpaRle(shBuf);
      }

      const audio = new Audio("./assets/demos/rubiks-tutor-vr/voice.m4a");
      audio.preload = "auto";
      audio.crossOrigin = "anonymous";
      lectureAssets.audioEl = audio;
      lectureAssets.available = true;
      lectureAssets.loading = false;
      emitUiState();
      return true;
    } catch {
      lectureAssets.loading = false;
      lectureAssets.available = false;
      emitUiState();
      return false;
    }
  }

  // Kick off silent availability probe for `timeline.lgtl` header
  fetch("./assets/demos/rubiks-tutor-vr/timeline.lgtl", { method: "HEAD" })
    .then((r) => {
      if (r.ok) {
        state.statusNote = "已就绪：内置 <50KB 纯矢量交互卡片模式 + 检测到本地 20.6 分钟完整旁白讲堂资产，可随时一键切换！";
        emitUiState();
      }
    })
    .catch(() => {});

  // Compute current 3D Stage Layout in world meters
  function computeStageGeometry() {
    const base = stageAnchor.initialized ? stageAnchor.origin : [0, 1.32, 0];
    return computeSpatialStageLayout(base, stageAnchor.yaw, state.stageDist);
  }

  // Hit-test a 3D ray against the 3D Spatial Control Dock & 3D Lecture Card formula keycaps!
  function hitTestSpatialUi(rayOrigin, rayDir, stage) {
    const hit = intersectRayPlaneRect(
      rayOrigin,
      rayDir,
      stage.dockCtr,
      stage.dockRight,
      stage.dockUp,
      stage.dockHalf[0],
      stage.dockHalf[1]
    );
    if (hit) {
      if (hit.v >= 0.06 && hit.v <= 0.32 && hit.u >= 0.025 && hit.u <= 0.795) {
        const scrub01 = Math.max(0, Math.min(1, (hit.u - 0.03) / 0.76));
        return { kind: "scrub", scrub01, point: hit.point, t: hit.t };
      }
      if (hit.v >= 0.06 && hit.v <= 0.32 && hit.u >= 0.805 && hit.u <= 0.985) {
        return { kind: "button", buttonId: "backdrop", point: hit.point, t: hit.t };
      }
      for (const btn of DOCK_BUTTON_SLOTS) {
        if (hit.u >= btn.u0 && hit.u <= btn.u1 && hit.v >= btn.v0 && hit.v <= btn.v1) {
          return { kind: "button", buttonId: btn.id, point: hit.point, t: hit.t };
        }
      }
      return { kind: "dock-bg", point: hit.point, t: hit.t };
    }
    if (state.sourceMode === "deck") {
      const ch = chapters[state.chapterIdx];
      const cardHit = hitTestCardInteractive(rayOrigin, rayDir, stage, ch);
      if (cardHit?.kind === "card-token") {
        return cardHit;
      }
    }
    return null;
  }

  function executeAction(actionId, payload = null) {
    if (actionId === "prev") {
      if (state.sourceMode === "lecture" && lectureAssets.available) {
        seekLectureBy(-30);
      } else {
        loadChapter(state.chapterIdx - 1);
      }
    } else if (actionId === "next") {
      if (state.sourceMode === "lecture" && lectureAssets.available) {
        seekLectureBy(30);
      } else {
        loadChapter(state.chapterIdx + 1);
      }
    } else if (actionId === "play") {
      state.playing = !state.playing;
      if (state.sourceMode === "lecture" && lectureAssets.audioEl) {
        if (state.playing) {
          lectureAssets.audioEl.play().catch(() => {});
        } else {
          lectureAssets.audioEl.pause();
        }
      }
      emitUiState();
    } else if (actionId === "explode") {
      state.explode = state.explode < 0.2 ? 0.48 : state.explode < 0.7 ? 0.86 : 0.0;
      emitUiState();
    } else if (actionId === "xray") {
      state.xray = state.xray > 0.2 ? 0.0 : 0.82;
      emitUiState();
    } else if (actionId === "sexy") {
      if (state.sourceMode !== "deck") {
        switchSourceMode("deck");
      }
      const seq = parseMovesList("R U R' U'");
      state.moveQueue.push(...seq);
      state.totalMovesInCycle = Math.max(state.totalMovesInCycle, state.moveQueue.length);
      state.playing = true;
      emitUiState();
    } else if (actionId === "move" && typeof payload === "string") {
      if (state.sourceMode !== "deck") {
        switchSourceMode("deck");
      }
      state.moveQueue.push(...parseMovesList(payload));
      state.playing = true;
      emitUiState();
    } else if (actionId === "mode") {
      switchSourceMode(state.sourceMode === "deck" ? "lecture" : "deck");
    } else if (actionId === "recenter") {
      stageAnchor.initialized = false;
      state.camOrbitYaw = 0;
      state.camOrbitPitch = 0.06;
      emitUiState();
    } else if (actionId === "backdrop") {
      state.showBackdropInAr = !state.showBackdropInAr;
      emitUiState();
    } else if (actionId === "reset-cube") {
      if (state.sourceMode !== "deck") {
        switchSourceMode("deck");
      }
      cube.reset();
      state.moveQueue = [];
      state.currentMove = null;
      state.moveElapsed = 0;
      state.playing = false;
      state.statusNote = "已将 3×3 魔方复原至六面同色初始状态，可自由点击公式胶囊或按键测试单步微操。";
      emitUiState();
    } else if (actionId === "scrub" && typeof payload === "number") {
      const p = Math.max(0, Math.min(1, payload));
      if (state.sourceMode === "lecture" && lectureAssets.timelineF32) {
        const dur = Math.max(1, lectureAssets.timelineF32[2]);
        const targetSec = p * dur;
        state.lectureFallbackTime = targetSec;
        if (lectureAssets.audioEl) {
          lectureAssets.audioEl.currentTime = targetSec;
        }
      } else if (chapters.length > 0) {
        const idx = Math.min(chapters.length - 1, Math.floor(p * chapters.length));
        loadChapter(idx);
      }
    }
  }

  function seekLectureBy(deltaSec) {
    if (!lectureAssets.timelineF32) return;
    const dur = Math.max(1, lectureAssets.timelineF32[2]);
    const cur = lectureAssets.audioEl && !lectureAssets.audioEl.paused
      ? lectureAssets.audioEl.currentTime
      : state.lectureFallbackTime;
    const next = Math.max(0, Math.min(dur, cur + deltaSec));
    state.lectureFallbackTime = next;
    if (lectureAssets.audioEl) {
      lectureAssets.audioEl.currentTime = next;
    }
  }

  async function switchSourceMode(targetMode) {
    const reqId = ++modeRequestId;
    if (targetMode === "lecture") {
      const ok = await tryLoadFullLectureAssets();
      if (reqId !== modeRequestId) return;
      if (!ok) {
        state.statusNote = "未找到本地 20 分钟讲堂伴随资产 (timeline.lgtl)，保持轻量矢量交互卡片模式。";
        emitUiState();
        return;
      }
      state.sourceMode = "lecture";
      state.playing = true;
      if (lectureAssets.audioEl) {
        lectureAssets.audioEl.currentTime = state.lectureFallbackTime;
        lectureAssets.audioEl.play().catch(() => {});
      }
      state.statusNote = "已切换至：20.6 分钟完整中文旁白 + 242 段 3D 魔方编舞实时 90Hz 渲染模式！";
    } else {
      if (lectureAssets.audioEl) {
        state.lectureFallbackTime = lectureAssets.audioEl.currentTime;
        lectureAssets.audioEl.pause();
      }
      state.sourceMode = "deck";
      state.statusNote = "已切换至：<50KB 纯 Calcit 矢量卡片 + 实时 WCA 群论交互沙盒模式。";
    }
    emitUiState();
  }

  // Desktop Mouse & Touch Interaction (Orbit / Spin Cube / Click 3D Dock!)
  const pointerDrag = {
    active: false,
    moved: false,
    mode: "cube", // "cube" | "camera"
    lastX: 0,
    lastY: 0,
  };

  function screenToWorldRay(clientX, clientY, invViewProj) {
    const rect = canvas.getBoundingClientRect();
    const nx = ((clientX - rect.left) / Math.max(1, rect.width)) * 2 - 1;
    const ny = 1 - ((clientY - rect.top) / Math.max(1, rect.height)) * 2;
    const unproj = (z) => {
      const x = invViewProj[0] * nx + invViewProj[4] * ny + invViewProj[8] * z + invViewProj[12];
      const y = invViewProj[1] * nx + invViewProj[5] * ny + invViewProj[9] * z + invViewProj[13];
      const zz = invViewProj[2] * nx + invViewProj[6] * ny + invViewProj[10] * z + invViewProj[14];
      const w = invViewProj[3] * nx + invViewProj[7] * ny + invViewProj[11] * z + invViewProj[15] || 1;
      return [x / w, y / w, zz / w];
    };
    const pNear = unproj(-1);
    const pFar = unproj(1);
    const dx = pFar[0] - pNear[0];
    const dy = pFar[1] - pNear[1];
    const dz = pFar[2] - pNear[2];
    const len = Math.hypot(dx, dy, dz) || 1;
    return { origin: pNear, dir: [dx / len, dy / len, dz / len] };
  }

  const lastDesktopInvVP = mat4Identity();

  canvas.addEventListener("pointerdown", (e) => {
    if (state.xrActiveMode) return;
    pointerDrag.active = true;
    pointerDrag.moved = false;
    pointerDrag.mode = e.shiftKey || e.button === 2 ? "camera" : "cube";
    pointerDrag.lastX = e.clientX;
    pointerDrag.lastY = e.clientY;
    canvas.setPointerCapture(e.pointerId);
  });

  canvas.addEventListener("pointermove", (e) => {
    if (state.xrActiveMode) return;
    const stage = computeStageGeometry();
    const ray = screenToWorldRay(e.clientX, e.clientY, lastDesktopInvVP);
    const uiHit = hitTestSpatialUi(ray.origin, ray.dir, stage);
    state.hoveredBtn = uiHit?.kind === "button" ? uiHit.buttonId : null;
    canvas.style.cursor = uiHit && uiHit.kind !== "dock-bg" ? "pointer" : "grab";

    if (!pointerDrag.active) return;
    const dx = e.clientX - pointerDrag.lastX;
    const dy = e.clientY - pointerDrag.lastY;
    if (Math.hypot(dx, dy) > 3) pointerDrag.moved = true;
    pointerDrag.lastX = e.clientX;
    pointerDrag.lastY = e.clientY;

    if (pointerDrag.mode === "camera") {
      state.camOrbitYaw = Math.max(-0.9, Math.min(0.9, state.camOrbitYaw - dx * 0.004));
      state.camOrbitPitch = Math.max(-0.45, Math.min(0.65, state.camOrbitPitch + dy * 0.004));
    } else {
      state.userYaw += dx * 0.0075;
      state.userPitch = Math.max(-1.35, Math.min(1.35, state.userPitch + dy * 0.0075));
    }
  });

  canvas.addEventListener("pointerup", (e) => {
    if (state.xrActiveMode) return;
    const wasTap = pointerDrag.active && !pointerDrag.moved;
    pointerDrag.active = false;
    if (wasTap) {
      const stage = computeStageGeometry();
      const ray = screenToWorldRay(e.clientX, e.clientY, lastDesktopInvVP);
      const hit = hitTestSpatialUi(ray.origin, ray.dir, stage);
      if (hit?.kind === "button") {
        executeAction(hit.buttonId);
      } else if (hit?.kind === "scrub") {
        executeAction("scrub", hit.scrub01);
      } else if (hit?.kind === "card-token") {
        executeAction("move", hit.moveToken);
      }
    }
  });

  canvas.addEventListener(
    "wheel",
    (e) => {
      if (state.xrActiveMode) return;
      e.preventDefault();
      state.stageDist = Math.max(0.85, Math.min(2.6, state.stageDist + e.deltaY * 0.001));
      emitUiState();
    },
    { passive: false }
  );

  // WebXR Session Management (`immersive-ar` & `immersive-vr`)
  let xrSession = null;
  let xrRefSpace = null;
  const xrPinchDrag = {
    active: false,
    source: null,
    lastDir: null,
  };

  async function enterXr(mode = "immersive-ar") {
    if (!navigator.xr) {
      state.statusNote = "当前浏览器不支持 WebXR（在 Vision Pro Safari 中请使用 HTTPS 地址访问）。";
      emitUiState();
      return;
    }
    if (xrSession) {
      await xrSession.end().catch(() => {});
      return;
    }
    try {
      await gl.makeXRCompatible();
      const session = await navigator.xr.requestSession(mode, {
        optionalFeatures: ["local-floor", "bounded-floor", "hand-tracking", "layers"],
      });
      xrSession = session;
      state.xrActiveMode = mode;
      stageAnchor.initialized = false;

      const maxScale =
        typeof XRWebGLLayer.getNativeFramebufferScaleFactor === "function"
          ? XRWebGLLayer.getNativeFramebufferScaleFactor(session)
          : 1.0;

      const xrLayer = new XRWebGLLayer(session, gl, {
        alpha: true,
        antialias: true,
        depth: true,
        framebufferScaleFactor: Math.max(1.0, maxScale),
      });
      session.updateRenderState({
        baseLayer: xrLayer,
        depthNear: 0.08,
        depthFar: 40.0,
      });

      try {
        xrRefSpace = await session.requestReferenceSpace("local-floor");
      } catch {
        xrRefSpace = await session.requestReferenceSpace("local");
      }

      session.addEventListener("selectstart", (ev) => {
        if (!xrRefSpace) return;
        const rayPose = ev.frame.getPose(ev.inputSource.targetRaySpace, xrRefSpace);
        if (!rayPose) return;
        const ro = [rayPose.transform.position.x, rayPose.transform.position.y, rayPose.transform.position.z];
        const m = rayPose.transform.matrix;
        const rd = [-m[8], -m[9], -m[10]];
        const stage = computeStageGeometry();
        const uiHit = hitTestSpatialUi(ro, rd, stage);
        if (!uiHit) {
          // Pinch anywhere outside UI buttons/tokens to freely spin the Rubik's Cube in 3D mid-air!
          xrPinchDrag.active = true;
          xrPinchDrag.source = ev.inputSource;
          xrPinchDrag.lastDir = rd;
        }
      });

      session.addEventListener("selectend", () => {
        xrPinchDrag.active = false;
        xrPinchDrag.source = null;
        xrPinchDrag.lastDir = null;
      });

      session.addEventListener("select", (ev) => {
        if (!xrRefSpace) return;
        const rayPose = ev.frame.getPose(ev.inputSource.targetRaySpace, xrRefSpace);
        if (!rayPose) return;
        const ro = [rayPose.transform.position.x, rayPose.transform.position.y, rayPose.transform.position.z];
        const m = rayPose.transform.matrix;
        const rd = [-m[8], -m[9], -m[10]];
        const stage = computeStageGeometry();
        const hit = hitTestSpatialUi(ro, rd, stage);
        if (hit?.kind === "button") {
          executeAction(hit.buttonId);
        } else if (hit?.kind === "scrub") {
          executeAction("scrub", hit.scrub01);
        } else if (hit?.kind === "card-token") {
          executeAction("move", hit.moveToken);
        }
      });

      session.addEventListener("end", () => {
        xrSession = null;
        xrRefSpace = null;
        state.xrActiveMode = null;
        stageAnchor.initialized = false;
        state.hoveredBtn = null;
        state.reticleHit = null;
        emitUiState();
        requestAnimationFrame(desktopFrameLoop);
      });

      if (state.sourceMode === "lecture" && state.playing && lectureAssets.audioEl) {
        lectureAssets.audioEl.play().catch(() => {});
      }

      emitUiState();
      session.requestAnimationFrame(xrFrameLoop);
    } catch (err) {
      state.statusNote = `进入 WebXR (${mode}) 失败：${err?.message || err}`;
      emitUiState();
    }
  }

  // Advance kinetic simulation by `dt` seconds and prepare per-frame scene snapshot
  const tmpModel = mat4Identity();
  const tmpView = mat4Identity();
  const tmpProj = mat4Identity();
  const tmpVP = mat4Identity();
  const tmpRefl = mat4Identity();
  const tmpReflModel = mat4Identity();

  function stepSimulationAndEvaluate(dt, nowSec) {
    const ch = chapters[state.chapterIdx] || chapters[0];

    if (state.sourceMode === "lecture" && lectureAssets.timelineF32) {
      let tLecture = state.lectureFallbackTime;
      if (lectureAssets.audioEl && !lectureAssets.audioEl.paused) {
        tLecture = lectureAssets.audioEl.currentTime;
        state.lectureFallbackTime = tLecture;
      } else if (state.playing) {
        const dur = Math.max(1, lectureAssets.timelineF32[2]);
        state.lectureFallbackTime = (state.lectureFallbackTime + dt) % dur;
        tLecture = state.lectureFallbackTime;
      }
      const qUser = quatNormalize(
        quatMul(
          quatAxisAngle(1, 0, 0, state.userPitch - 0.38),
          quatAxisAngle(0, 1, 0, state.userYaw + 0.52)
        )
      );
      const evalRes = evaluateLgtlTimelineFrame(
        lectureAssets.timelineF32,
        tLecture,
        qUser,
        state.explode,
        0.4 + state.xray * 1.1
      );
      if (evalRes) {
        const mm = Math.floor(tLecture / 60);
        const ss = Math.floor(tLecture % 60);
        const totM = Math.floor(evalRes.totalDur / 60);
        const totS = Math.floor(evalRes.totalDur % 60);
        return {
          pieces: evalRes.pieces,
          cardTex: getLectureSheetTexture(evalRes.sheetLayer),
          vTop: evalRes.vTop,
          vBot: evalRes.vBot,
          progress01: evalRes.progress01,
          mirrorWeight: evalRes.mirrorWeight,
          arcMode: evalRes.arcMode,
          qGlobal: evalRes.qGlobal,
          timeLabel: `讲堂 ${String(mm).padStart(2, "0")}:${String(ss).padStart(2, "0")} / ${totM}:${String(totS).padStart(2, "0")}`,
          nowSec,
        };
      }
    }

    // Default Mode A: Pure-Vector <50KB Calcit Interactive Deck!
    if (state.playing) {
      if (state.currentMove) {
        state.moveElapsed += dt;
        if (state.moveElapsed >= state.moveDuration) {
          cube.applyMoveInstant(state.currentMove);
          state.currentMove = null;
          state.moveElapsed = 0;
          state.completedMovesInCycle += 1;
        }
      } else if (state.moveQueue.length > 0) {
        if (state.chapterPauseTimer > 0) {
          state.chapterPauseTimer -= dt;
        } else {
          state.currentMove = state.moveQueue.shift();
          state.moveElapsed = 0;
        }
      } else {
        // Refill chapter demonstration loop after brief pause
        state.chapterPauseTimer += dt;
        if (state.chapterPauseTimer >= 1.8) {
          cube.reset();
          if (ch?.setupMoves) cube.applySequenceInstant(ch.setupMoves);
          const moves = parseMovesList(ch?.demoMoves || "R U R' U'");
          state.moveQueue = [...moves];
          state.totalMovesInCycle = Math.max(1, moves.length);
          state.completedMovesInCycle = 0;
          state.chapterPauseTimer = 0;
        }
      }
    }

    const gentleAutoSpin = state.playing && !pointerDrag.active && !xrPinchDrag.active ? Math.sin(nowSec * 0.45) * 0.08 : 0;
    const qGlobal = quatNormalize(
      quatMul(
        quatAxisAngle(1, 0, 0, state.userPitch),
        quatAxisAngle(0, 1, 0, state.userYaw + gentleAutoSpin)
      )
    );

    const activeAngle = state.currentMove
      ? state.currentMove.angle * smootherstep01(state.moveElapsed / state.moveDuration)
      : 0;

    const pieces = cube.buildRenderPieces({
      globalQuat: qGlobal,
      activeMove: state.currentMove,
      activeAngle,
      explode: state.explode,
      xray: state.xray,
      spotlightMode: ch?.spotlightMode || "all",
    });

    // Synchronize active row highlight [0..2] with move sequence progress
    const cycleFrac =
      (state.completedMovesInCycle + (state.currentMove ? state.moveElapsed / state.moveDuration : 0)) /
      Math.max(1, state.totalMovesInCycle);
    const activeRowIdx = Math.min(2, Math.floor(cycleFrac * 3));
    const rowTops = [0.422, 0.600, 0.778];
    const rowBots = [0.576, 0.754, 0.932];

    return {
      pieces,
      cardTex: getDeckCardTexture(state.chapterIdx),
      vTop: rowTops[activeRowIdx],
      vBot: rowBots[activeRowIdx],
      progress01: (state.chapterIdx + Math.min(0.99, cycleFrac)) / Math.max(1, chapters.length),
      mirrorWeight: typeof ch?.mirrorWeight === "number" ? ch.mirrorWeight : 0.88,
      arcMode: typeof ch?.arcMode === "number" ? ch.arcMode : 1,
      qGlobal,
      timeLabel: `交互卡片 ${state.chapterIdx + 1}/${chapters.length}`,
      nowSec,
    };
  }

  // Render one eye/camera view
  function renderView(viewProj, eyePos, stage, snap, drawOpaqueStudio) {
    // 1. Optional Studio Workbench Floor (opaque studio mode or desktop)
    gl.enable(gl.DEPTH_TEST);
    gl.depthFunc(gl.LEQUAL);
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);

    if (drawOpaqueStudio) {
      gl.useProgram(quadProg);
      gl.bindVertexArray(quadVao);
      gl.uniformMatrix4fv(quadLoc.viewProj, false, viewProj);
      gl.uniform3fv(quadLoc.center, stage.tableCtr);
      gl.uniform3fv(quadLoc.right, stage.tableRight);
      gl.uniform3fv(quadLoc.up, stage.tableUp);
      gl.uniform2fv(quadLoc.halfSize, stage.tableHalf);
      gl.uniform1i(quadLoc.kind, 4);
      gl.drawArrays(gl.TRIANGLES, 0, 6);
    }

    // 2. 3D Floating Retina Lecture Card
    if (snap.cardTex) {
      gl.useProgram(quadProg);
      gl.bindVertexArray(quadVao);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, snap.cardTex);
      gl.uniform1i(quadLoc.tex, 0);
      gl.uniformMatrix4fv(quadLoc.viewProj, false, viewProj);
      gl.uniform3fv(quadLoc.center, stage.cardCtr);
      gl.uniform3fv(quadLoc.right, stage.cardRight);
      gl.uniform3fv(quadLoc.up, stage.cardUp);
      gl.uniform2fv(quadLoc.halfSize, stage.cardHalf);
      gl.uniform1i(quadLoc.kind, 0);
      gl.uniform2f(quadLoc.activeRowV, snap.vTop, snap.vBot);
      gl.uniform1f(quadLoc.progress, snap.progress01);
      gl.uniform1f(quadLoc.time, snap.nowSec);
      gl.drawArrays(gl.TRIANGLES, 0, 6);
    }

    // 3. 3D Spatial Control Dock
    gl.useProgram(quadProg);
    gl.bindVertexArray(quadVao);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, dockTex);
    gl.uniform1i(quadLoc.tex, 0);
    gl.uniformMatrix4fv(quadLoc.viewProj, false, viewProj);
    gl.uniform3fv(quadLoc.center, stage.dockCtr);
    gl.uniform3fv(quadLoc.right, stage.dockRight);
    gl.uniform3fv(quadLoc.up, stage.dockUp);
    gl.uniform2fv(quadLoc.halfSize, stage.dockHalf);
    gl.uniform1i(quadLoc.kind, 1);
    gl.drawArrays(gl.TRIANGLES, 0, 6);

    // 4. Rear-Inspection Mirror Disc + True Planar-Reflected 3D Puzzle!
    if (snap.mirrorWeight > 0.05) {
      // Disable depth writes for the mirror backing so it never depth-occludes reflected virtual pieces behind the plane!
      gl.depthMask(false);
      gl.useProgram(quadProg);
      gl.bindVertexArray(quadVao);
      gl.uniformMatrix4fv(quadLoc.viewProj, false, viewProj);
      gl.uniform3fv(quadLoc.center, stage.mirrorCtr);
      gl.uniform3fv(quadLoc.right, stage.mirrorRight);
      gl.uniform3fv(quadLoc.up, stage.mirrorUp);
      gl.uniform2f(quadLoc.halfSize, stage.mirrorRad, stage.mirrorRad);
      gl.uniform1i(quadLoc.kind, 2);
      gl.uniform1f(quadLoc.progress, snap.mirrorWeight);
      gl.drawArrays(gl.TRIANGLES, 0, 6);
      gl.depthMask(true);

      // Reflected opaque pieces clipped cleanly through the projected mirror disc
      mat4PlanarReflection(tmpRefl, stage.mirrorCtr, stage.mirrorNormal);
      drawPuzzlePieces(viewProj, eyePos, stage, snap, true, tmpRefl);
    }

    // 5. Primary 3D Puzzle (Opaque pieces with hardware Z-buffer, then back-to-front sorted X-Ray translucent pieces!)
    drawPuzzlePieces(viewProj, eyePos, stage, snap, false, null);

    // 6. 3D Holographic Cycle Trajectory Ring around active face
    if (snap.arcMode > 0) {
      const ringSpecs = {
        1: { n: [1, 0, 0], off: 1.04, r: 1.62, col: [0.16, 0.86, 0.78] },
        2: { n: [0.45, 0.82, 0.35], off: 1.22, r: 1.18, col: [0.98, 0.74, 0.16] },
        3: { n: [0, 0, 1], off: 1.06, r: 1.64, col: [0.64, 0.38, 0.98] },
        4: { n: [0, 1, 0], off: 0.0, r: 2.06, col: [0.96, 0.30, 0.40] },
        5: { n: [1, 0, 0], off: 0.38, r: 1.82, col: [0.98, 0.28, 0.44] },
        6: { n: [0, 0, 1], off: 1.34, r: 1.15, col: [0.98, 0.74, 0.18] },
      };
      const rs = ringSpecs[snap.arcMode] || ringSpecs[1];
      const nl = Math.hypot(rs.n[0], rs.n[1], rs.n[2]) || 1;
      const nLoc = [rs.n[0] / nl, rs.n[1] / nl, rs.n[2] / nl];
      const nWorld = quatRotVec3(snap.qGlobal, nLoc);
      const refUp = Math.abs(nWorld[1]) > 0.9 ? [1, 0, 0] : [0, 1, 0];
      let rx = refUp[1] * nWorld[2] - refUp[2] * nWorld[1];
      let ry = refUp[2] * nWorld[0] - refUp[0] * nWorld[2];
      let rz = refUp[0] * nWorld[1] - refUp[1] * nWorld[0];
      const rn = Math.hypot(rx, ry, rz) || 1;
      rx /= rn; ry /= rn; rz /= rn;
      const ux = nWorld[1] * rz - nWorld[2] * ry;
      const uy = nWorld[2] * rx - nWorld[0] * rz;
      const uz = nWorld[0] * ry - nWorld[1] * rx;
      const ringCtr = [
        stage.puzzleCtr[0] + nWorld[0] * (rs.off * stage.unitM),
        stage.puzzleCtr[1] + nWorld[1] * (rs.off * stage.unitM),
        stage.puzzleCtr[2] + nWorld[2] * (rs.off * stage.unitM),
      ];
      const radM = (rs.r / 0.82) * stage.unitM;

      gl.depthMask(false);
      gl.useProgram(quadProg);
      gl.bindVertexArray(quadVao);
      gl.uniformMatrix4fv(quadLoc.viewProj, false, viewProj);
      gl.uniform3fv(quadLoc.center, ringCtr);
      gl.uniform3f(quadLoc.right, rx, ry, rz);
      gl.uniform3f(quadLoc.up, ux, uy, uz);
      gl.uniform2f(quadLoc.halfSize, radM, radM);
      gl.uniform1i(quadLoc.kind, 3);
      gl.uniform1i(quadLoc.arcMode, snap.arcMode);
      gl.uniform1f(quadLoc.time, snap.nowSec);
      gl.uniform3fv(quadLoc.accent, rs.col);
      gl.drawArrays(gl.TRIANGLES, 0, 6);
      gl.depthMask(true);
    }

    // 7. Gaze / Pinch 3D Reticle Dot on Dock in WebXR
    if (state.reticleHit) {
      gl.disable(gl.DEPTH_TEST);
      gl.useProgram(quadProg);
      gl.bindVertexArray(quadVao);
      gl.uniformMatrix4fv(quadLoc.viewProj, false, viewProj);
      gl.uniform3fv(quadLoc.center, state.reticleHit);
      gl.uniform3fv(quadLoc.right, stage.dockRight);
      gl.uniform3fv(quadLoc.up, stage.dockUp);
      gl.uniform2f(quadLoc.halfSize, 0.014, 0.014);
      gl.uniform1i(quadLoc.kind, 5);
      gl.uniform3f(quadLoc.accent, 0.35, 0.86, 1.0);
      gl.drawArrays(gl.TRIANGLES, 0, 6);
      gl.enable(gl.DEPTH_TEST);
    }
  }

  function drawPuzzlePieces(viewProj, eyePos, stage, snap, isReflected, reflMat) {
    gl.useProgram(pieceProg);
    gl.uniformMatrix4fv(pieceLoc.viewProj, false, viewProj);
    gl.uniform3fv(pieceLoc.eyePos, eyePos);
    gl.uniform1f(pieceLoc.time, snap.nowSec);
    gl.uniform1i(pieceLoc.clipMirror, isReflected ? 1 : 0);
    gl.uniform3fv(pieceLoc.mirrorCtr, stage.mirrorCtr);
    gl.uniform3fv(pieceLoc.mirrorNormal, stage.mirrorNormal);
    gl.uniform1f(pieceLoc.mirrorRad, stage.mirrorRad);
    gl.uniform1f(pieceLoc.flipWinding, isReflected ? -1.0 : 1.0);

    gl.enable(gl.CULL_FACE);
    gl.cullFace(isReflected ? gl.FRONT : gl.BACK);

    const u = stage.unitM;
    const opaqueList = [];
    const transList = [];

    for (const p of snap.pieces) {
      const wx = stage.puzzleCtr[0] + p.pos[0] * u;
      const wy = stage.puzzleCtr[1] + p.pos[1] * u;
      const wz = stage.puzzleCtr[2] + p.pos[2] * u;
      if (p.alpha >= 0.90) {
        opaqueList.push({ p, wx, wy, wz });
      } else if (!isReflected) {
        const dx = wx - eyePos[0], dy = wy - eyePos[1], dz = wz - eyePos[2];
        transList.push({ p, wx, wy, wz, dist2: dx * dx + dy * dy + dz * dz });
      }
    }

    const drawItem = (item) => {
      const { p, wx, wy, wz } = item;
      const mesh =
        p.shapeKind === 3
          ? (p.badge === 1 ? triPrismInvMesh : triPrismUpMesh)
          : p.shapeKind === 4
            ? pentPrismMesh
            : boxMesh;
      gl.bindVertexArray(mesh.vao);

      mat4FromTrs(tmpModel, [wx, wy, wz], p.quat, [1, 1, 1]);
      const finalModel = isReflected ? mat4Multiply(tmpReflModel, reflMat, tmpModel) : tmpModel;

      gl.uniformMatrix4fv(pieceLoc.model, false, finalModel);
      gl.uniform3f(pieceLoc.hext, p.hext[0] * u, p.hext[1] * u, p.hext[2] * u);
      gl.uniform1f(pieceLoc.alpha, isReflected ? p.alpha * snap.mirrorWeight : p.alpha);
      gl.uniform1f(pieceLoc.mirrorMorph, p.mirrorMorph);
      gl.uniform1i(pieceLoc.shapeKind, p.shapeKind);
      gl.uniform1i(pieceLoc.glowLvl, p.glowLvl);
      gl.uniform1i(pieceLoc.badge, p.badge);
      gl.uniform1i(pieceLoc.c012, p.c012);
      gl.uniform1i(pieceLoc.c345, p.c345);
      gl.drawArrays(gl.TRIANGLES, 0, mesh.count);
    };

    // Pass A: Opaque pieces with depth writes ON
    gl.depthMask(true);
    for (const item of opaqueList) {
      drawItem(item);
    }

    // Pass B: Back-to-front depth-sorted X-Ray glass pieces
    if (transList.length > 0) {
      transList.sort((a, b) => b.dist2 - a.dist2);
      gl.depthMask(false);
      for (const item of transList) {
        drawItem(item);
      }
      gl.depthMask(true);
    }

    gl.disable(gl.CULL_FACE);
    gl.bindVertexArray(null);
  }

  // Animation Loops: Desktop `requestAnimationFrame` & Vision Pro 90Hz `XRSession.requestAnimationFrame`
  let lastFrameMs = performance.now();
  let disposed = false;

  function desktopFrameLoop(nowMs) {
    if (disposed || xrSession) return;
    const dt = Math.min(0.08, Math.max(0.001, (nowMs - lastFrameMs) * 0.001));
    lastFrameMs = nowMs;

    const dpr = Math.min(window.devicePixelRatio || 1, 2.5);
    const w = Math.max(2, Math.floor(canvas.clientWidth * dpr));
    const h = Math.max(2, Math.floor(canvas.clientHeight * dpr));
    if (canvas.width !== w || canvas.height !== h) {
      canvas.width = w;
      canvas.height = h;
    }

    stageAnchor.initialized = true;
    stageAnchor.origin = [0, 1.32, 0];
    stageAnchor.yaw = 0;

    const snap = stepSimulationAndEvaluate(dt, nowMs * 0.001);
    syncDockTexture({
      playing: state.playing,
      explode: state.explode,
      xray: state.xray,
      sourceMode: state.sourceMode,
      hoveredBtn: state.hoveredBtn,
      progress01: snap.progress01,
      timeLabel: snap.timeLabel,
    });

    const stage = computeStageGeometry();
    const camR = state.stageDist;
    const eye = [
      Math.sin(state.camOrbitYaw) * camR,
      1.32 + Math.sin(state.camOrbitPitch) * 0.55,
      (Math.cos(state.camOrbitYaw) - 1) * camR,
    ];
    const target = [0, 1.24, -state.stageDist];
    mat4LookAt(tmpView, eye, target, [0, 1, 0]);
    mat4Perspective(tmpProj, (50 * Math.PI) / 180, w / h, 0.08, 40.0);
    mat4Multiply(tmpVP, tmpProj, tmpView);
    mat4Invert(lastDesktopInvVP, tmpVP);

    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.viewport(0, 0, w, h);
    gl.clearColor(0.032, 0.044, 0.072, 1.0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);

    renderView(tmpVP, eye, stage, snap, true);
    requestAnimationFrame(desktopFrameLoop);
  }

  function xrFrameLoop(nowMs, xrFrame) {
    if (disposed || !xrSession) return;
    xrSession.requestAnimationFrame(xrFrameLoop);

    const dt = Math.min(0.05, Math.max(0.001, (nowMs - lastFrameMs) * 0.001));
    lastFrameMs = nowMs;
    if (!xrRefSpace) return;

    const pose = xrFrame.getViewerPose(xrRefSpace);
    if (!pose) return;

    // Anchor the 3D stage directly in front of the user's comfortable initial head pose on first XR frame!
    if (!stageAnchor.initialized) {
      const p = pose.transform.position;
      const m = pose.transform.matrix;
      const fwdX = -m[8];
      const fwdZ = -m[10];
      stageAnchor.origin = [p.x, p.y, p.z];
      stageAnchor.yaw = Math.atan2(-fwdX, -fwdZ);
      stageAnchor.initialized = true;
    }

    const stage = computeStageGeometry();

    // Update Vision Pro gaze / pinch hover & 3D cube pinch-drag across inputSources
    let hovered = null;
    let reticle = null;
    for (const src of xrSession.inputSources) {
      if (!src.targetRaySpace) continue;
      const rayPose = xrFrame.getPose(src.targetRaySpace, xrRefSpace);
      if (!rayPose) continue;
      const ro = [rayPose.transform.position.x, rayPose.transform.position.y, rayPose.transform.position.z];
      const m = rayPose.transform.matrix;
      const rd = [-m[8], -m[9], -m[10]];

      if (xrPinchDrag.active && xrPinchDrag.source === src && xrPinchDrag.lastDir) {
        const { dRight, dUp } = projectRayDeltaToStageAxes(rd, xrPinchDrag.lastDir, stage);
        state.userYaw += dRight * 3.4;
        state.userPitch = Math.max(-1.35, Math.min(1.35, state.userPitch - dUp * 3.4));
        xrPinchDrag.lastDir = rd;
      }

      const hit = hitTestSpatialUi(ro, rd, stage);
      if (hit) {
        reticle = [
          hit.point[0] - rd[0] * 0.004,
          hit.point[1] - rd[1] * 0.004,
          hit.point[2] - rd[2] * 0.004,
        ];
        if (hit.kind === "button") {
          hovered = hit.buttonId;
          break;
        }
        if (hit.kind === "card-token") {
          break;
        }
      }
    }
    state.hoveredBtn = hovered;
    state.reticleHit = reticle;

    const snap = stepSimulationAndEvaluate(dt, nowMs * 0.001);
    syncDockTexture({
      playing: state.playing,
      explode: state.explode,
      xray: state.xray,
      sourceMode: state.sourceMode,
      hoveredBtn: state.hoveredBtn,
      progress01: snap.progress01,
      timeLabel: snap.timeLabel,
    });

    const baseLayer = xrSession.renderState.baseLayer;
    gl.bindFramebuffer(gl.FRAMEBUFFER, baseLayer.framebuffer);

    const isPassthroughAr = state.xrActiveMode === "immersive-ar" && !state.showBackdropInAr;
    if (isPassthroughAr) {
      // Transparent alpha = 0 clear so Vision Pro shows the user's real room!
      gl.clearColor(0.0, 0.0, 0.0, 0.0);
    } else {
      gl.clearColor(0.024, 0.034, 0.056, 1.0);
    }
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);

    for (const view of pose.views) {
      const vp = baseLayer.getViewport(view);
      gl.viewport(vp.x, vp.y, vp.width, vp.height);
      mat4Multiply(tmpVP, view.projectionMatrix, view.transform.inverse.matrix);
      const ep = view.transform.position;
      renderView(tmpVP, [ep.x, ep.y, ep.z], stage, snap, !isPassthroughAr);
    }
  }

  requestAnimationFrame(desktopFrameLoop);
  emitUiState();

  return {
    enterXr,
    executeAction,
    selectChapter: (idx) => loadChapter(idx),
    switchSourceMode,
    setStageDist: (d) => {
      state.stageDist = Math.max(0.85, Math.min(2.6, Number(d) || 1.28));
      emitUiState();
    },
    setExplode: (v) => {
      state.explode = Math.max(0, Math.min(1, Number(v) || 0));
      emitUiState();
    },
    setXray: (v) => {
      state.xray = Math.max(0, Math.min(1, Number(v) || 0));
      emitUiState();
    },
    toggleArBackdrop: () => {
      state.showBackdropInAr = !state.showBackdropInAr;
      emitUiState();
    },
    updateChapters: (nextChapters) => {
      if (Array.isArray(nextChapters) && nextChapters.length > 0) {
        chapters.splice(0, chapters.length, ...nextChapters);
        for (const tex of deckCardTextures.values()) {
          gl.deleteTexture(tex);
        }
        deckCardTextures.clear();
        loadChapter(Math.min(state.chapterIdx, chapters.length - 1));
      }
    },
    dispose: () => {
      disposed = true;
      if (lectureAssets.audioEl) lectureAssets.audioEl.pause();
      if (xrSession) xrSession.end().catch(() => {});
    },
  };
}

let activeMountedPlayer = null;

export function mountWebXrSpatialApp(chaptersInput, onEvent = null) {
  const chapters = Array.isArray(chaptersInput) ? [...chaptersInput] : [];
  if (activeMountedPlayer) {
    activeMountedPlayer.updateChapters(chapters);
    return activeMountedPlayer;
  }

  const canvas = document.getElementById("webxr-canvas");
  if (!canvas) {
    throw new Error("Missing #webxr-canvas element in webxr.html");
  }

  const elStatus = document.getElementById("xr-status-banner");
  const btnEnterAr = document.getElementById("btn-enter-ar");
  const btnEnterVr = document.getElementById("btn-enter-vr");
  const btnModeDeck = document.getElementById("btn-mode-deck");
  const btnModeLecture = document.getElementById("btn-mode-lecture");
  const btnPlay = document.getElementById("btn-play-toggle");
  const btnRecenter = document.getElementById("btn-recenter");
  const btnResetCube = document.getElementById("btn-reset-cube");
  const chapterListEl = document.getElementById("chapter-pills");
  const sliderExplode = document.getElementById("slider-explode");
  const valExplode = document.getElementById("val-explode");
  const sliderXray = document.getElementById("slider-xray");
  const valXray = document.getElementById("val-xray");
  const sliderDist = document.getElementById("slider-dist");
  const valDist = document.getElementById("val-dist");

  const notifyCalcit = (tag) => {
    if (typeof onEvent === "function") onEvent(tag);
  };

  let player = null;

  function renderChapterPills(activeIdx) {
    if (!chapterListEl) return;
    chapterListEl.innerHTML = "";
    chapters.forEach((ch, idx) => {
      const b = document.createElement("button");
      b.type = "button";
      b.className = "xr-pill" + (idx === activeIdx ? " active" : "");
      b.textContent = `${idx + 1}. ${ch.shortTitle || ch.title}`;
      b.addEventListener("click", () => {
        player?.switchSourceMode("deck");
        player?.selectChapter(idx);
        notifyCalcit(`chapter:${ch.id || idx}`);
      });
      chapterListEl.appendChild(b);
    });
  }

  player = createWebXrSpatialPlayer({
    canvas,
    chapters,
    onUiStateChange: (ui) => {
      if (elStatus) elStatus.textContent = ui.statusNote || "";
      if (btnEnterAr) {
        btnEnterAr.disabled = false;
        btnEnterAr.classList.toggle("ready", Boolean(ui.xrSupportedAr));
        btnEnterAr.textContent =
          ui.xrActiveMode === "immersive-ar"
            ? "退出混合现实 AR"
            : ui.xrSupportedAr
              ? "进入混合现实 AR (透视房间 · 推荐)"
              : "尝试混合现实 AR (需 Vision Pro HTTPS)";
      }
      if (btnEnterVr) {
        btnEnterVr.disabled = false;
        btnEnterVr.classList.toggle("ready", Boolean(ui.xrSupportedVr));
        btnEnterVr.textContent =
          ui.xrActiveMode === "immersive-vr"
            ? "退出沉浸暗场 VR"
            : ui.xrSupportedVr
              ? "进入沉浸暗场 VR (90Hz 剧院穹顶)"
              : "尝试沉浸暗场 VR (需 Vision Pro HTTPS)";
      }
      if (btnModeDeck) btnModeDeck.classList.toggle("active", ui.sourceMode === "deck");
      if (btnModeLecture) {
        btnModeLecture.classList.toggle("active", ui.sourceMode === "lecture");
        if (ui.lectureLoading) btnModeLecture.textContent = "加载 20m 讲堂中...";
        else btnModeLecture.textContent = "20.6m 全程语音讲堂 (~21MB)";
      }
      if (btnPlay) btnPlay.textContent = ui.playing ? "⏸ 暂停演示" : "▶ 继续演示";
      if (sliderExplode && document.activeElement !== sliderExplode) {
        sliderExplode.value = String(Math.round(ui.explode * 100));
      }
      if (valExplode) valExplode.textContent = `${Math.round(ui.explode * 100)}%`;
      if (sliderXray && document.activeElement !== sliderXray) {
        sliderXray.value = String(Math.round(ui.xray * 100));
      }
      if (valXray) valXray.textContent = `${Math.round(ui.xray * 100)}%`;
      if (sliderDist && document.activeElement !== sliderDist) {
        sliderDist.value = String(Math.round(ui.stageDist * 100));
      }
      if (valDist) valDist.textContent = `${ui.stageDist.toFixed(2)}m`;
      renderChapterPills(ui.chapterIdx);
    },
  });

  renderChapterPills(0);

  btnEnterAr?.addEventListener("click", () => {
    notifyCalcit("enter-ar");
    player.enterXr("immersive-ar");
  });
  btnEnterVr?.addEventListener("click", () => {
    notifyCalcit("enter-vr");
    player.enterXr("immersive-vr");
  });
  btnModeDeck?.addEventListener("click", () => {
    notifyCalcit("mode-deck");
    player.switchSourceMode("deck");
  });
  btnModeLecture?.addEventListener("click", () => {
    notifyCalcit("mode-lecture");
    player.switchSourceMode("lecture");
  });
  btnPlay?.addEventListener("click", () => {
    notifyCalcit("toggle-play");
    player.executeAction("play");
  });
  btnRecenter?.addEventListener("click", () => {
    notifyCalcit("recenter");
    player.executeAction("recenter");
  });
  btnResetCube?.addEventListener("click", () => {
    notifyCalcit("reset-cube");
    player.executeAction("reset-cube");
  });

  window.addEventListener("keydown", (e) => {
    const tag = document.activeElement?.tagName;
    if (tag === "INPUT" || tag === "TEXTAREA" || e.metaKey || e.ctrlKey || e.altKey) return;
    const keyUpper = e.key.toUpperCase();
    if ("RUFLDB".includes(keyUpper) && keyUpper.length === 1) {
      e.preventDefault();
      const mv = e.shiftKey ? `${keyUpper}'` : keyUpper;
      notifyCalcit(`move:${mv}`);
      player.executeAction("move", mv);
    } else if (e.key === " ") {
      e.preventDefault();
      player.executeAction("play");
    } else if (e.key === "ArrowLeft") {
      e.preventDefault();
      player.executeAction("prev");
    } else if (e.key === "ArrowRight") {
      e.preventDefault();
      player.executeAction("next");
    } else if (keyUpper === "E") {
      player.executeAction("explode");
    } else if (keyUpper === "X") {
      player.executeAction("xray");
    }
  });

  sliderExplode?.addEventListener("input", () => {
    player.setExplode(Number(sliderExplode.value) / 100);
  });
  sliderXray?.addEventListener("input", () => {
    player.setXray(Number(sliderXray.value) / 100);
  });
  sliderDist?.addEventListener("input", () => {
    player.setStageDist(Number(sliderDist.value) / 100);
  });

  document.querySelectorAll("[data-wca-move]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const mv = btn.getAttribute("data-wca-move");
      if (mv) {
        notifyCalcit(`move:${mv}`);
        player.executeAction("move", mv);
      }
    });
  });

  activeMountedPlayer = player;
  return player;
}

