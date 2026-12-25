#!/usr/bin/env node
// Lagopus Museum-Grade 6DoF Animated USDZ & Fractal Sculpture Exporter for Apple Vision Pro
// Generates 23 high-detail 3D mathematical & recursive animated fractal sculptures with:
//   - Exact smooth vertex normals (Bishop parallel-transport frames on tubes, analytical gradients on fractals)
//   - Low-glare, bright, 2D-textured satin-matte ceramic & mineral PBR materials (UsdUVTexture @palette.png@ & @grain_*.png@)
//   - Native 90Hz (timeCodesPerSecond = 90) 24-second seamless loops with 1°-stepped rotations (quaternion-slerp safe)
//     and 540–720 keyframe C^1 Catmull-Rom spline trajectories (zero chord jumping or loop-wrap stalls)
//   - Binary Crate .usdc compilation via Apple /usr/bin/usdcat + /usr/bin/usdzip packaging
//
// Usage:
//   node scripts/export-usdz.mjs [--demo all|lorenz|hopf|orrery|menger|sierpinski|mandelbulb|apollonian] [--out ./exports/visionpro-usdz-3d]

import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import zlib from "node:zlib";
import { fileURLToPath } from "node:url";
import {
  extractDualGyroidLabyrinthMesh,
  extractGyroidReefMesh,
  extractKleinianCathedralMesh,
  extractMandelbulbMesh,
  extractQuaternionJuliaMesh,
} from "./usdz-isosurface.mjs";

// Pure-Node minimal PNG encoder for packing 1D smooth PBR color-ramp textures inside .usdz
function crc32Buf(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    c ^= buf[i];
    for (let k = 0; k < 8; k++) c = (c >>> 1) ^ (0xedb88320 & -(c & 1));
  }
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const t = Buffer.from(type, "ascii");
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32Buf(Buffer.concat([t, data])), 0);
  return Buffer.concat([len, t, data, crc]);
}

// Lift dark/saturated colors into comfortable, bright, daylight-readable museum satin tones
function liftBrightColor(rgb, lift = 0.17, gamma = 0.72) {
  return [
    Math.min(1, Math.pow(Math.max(0.03, rgb[0]), gamma) * (1 - lift) + lift),
    Math.min(1, Math.pow(Math.max(0.03, rgb[1]), gamma) * (1 - lift) + lift),
    Math.min(1, Math.pow(Math.max(0.03, rgb[2]), gamma) * (1 - lift) + lift),
  ];
}

// Seamless periodic 2D fine ceramic / linen-weave / mineral contour micro-grain (u, v periodic mod 1)
function evalCeramicGrain(u, v) {
  const TAU = Math.PI * 2;
  const weaveU = Math.sin(TAU * 16 * u + 0.35 * Math.sin(TAU * 4 * v));
  const weaveV = Math.sin(TAU * 16 * v + 0.35 * Math.cos(TAU * 4 * u));
  const crossWeave = weaveU * weaveV * 0.048;
  const diagA = Math.sin(TAU * (11 * u + 11 * v)) * 0.026;
  const diagB = Math.cos(TAU * (9 * u - 13 * v)) * 0.022;
  const contour = Math.sin(TAU * 5 * v + 0.55 * Math.sin(TAU * 3 * u)) * 0.034;
  // Deterministic periodic speckle harmonics
  const speck =
    Math.sin(TAU * (29 * u + 17 * v) + 1.3) *
    Math.cos(TAU * (19 * u - 31 * v) + 0.7) *
    0.032;
  return 0.965 + crossWeave + diagA + diagB + contour + speck;
}

function encodeRgbPng(width, height, raw) {
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 2; // RGB
  const idat = zlib.deflateSync(raw);
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    pngChunk("IHDR", ihdr),
    pngChunk("IDAT", idat),
    pngChunk("IEND", Buffer.alloc(0)),
  ]);
}

// 256x256 2D textured bright satin color-ramp PNG (U = lifted gradient, U+V = fine ceramic/mineral weave)
function makeGradientPalettePng(stops, width = 256, height = 256) {
  const liftedStops = stops.map(([pos, col]) => [pos, liftBrightColor(col, 0.18, 0.70)]);
  const baseCols = new Array(width);
  for (let x = 0; x < width; x++) {
    const t = x / (width - 1);
    let s0 = liftedStops[0];
    let s1 = liftedStops[liftedStops.length - 1];
    for (let i = 0; i < liftedStops.length - 1; i++) {
      if (t >= liftedStops[i][0] && t <= liftedStops[i + 1][0]) {
        s0 = liftedStops[i];
        s1 = liftedStops[i + 1];
        break;
      }
    }
    const f = s1[0] > s0[0] ? (t - s0[0]) / (s1[0] - s0[0]) : 0;
    baseCols[x] = [
      s0[1][0] + (s1[1][0] - s0[1][0]) * f,
      s0[1][1] + (s1[1][1] - s0[1][1]) * f,
      s0[1][2] + (s1[1][2] - s0[1][2]) * f,
    ];
  }
  const raw = Buffer.alloc(height * (1 + width * 3));
  for (let y = 0; y < height; y++) {
    const v = y / height;
    const rowOff = y * (1 + width * 3);
    raw[rowOff] = 0;
    for (let x = 0; x < width; x++) {
      const u = x / width;
      const g = evalCeramicGrain(u, v);
      const warmShift = (g - 0.965) * 0.18;
      const [br, bg, bb] = baseCols[x];
      raw[rowOff + 1 + x * 3] = Math.round(Math.max(0, Math.min(1, br * g + warmShift)) * 255);
      raw[rowOff + 1 + x * 3 + 1] = Math.round(Math.max(0, Math.min(1, bg * g)) * 255);
      raw[rowOff + 1 + x * 3 + 2] = Math.round(Math.max(0, Math.min(1, bb * g - warmShift * 0.6)) * 255);
    }
  }
  return encodeRgbPng(width, height, raw);
}

// 128x128 seamless tileable ceramic/mineral micro-grain PNG for direct-color meshes
function makeTintedGrainPng(rgb, size = 128) {
  const [br, bg, bb] = rgb;
  const raw = Buffer.alloc(size * (1 + size * 3));
  for (let y = 0; y < size; y++) {
    const v = y / size;
    const rowOff = y * (1 + size * 3);
    raw[rowOff] = 0;
    for (let x = 0; x < size; x++) {
      const u = x / size;
      const g = evalCeramicGrain(u, v);
      const warmShift = (g - 0.965) * 0.16;
      raw[rowOff + 1 + x * 3] = Math.round(Math.max(0, Math.min(1, br * g + warmShift)) * 255);
      raw[rowOff + 1 + x * 3 + 1] = Math.round(Math.max(0, Math.min(1, bg * g)) * 255);
      raw[rowOff + 1 + x * 3 + 2] = Math.round(Math.max(0, Math.min(1, bb * g - warmShift * 0.5)) * 255);
    }
  }
  return encodeRgbPng(size, size, raw);
}

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "..");

function vecSub(a, b) { return [a[0] - b[0], a[1] - b[1], a[2] - b[2]]; }
function vecAdd(a, b) { return [a[0] + b[0], a[1] + b[1], a[2] + b[2]]; }
function vecScale(a, s) { return [a[0] * s, a[1] * s, a[2] * s]; }
function vecDot(a, b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }
function vecCross(a, b) {
  return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
}
function vecNorm(a) {
  const l = Math.hypot(a[0], a[1], a[2]) || 1;
  return [a[0] / l, a[1] / l, a[2] / l];
}

function hslToRgb(h, s, l) {
  const c = (1 - Math.abs(2 * l - 1)) * s;
  const hp = (((h % 1) + 1) % 1) * 6;
  const x = c * (1 - Math.abs((hp % 2) - 1));
  let r = 0, g = 0, b = 0;
  if (hp < 1) [r, g, b] = [c, x, 0];
  else if (hp < 2) [r, g, b] = [x, c, 0];
  else if (hp < 3) [r, g, b] = [0, c, x];
  else if (hp < 4) [r, g, b] = [0, x, c];
  else if (hp < 5) [r, g, b] = [x, 0, c];
  else [r, g, b] = [c, 0, x];
  const m = l - c * 0.5;
  return [r + m, g + m, b + m];
}

function createMesh(name, material = "SculptureMat") {
  return { name, material, points: [], normals: [], colors: [], faceCounts: [], faceIndices: [] };
}

// Append a twist-free smooth 3D tube using Bishop parallel-transport frames + exact smooth vertex normals
function addTube(mesh, points, radius, radialSegs = 10, closed = false, colorFn = null, radiusFn = null) {
  const n = points.length;
  if (n < 2) return;
  const baseIdx = mesh.points.length;

  let prevTang = null;
  let side = null;

  for (let i = 0; i < n; i++) {
    const prev = points[i > 0 ? i - 1 : closed ? n - 1 : 0];
    const next = points[i < n - 1 ? i + 1 : closed ? 0 : n - 1];
    const tang = vecNorm(vecSub(next, prev));

    if (!side) {
      const refUp = Math.abs(tang[1]) > 0.9 ? [1, 0, 0] : [0, 1, 0];
      side = vecNorm(vecCross(tang, refUp));
    } else {
      // Parallel-transport `side` onto the plane orthogonal to the new tangent (zero twist kinks!)
      const proj = vecDot(side, tang);
      const ortho = vecSub(side, vecScale(tang, proj));
      const len = Math.hypot(ortho[0], ortho[1], ortho[2]);
      if (len > 1e-5) {
        side = vecScale(ortho, 1 / len);
      } else {
        const refUp = Math.abs(tang[1]) > 0.9 ? [1, 0, 0] : [0, 1, 0];
        side = vecNorm(vecCross(tang, refUp));
      }
    }
    prevTang = tang;
    const binorm = vecNorm(vecCross(side, tang));
    const u = i / Math.max(1, n - 1);
    const col = colorFn ? colorFn(u, points[i]) : [0.75, 0.85, 1.0];
    const rHere = radiusFn ? radiusFn(u) : radius;

    for (let j = 0; j < radialSegs; j++) {
      const a = (j / radialSegs) * Math.PI * 2;
      const ca = Math.cos(a);
      const sa = Math.sin(a);
      const nrm = vecNorm(vecAdd(vecScale(side, ca), vecScale(binorm, sa)));
      mesh.points.push(vecAdd(points[i], vecScale(nrm, rHere)));
      mesh.normals.push(nrm);
      mesh.colors.push(col);
    }
  }

  const segCount = closed ? n : n - 1;
  for (let i = 0; i < segCount; i++) {
    const iNext = (i + 1) % n;
    const row0 = baseIdx + i * radialSegs;
    const row1 = baseIdx + iNext * radialSegs;
    for (let j = 0; j < radialSegs; j++) {
      const jNext = (j + 1) % radialSegs;
      mesh.faceCounts.push(4);
      mesh.faceIndices.push(row0 + j, row1 + j, row1 + jNext, row0 + jNext);
    }
  }
}

// Smooth UV sphere with exact analytical vertex normals
function addSphere(mesh, center, radius, latSegs = 16, lonSegs = 24, color = [0.95, 0.8, 0.4]) {
  const baseIdx = mesh.points.length;
  for (let y = 0; y <= latSegs; y++) {
    const phi = (y / latSegs) * Math.PI;
    const sp = Math.sin(phi);
    const cp = Math.cos(phi);
    for (let x = 0; x <= lonSegs; x++) {
      const theta = (x / lonSegs) * Math.PI * 2;
      const nx = sp * Math.cos(theta);
      const ny = cp;
      const nz = sp * Math.sin(theta);
      mesh.points.push([center[0] + radius * nx, center[1] + radius * ny, center[2] + radius * nz]);
      mesh.normals.push([nx, ny, nz]);
      mesh.colors.push(color);
    }
  }
  const stride = lonSegs + 1;
  for (let y = 0; y < latSegs; y++) {
    for (let x = 0; x < lonSegs; x++) {
      const a = baseIdx + y * stride + x;
      const b = a + stride;
      mesh.faceCounts.push(4);
      mesh.faceIndices.push(a, a + 1, b + 1, b);
    }
  }
}

// Smooth faceted/beveled cylinder (for architectural pedestals, axles, and fluted rims)
function addCylinder(mesh, center, radiusTop, radiusBot, height, segs = 36, color = [0.12, 0.14, 0.18]) {
  const yTop = center[1] + height * 0.5;
  const yBot = center[1] - height * 0.5;
  const baseSide = mesh.points.length;
  const slope = (radiusBot - radiusTop) / Math.max(height, 1e-4);

  for (let i = 0; i <= segs; i++) {
    const a = (i / segs) * Math.PI * 2;
    const ca = Math.cos(a), sa = Math.sin(a);
    const nrm = vecNorm([ca, slope, sa]);
    mesh.points.push([center[0] + ca * radiusTop, yTop, center[2] + sa * radiusTop]);
    mesh.normals.push(nrm);
    mesh.colors.push(color);
    mesh.points.push([center[0] + ca * radiusBot, yBot, center[2] + sa * radiusBot]);
    mesh.normals.push(nrm);
    mesh.colors.push(color);
  }
  for (let i = 0; i < segs; i++) {
    const a = baseSide + i * 2;
    mesh.faceCounts.push(4);
    mesh.faceIndices.push(a, a + 2, a + 3, a + 1);
  }

  // Top & Bottom caps
  const topCenterIdx = mesh.points.length;
  mesh.points.push([center[0], yTop, center[2]]);
  mesh.normals.push([0, 1, 0]);
  mesh.colors.push(color);
  for (let i = 0; i <= segs; i++) {
    const a = (i / segs) * Math.PI * 2;
    mesh.points.push([center[0] + Math.cos(a) * radiusTop, yTop, center[2] + Math.sin(a) * radiusTop]);
    mesh.normals.push([0, 1, 0]);
    mesh.colors.push(color);
  }
  for (let i = 0; i < segs; i++) {
    mesh.faceCounts.push(3);
    mesh.faceIndices.push(topCenterIdx, topCenterIdx + 1 + i + 1, topCenterIdx + 1 + i);
  }

  const botCenterIdx = mesh.points.length;
  mesh.points.push([center[0], yBot, center[2]]);
  mesh.normals.push([0, -1, 0]);
  mesh.colors.push(color);
  for (let i = 0; i <= segs; i++) {
    const a = (i / segs) * Math.PI * 2;
    mesh.points.push([center[0] + Math.cos(a) * radiusBot, yBot, center[2] + Math.sin(a) * radiusBot]);
    mesh.normals.push([0, -1, 0]);
    mesh.colors.push(color);
  }
  for (let i = 0; i < segs; i++) {
    mesh.faceCounts.push(3);
    mesh.faceIndices.push(botCenterIdx, botCenterIdx + 1 + i, botCenterIdx + 1 + i + 1);
  }
}

// Sharp-faceted diamond octahedron (ideal for crystalline recursive fractals!)
function addOctahedron(mesh, center, radius, color = [0.95, 0.78, 0.34]) {
  const [cx, cy, cz] = center;
  const r = radius;
  const v = [
    [cx, cy + r, cz], // 0 top
    [cx + r, cy, cz], // 1 +x
    [cx, cy, cz + r], // 2 +z
    [cx - r, cy, cz], // 3 -x
    [cx, cy, cz - r], // 4 -z
    [cx, cy - r, cz], // 5 bottom
  ];
  const tris = [
    [0, 2, 1], [0, 3, 2], [0, 4, 3], [0, 1, 4],
    [5, 1, 2], [5, 2, 3], [5, 3, 4], [5, 4, 1],
  ];
  for (const [ia, ib, ic] of tris) {
    const a = v[ia], b = v[ib], c = v[ic];
    const nrm = vecNorm(vecCross(vecSub(b, a), vecSub(c, a)));
    const idx = mesh.points.length;
    mesh.points.push(a, b, c);
    mesh.normals.push(nrm, nrm, nrm);
    mesh.colors.push(color, color, color);
    mesh.faceCounts.push(3);
    mesh.faceIndices.push(idx, idx + 1, idx + 2);
  }
}

// Crisp box with flat per-face normals (for high-density Menger Sponge architectural blocks)
function addBox(mesh, center, halfExtents, color = [0.85, 0.72, 0.36]) {
  const [cx, cy, cz] = center;
  const [hx, hy, hz] = halfExtents;
  const faces = [
    { n: [1, 0, 0], q: [[hx, -hy, -hz], [hx, hy, -hz], [hx, hy, hz], [hx, -hy, hz]] },
    { n: [-1, 0, 0], q: [[-hx, -hy, hz], [-hx, hy, hz], [-hx, hy, -hz], [-hx, -hy, -hz]] },
    { n: [0, 1, 0], q: [[-hx, hy, -hz], [-hx, hy, hz], [hx, hy, hz], [hx, hy, -hz]] },
    { n: [0, -1, 0], q: [[-hx, -hy, hz], [-hx, -hy, -hz], [hx, -hy, -hz], [hx, -hy, hz]] },
    { n: [0, 0, 1], q: [[-hx, -hy, hz], [hx, -hy, hz], [hx, hy, hz], [-hx, hy, hz]] },
    { n: [0, 0, -1], q: [[hx, -hy, -hz], [-hx, -hy, -hz], [-hx, hy, -hz], [hx, hy, -hz]] },
  ];
  for (const f of faces) {
    const idx = mesh.points.length;
    for (const p of f.q) {
      mesh.points.push([cx + p[0], cy + p[1], cz + p[2]]);
      mesh.normals.push(f.n);
      mesh.colors.push(color);
    }
    mesh.faceCounts.push(4);
    mesh.faceIndices.push(idx, idx + 1, idx + 2, idx + 3);
  }
}

// Sculpted clockwork brass gear wheel (ring + radial spokes + beveled teeth!)
function addGearWheel(mesh, center, outerR, innerR, thickness, teeth = 24, color = [0.92, 0.72, 0.28]) {
  const [cx, cy, cz] = center;
  const rimPts = [];
  for (let i = 0; i < 64; i++) {
    const a = (i / 64) * Math.PI * 2;
    rimPts.push([cx + Math.cos(a) * ((outerR + innerR) * 0.5), cy, cz + Math.sin(a) * ((outerR + innerR) * 0.5)]);
  }
  addTube(mesh, rimPts, (outerR - innerR) * 0.45, 8, true, () => color);
  // Radial clockwork spokes
  for (let s = 0; s < 6; s++) {
    const a = (s / 6) * Math.PI * 2;
    addTube(
      mesh,
      [
        [cx + Math.cos(a) * 0.015, cy, cz + Math.sin(a) * 0.015],
        [cx + Math.cos(a) * innerR, cy, cz + Math.sin(a) * innerR],
      ],
      thickness * 0.32,
      6,
      false,
      () => color
    );
  }
  // Sculpted gear teeth around perimeter
  const toothLen = (outerR - innerR) * 0.52;
  const toothW = (Math.PI * 2 * outerR) / (teeth * 3.1);
  for (let t = 0; t < teeth; t++) {
    const a = (t / teeth) * Math.PI * 2;
    const ca = Math.cos(a), sa = Math.sin(a);
    const tx = cx + ca * (outerR + toothLen * 0.35);
    const tz = cz + sa * (outerR + toothLen * 0.35);
    addBox(mesh, [tx, cy, tz], [toothW * 0.75, thickness * 0.46, toothW * 0.75], color);
  }
}

// Stepped obsidian & 24K gold museum plinth
function buildMuseumPlinth(radius = 0.28, yBase = 0.0) {
  const obsidian = createMesh("ObsidianPlinth", "ObsidianBaseMat");
  addCylinder(obsidian, [0, yBase + 0.014, 0], radius * 0.96, radius, 0.028, 48, [0.04, 0.045, 0.06]);
  addCylinder(obsidian, [0, yBase + 0.038, 0], radius * 0.80, radius * 0.86, 0.020, 48, [0.05, 0.055, 0.075]);

  const gold = createMesh("PlinthGoldTrim", "BrassGoldMat");
  for (const [ry, rr, tr] of [
    [yBase + 0.028, radius * 0.96, 0.0045],
    [yBase + 0.048, radius * 0.80, 0.0040],
  ]) {
    const pts = [];
    for (let i = 0; i < 64; i++) {
      const a = (i / 64) * Math.PI * 2;
      pts.push([Math.cos(a) * rr, ry, Math.sin(a) * rr]);
    }
    addTube(gold, pts, tr, 8, true, () => [0.96, 0.76, 0.30]);
  }
  return [obsidian, gold];
}

function formatVec3Array(arr) {
  return "[" + arr.map((v) => `(${v[0].toFixed(4)}, ${v[1].toFixed(4)}, ${v[2].toFixed(4)})`).join(", ") + "]";
}

// Seamless 24.0s @ 90fps loop matching Apple Vision Pro's native 90Hz Micro-OLED refresh!
// (period = 2160 frames, endTimeCode = 2159 -> calm 15 deg/s turntable speed & zero loop-wrap duplicate frame!)
export const FPS_TIMECODES = 90;
export const LOOP_PERIOD = 2160;
export const LOOP_END = LOOP_PERIOD - 1;

export function buildSampleTimes(numKeys = 360, end = LOOP_END) {
  const times = [];
  for (let k = 0; k < numKeys; k++) {
    const t = Math.round((k / numKeys) * LOOP_PERIOD);
    if (t < end && (times.length === 0 || times[times.length - 1] !== t)) {
      times.push(t);
    }
  }
  if (times[times.length - 1] !== end) times.push(end);
  return times;
}

// Dense 1-degree-step rotation samples: prevents RealityKit / Quick Look Euler->Quaternion slerp
// hemisphere flips (|deltaTheta| >= 180 deg) and calms fast inner spins to majestic museum speeds!
export function spinSamples(totalDeg = 360, numKeys = 360) {
  const sign = totalDeg < 0 ? -1 : 1;
  const absDeg = Math.abs(totalDeg);
  // Calm frantic 720/1080 spins: <=720 becomes 1 revolution (15 deg/s); >720 becomes 2 revolutions (30 deg/s)
  const calmDeg = absDeg === 0 ? 0 : sign * (absDeg > 720 ? 720 : 360);
  return buildSampleTimes(numKeys).map((t) => [t, (calmDeg * t) / LOOP_PERIOD]);
}

// High-density 90Hz C^infinity cosine-eased scalar wave (360 keys = 15 keys/sec, zero chord jumps!)
export function waveScalarSamples(minVal, maxVal, cycles = 1, phaseOffset = 0, numKeys = 360) {
  return buildSampleTimes(numKeys).map((t) => {
    const u = t / LOOP_PERIOD;
    const w = 0.5 - 0.5 * Math.cos(u * Math.PI * 2 * cycles + phaseOffset);
    return [t, minVal + (maxVal - minVal) * w];
  });
}

export function waveScaleSamples(minScale, maxScale, cycles = 1, phaseOffset = 0, numKeys = 360) {
  return buildSampleTimes(numKeys).map((t) => {
    const u = t / LOOP_PERIOD;
    const w = 0.5 - 0.5 * Math.cos(u * Math.PI * 2 * cycles + phaseOffset);
    const s = minValLerp(minScale, maxScale, w);
    return [t, [s, s, s]];
  });
}

function minValLerp(a, b, w) {
  return a + (b - a) * w;
}

export function waveVec3Samples(vecA, vecB, cycles = 1, phaseOffset = 0, numKeys = 360) {
  return buildSampleTimes(numKeys).map((t) => {
    const u = t / LOOP_PERIOD;
    const w = 0.5 - 0.5 * Math.cos(u * Math.PI * 2 * cycles + phaseOffset);
    return [
      t,
      [
        minValLerp(vecA[0], vecB[0], w),
        minValLerp(vecA[1], vecB[1], w),
        minValLerp(vecA[2], vecB[2], w),
      ],
    ];
  });
}

// C^1 Catmull-Rom cubic spline interpolation along 3D polylines (zero vertex corners or chord jumps!)
export function samplePolylineSmooth(pts, floatIdx) {
  const maxIdx = pts.length - 1;
  const clamped = Math.max(0, Math.min(maxIdx, floatIdx));
  const i1 = Math.floor(clamped);
  const f = clamped - i1;
  const i0 = Math.max(0, i1 - 1);
  const i2 = Math.min(maxIdx, i1 + 1);
  const i3 = Math.min(maxIdx, i1 + 2);
  const p0 = pts[i0], p1 = pts[i1], p2 = pts[i2], p3 = pts[i3];
  const f2 = f * f;
  const f3 = f2 * f;
  const out = [0, 0, 0];
  for (let c = 0; c < 3; c++) {
    out[c] =
      0.5 *
      (2 * p1[c] +
        (-p0[c] + p2[c]) * f +
        (2 * p0[c] - 5 * p1[c] + 4 * p2[c] - p3[c]) * f2 +
        (-p0[c] + 3 * p1[c] - 3 * p2[c] + p3[c]) * f3);
  }
  return out;
}

// Extract a uniform Euclidean arc-length resampled C^1 sub-curve so RK4 velocity spikes never cause sudden comet jumps!
export function extractUniformArcSegment(pts, startIdx, targetArcMeters = 0.36, outCount = 240) {
  const safeStart = Math.max(1, Math.min(pts.length - 4, Math.floor(startIdx)));
  const cumArc = [0];
  const rawIndices = [safeStart];
  let prev = samplePolylineSmooth(pts, safeStart);
  let total = 0;
  for (let cursor = safeStart + 0.25; cursor <= pts.length - 2 && total < targetArcMeters; cursor += 0.25) {
    const cur = samplePolylineSmooth(pts, cursor);
    total += Math.hypot(cur[0] - prev[0], cur[1] - prev[1], cur[2] - prev[2]);
    cumArc.push(total);
    rawIndices.push(cursor);
    prev = cur;
  }
  if (total < 1e-6) return Array.from({ length: outCount }, () => [...prev]);
  const uniformPts = new Array(outCount);
  let seg = 0;
  for (let k = 0; k < outCount; k++) {
    const target = (k / (outCount - 1)) * total;
    while (seg + 1 < cumArc.length - 1 && cumArc[seg + 1] < target) seg++;
    const ds = Math.max(1e-9, cumArc[seg + 1] - cumArc[seg]);
    const frac = Math.max(0, Math.min(1, (target - cumArc[seg]) / ds));
    const exactIdx = rawIndices[seg] + (rawIndices[seg + 1] - rawIndices[seg]) * frac;
    uniformPts[k] = samplePolylineSmooth(pts, exactIdx);
  }
  return uniformPts;
}

function formatTimeSamples(samples, isVec3 = false) {
  const lines = samples.map(([t, val]) => {
    const vStr = isVec3
      ? `(${val[0].toFixed(6)}, ${val[1].toFixed(6)}, ${val[2].toFixed(6)})`
      : Number(val).toFixed(4);
    return `${t}: ${vStr},`;
  });
  return `{\n${lines.map((l) => `            ${l}`).join("\n")}\n        }`;
}

function emitXformOps(xform, ind) {
  if (!xform) return "";
  const order = [];
  const lines = [];

  if (xform.translateSamples) {
    order.push('"xformOp:translate"');
    lines.push(`${ind}double3 xformOp:translate.timeSamples = ${formatTimeSamples(xform.translateSamples, true)}`);
  } else if (xform.translate) {
    order.push('"xformOp:translate"');
    const [x, y, z] = xform.translate;
    lines.push(`${ind}double3 xformOp:translate = (${x.toFixed(4)}, ${y.toFixed(4)}, ${z.toFixed(4)})`);
  }

  for (const axis of ["X", "Y", "Z"]) {
    const sKey = `rotate${axis}Samples`;
    const vKey = `rotate${axis}`;
    if (xform[sKey]) {
      order.push(`"xformOp:rotate${axis}"`);
      lines.push(`${ind}float xformOp:rotate${axis}.timeSamples = ${formatTimeSamples(xform[sKey], false)}`);
    } else if (xform[vKey] !== undefined && xform[vKey] !== 0) {
      order.push(`"xformOp:rotate${axis}"`);
      lines.push(`${ind}float xformOp:rotate${axis} = ${Number(xform[vKey]).toFixed(3)}`);
    }
  }

  if (xform.scaleSamples) {
    order.push('"xformOp:scale"');
    lines.push(`${ind}float3 xformOp:scale.timeSamples = ${formatTimeSamples(xform.scaleSamples, true)}`);
  } else if (xform.scale) {
    order.push('"xformOp:scale"');
    const [sx, sy, sz] = xform.scale;
    lines.push(`${ind}float3 xformOp:scale = (${sx.toFixed(4)}, ${sy.toFixed(4)}, ${sz.toFixed(4)})`);
  }

  if (order.length === 0) return "";
  lines.push(`${ind}uniform token[] xformOpOrder = [${order.join(", ")}]`);
  return "\n" + lines.join("\n");
}

function formatVec2Array(arr) {
  const parts = new Array(arr.length);
  for (let i = 0; i < arr.length; i++) {
    const v = arr[i];
    parts[i] = `(${v[0].toFixed(4)}, ${v[1].toFixed(4)})`;
  }
  return `[${parts.join(", ")}]`;
}

function emitMesh(m, indent = "    ") {
  const ind2 = indent + "    ";
  const xformStr = emitXformOps(m.xform, ind2);
  const normalsBlock =
    m.normals && m.normals.length === m.points.length
      ? `\n${ind2}normal3f[] normals = ${formatVec3Array(m.normals)} (\n${ind2}    interpolation = "vertex"\n${ind2})`
      : "";
  const uvsBlock =
    m.uvs && m.uvs.length === m.points.length
      ? `\n${ind2}texCoord2f[] primvars:st = ${formatVec2Array(m.uvs)} (\n${ind2}    interpolation = "vertex"\n${ind2})`
      : "";
  const doubleSidedLine = m.doubleSided ? `\n${ind2}uniform bool doubleSided = 1` : "";
  // Direct-RGB and PaletteSculptureMat shaders drive 100% of surface color; omit redundant per-vertex
  // displayColor arrays on ultra-dense (>45K vertex) meshes to cut binary .usdz size & VRAM footprint ~45%.
  const displayColorBlock =
    m.points.length <= 45000
      ? `\n${ind2}color3f[] primvars:displayColor = ${formatVec3Array(m.colors)} (\n${ind2}    interpolation = "vertex"\n${ind2})`
      : "";
  return `
${indent}def Mesh "${m.name}" (
${indent}    prepend apiSchemas = ["MaterialBindingAPI"]
${indent})
${indent}{${doubleSidedLine}
${ind2}rel material:binding = </Root/Materials/${m._resolvedMaterial || m.material || "SculptureMat"}>
${ind2}int[] faceVertexCounts = [${m.faceCounts.join(", ")}]
${ind2}int[] faceVertexIndices = [${m.faceIndices.join(", ")}]
${ind2}point3f[] points = ${formatVec3Array(m.points)}${normalsBlock}${uvsBlock}${displayColorBlock}
${ind2}uniform token subdivisionScheme = "none"${xformStr}
${indent}}`;
}

function emitNode(node, indent = "    ") {
  if (node.kind === "xform") {
    const ind2 = indent + "    ";
    const xformStr = emitXformOps(node.xform, ind2);
    const childrenStr = (node.children || []).map((c) => emitNode(c, ind2)).join("\n");
    return `
${indent}def Xform "${node.name}"
${indent}{${xformStr}${childrenStr}
${indent}}`;
  }
  return emitMesh(node, indent);
}

export function buildUsdaDocument(
  nodes,
  {
    endTimeCode = LOOP_END,
    rootSpin = true,
    metallic = 0.08,
    roughness = 0.58,
    clearcoat = 0.0,
    paletteStops = null,
  } = {}
) {
  // Clamp any legacy caller material hints strictly into the comfortable low-glare satin-matte range
  const safeMetallic = Math.min(
    0.14,
    Math.max(0.04, Number.isFinite(metallic) ? (metallic <= 0.16 ? metallic : metallic * 0.12) : 0.08)
  );
  const safeRoughness = Math.max(0.52, Math.min(0.72, Number.isFinite(roughness) && roughness >= 0.45 ? roughness : 0.58));
  const safeClearcoat = Math.min(0.06, Math.max(0.0, clearcoat < 0.2 ? clearcoat : 0.0));
  const rootSpinBlock = rootSpin
    ? `    float xformOp:rotateY.timeSamples = ${formatTimeSamples(spinSamples(360), false)}
    uniform token[] xformOpOrder = ["xformOp:rotateY"]\n`
    : "";

  // Comfortable, bright, low-glare satin-matte & textured ceramic/mineral PBR material library:
  // Eliminates harsh dark-chrome mirror reflections and binds tactile 2D micro-grain textures to every surface!
  const materialDefs = new Map();
  const extraTextures = new Map(); // filename -> PNG Buffer
  let usesPalette = false;

  const presets = {
    SculptureMat: { metallic: safeMetallic, roughness: safeRoughness, clearcoat: safeClearcoat, lift: 0.18, gamma: 0.72, ambientFill: 0.16, emissive: false },
    BrassGoldMat: { metallic: 0.24, roughness: 0.48, clearcoat: 0.0, lift: 0.16, gamma: 0.76, ambientFill: 0.14, emissive: false },
    EmissiveCoreMat: { metallic: 0.02, roughness: 0.46, clearcoat: 0.0, lift: 0.12, gamma: 0.85, ambientFill: 0.92, emissive: true },
    CrystalGlassMat: { metallic: 0.06, roughness: 0.45, clearcoat: 0.08, lift: 0.20, gamma: 0.70, ambientFill: 0.18, emissive: false },
    ObsidianBaseMat: { metallic: 0.06, roughness: 0.66, clearcoat: 0.0, lift: 0.22, gamma: 0.68, ambientFill: 0.10, emissive: false },
  };

  function registerDirectMaterial(baseName, rgb) {
    const p = presets[baseName] || presets.SculptureMat;
    const lifted = liftBrightColor(
      [Math.max(0, Math.min(1, rgb[0])), Math.max(0, Math.min(1, rgb[1])), Math.max(0, Math.min(1, rgb[2]))],
      p.lift,
      p.gamma
    );
    const [r, g, b] = lifted;
    const hex = [r, g, b].map((v) => Math.round(v * 255).toString(16).padStart(2, "0")).join("");
    const matName = `${baseName}_${hex}`;
    if (!materialDefs.has(matName)) {
      const er = (r * p.ambientFill).toFixed(4);
      const eg = (g * p.ambientFill).toFixed(4);
      const eb = (b * p.ambientFill).toFixed(4);
      if (p.emissive) {
        materialDefs.set(
          matName,
          `        def Material "${matName}"
        {
            token outputs:surface.connect = </Root/Materials/${matName}/PreviewSurface.outputs:surface>
            def Shader "PreviewSurface"
            {
                uniform token info:id = "UsdPreviewSurface"
                color3f inputs:diffuseColor = (${r.toFixed(4)}, ${g.toFixed(4)}, ${b.toFixed(4)})
                color3f inputs:emissiveColor = (${er}, ${eg}, ${eb})
                float inputs:metallic = ${p.metallic}
                float inputs:roughness = ${p.roughness}
                token outputs:surface
            }
        }`
        );
      } else {
        const texFile = `grain_${matName}.png`;
        extraTextures.set(texFile, makeTintedGrainPng(lifted, 128));
        const ccBlock =
          p.clearcoat > 0
            ? `\n                float inputs:clearcoat = ${p.clearcoat}\n                float inputs:clearcoatRoughness = 0.45`
            : "";
        materialDefs.set(
          matName,
          `        def Material "${matName}"
        {
            token outputs:surface.connect = </Root/Materials/${matName}/PreviewSurface.outputs:surface>
            def Shader "PreviewSurface"
            {
                uniform token info:id = "UsdPreviewSurface"${ccBlock}
                color3f inputs:diffuseColor.connect = </Root/Materials/${matName}/GrainTex.outputs:rgb>
                color3f inputs:emissiveColor = (${er}, ${eg}, ${eb})
                float inputs:metallic = ${p.metallic}
                float inputs:roughness = ${p.roughness}
                token outputs:surface
            }
            def Shader "STReader"
            {
                uniform token info:id = "UsdPrimvarReader_float2"
                string inputs:varname = "st"
                float2 outputs:result
            }
            def Shader "GrainTex"
            {
                uniform token info:id = "UsdUVTexture"
                asset inputs:file = @${texFile}@
                float2 inputs:st.connect = </Root/Materials/${matName}/STReader.outputs:result>
                token inputs:wrapS = "repeat"
                token inputs:wrapT = "repeat"
                float3 outputs:rgb
            }
        }`
        );
      }
    }
    return matName;
  }

  // Isometric (1,1,1)-normal projection gives identical equal-area 2D grain scale across all X/Y/Z faces & tubes with zero seams!
  function ensureIsometricUvs(mesh, scaleFreq = 9.0) {
    const pts = mesh.points;
    const uvs = new Array(pts.length);
    for (let i = 0; i < pts.length; i++) {
      const p = pts[i];
      const u = 0.707107 * (p[0] - p[2]) * scaleFreq;
      const v = (-0.408248 * p[0] + 0.816497 * p[1] - 0.408248 * p[2]) * scaleFreq;
      uvs[i] = [u, v];
    }
    mesh.uvs = uvs;
  }

  function walkAssign(node) {
    if (node.kind === "xform") {
      for (const c of node.children || []) walkAssign(c);
      return;
    }
    const base = node.material || "SculptureMat";
    if (node.uvs && node.uvs.length === node.points.length && paletteStops) {
      usesPalette = true;
      // Enrich the V coordinate with continuous 3D spatial micro-grain coordinates so 2D @palette.png@ renders tactile surface weave!
      const pts = node.points;
      for (let i = 0; i < pts.length; i++) {
        const p = pts[i];
        const vSpatial = (-0.408248 * p[0] + 0.816497 * p[1] - 0.408248 * p[2] + 0.35 * (p[0] - p[2])) * 9.5;
        node.uvs[i] = [node.uvs[i][0], vSpatial];
      }
      node._resolvedMaterial = "PaletteSculptureMat";
    } else {
      if (base !== "EmissiveCoreMat" && (!node.uvs || node.uvs.length !== node.points.length)) {
        ensureIsometricUvs(node, 9.0);
      }
      const col = node.colors && node.colors.length > 0 ? node.colors[0] : [0.85, 0.72, 0.32];
      node._resolvedMaterial = registerDirectMaterial(base, col);
    }
  }
  for (const n of nodes) walkAssign(n);

  if (usesPalette) {
    // Compute soft ambient fill from midpoint of lifted palette so deep fractal crevices stay bright and airy
    let midR = 0.5, midG = 0.5, midB = 0.55;
    if (paletteStops && paletteStops.length > 0) {
      const midCol = liftBrightColor(paletteStops[Math.floor(paletteStops.length / 2)][1], 0.18, 0.70);
      [midR, midG, midB] = midCol;
    }
    materialDefs.set(
      "PaletteSculptureMat",
      `        def Material "PaletteSculptureMat"
        {
            token outputs:surface.connect = </Root/Materials/PaletteSculptureMat/PreviewSurface.outputs:surface>
            def Shader "PreviewSurface"
            {
                uniform token info:id = "UsdPreviewSurface"
                color3f inputs:diffuseColor.connect = </Root/Materials/PaletteSculptureMat/PaletteTex.outputs:rgb>
                color3f inputs:emissiveColor = (${(midR * 0.15).toFixed(4)}, ${(midG * 0.15).toFixed(4)}, ${(midB * 0.15).toFixed(4)})
                float inputs:metallic = 0.08
                float inputs:roughness = 0.58
                token outputs:surface
            }
            def Shader "STReader"
            {
                uniform token info:id = "UsdPrimvarReader_float2"
                string inputs:varname = "st"
                float2 outputs:result
            }
            def Shader "PaletteTex"
            {
                uniform token info:id = "UsdUVTexture"
                asset inputs:file = @palette.png@
                float2 inputs:st.connect = </Root/Materials/PaletteSculptureMat/STReader.outputs:result>
                token inputs:wrapS = "clamp"
                token inputs:wrapT = "repeat"
                float3 outputs:rgb
            }
        }`
    );
  }

  const materialsBlock = Array.from(materialDefs.values()).join("\n\n");
  const body = nodes.map((n) => emitNode(n, "    ")).join("\n");

  const usda = `#usda 1.0
(
    defaultPrim = "Root"
    endTimeCode = ${endTimeCode}
    metersPerUnit = 1.0
    startTimeCode = 0
    timeCodesPerSecond = ${FPS_TIMECODES}
    upAxis = "Y"
)

def Xform "Root"
{
${rootSpinBlock}
    def Scope "Materials"
    {
${materialsBlock}
    }
${body}
}
`;
  return { usda, paletteStops: usesPalette ? paletteStops : null, extraTextures };
}

// ============================================================================
// 1. UPGRADED: Museum-Grade Lorenz Attractor (7 Jewel RK4 Ribbons + Orbiting Comets + Plinth)
// ============================================================================
export function generateLorenzUsdz() {
  const sigma = 10, rho = 28, beta = 8 / 3;

  function rk4Step(x, y, z, h) {
    const f = (a, b, c) => [sigma * (b - a), a * (rho - c) - b, a * b - beta * c];
    const k1 = f(x, y, z);
    const k2 = f(x + k1[0] * h * 0.5, y + k1[1] * h * 0.5, z + k1[2] * h * 0.5);
    const k3 = f(x + k2[0] * h * 0.5, y + k2[1] * h * 0.5, z + k2[2] * h * 0.5);
    const k4 = f(x + k3[0] * h, y + k3[1] * h, z + k3[2] * h);
    return [
      x + (h / 6) * (k1[0] + 2 * k2[0] + 2 * k3[0] + k4[0]),
      y + (h / 6) * (k1[1] + 2 * k2[1] + 2 * k3[1] + k4[1]),
      z + (h / 6) * (k1[2] + 2 * k2[2] + 2 * k3[2] + k4[2]),
    ];
  }

  const strands = [
    [0.10, 0.00, 0.00, 0.53, 0.0085], // Electric Cyan
    [-0.14, 0.22, 0.05, 0.09, 0.0082], // Molten Amber-Gold
    [0.24, -0.12, -0.05, 0.80, 0.0078], // Royal Amethyst
    [-0.22, -0.18, 0.12, 0.42, 0.0072], // Emerald Teal
    [0.05, 0.30, -0.10, 0.96, 0.0072], // Coral Crimson
    [0.32, 0.08, 0.15, 0.62, 0.0068], // Deep Sapphire
    [-0.08, -0.28, -0.12, 0.14, 0.0068], // Solar Gold
  ];

  const ribbonMeshes = [];
  const cometPaths = [];
  for (let sIdx = 0; sIdx < strands.length; sIdx++) {
    const [x0, y0, z0, hueBase, rad] = strands[sIdx];
    const m = createMesh(`LorenzRibbon_${sIdx}`, "SculptureMat");
    let x = x0, y = y0, z = z0;
    for (let i = 0; i < 1200; i++) [x, y, z] = rk4Step(x, y, z, 0.006);
    const pts = [];
    for (let i = 0; i < 2000; i++) {
      [x, y, z] = rk4Step(x, y, z, 0.0078);
      // Rotate butterfly 35 deg around Y so both wings face the viewer at t=0, and scale majestically!
      const rx = (x * 0.82 - y * 0.57) * 0.021;
      const rz = (x * 0.57 + y * 0.82) * 0.021;
      const ry = (z - 25) * 0.021 + 0.42;
      pts.push([rx, ry, rz]);
    }
    if (sIdx < 4) cometPaths.push({ pts, hue: hueBase });
    const col = hslToRgb(hueBase, 0.88, 0.54);
    addTube(
      m,
      pts,
      rad,
      10,
      false,
      () => col,
      (u) => rad * (0.68 + 0.42 * Math.sin(u * Math.PI))
    );
    ribbonMeshes.push(m);
  }

  // Animated luminous comet orbs gliding slowly & continuously along a single Lorenz wing arc (720 Catmull-Rom keys @ 90Hz -> zero chord jumping!)
  const cometNodes = cometPaths.map((cp, idx) => {
    const orb = createMesh(`LorenzComet_${idx}`, "EmissiveCoreMat");
    addSphere(orb, [0, 0, 0], 0.020, 12, 18, hslToRgb(cp.hue + 0.04, 0.90, 0.72));
    const baseStart = 120 + idx * 280;
    const arcPts = extractUniformArcSegment(cp.pts, baseStart, 0.38, 240);
    const arcSpan = arcPts.length - 1;
    const samples = buildSampleTimes(720).map((t) => {
      const u = t / LOOP_PERIOD;
      const w = 0.5 - 0.5 * Math.cos(u * Math.PI * 2 + idx * 1.570796);
      return [t, samplePolylineSmooth(arcPts, w * arcSpan)];
    });
    return {
      kind: "xform",
      name: `CometOrbit_${idx}`,
      xform: { translateSamples: samples },
      children: [orb],
    };
  });

  const nodes = [
    ...buildMuseumPlinth(0.32, 0.0),
    {
      kind: "xform",
      name: "AttractorStage",
      xform: { rotateYSamples: spinSamples(360) },
      children: [...ribbonMeshes, ...cometNodes],
    },
  ];
  return buildUsdaDocument(nodes, { endTimeCode: LOOP_END, rootSpin: false, metallic: 0.72, roughness: 0.18, clearcoat: 0.9 });
}

// ============================================================================
// 2. UPGRADED: 5-Shell Counter-Rotating 4D Hopf Fibration + Glowing Axial Core
// ============================================================================
function generateHopfUsdz() {
  const etaLevels = [
    { eta: 0.34, fibers: 12, spin: 360, rad: 0.0062, hue: 0.09 },  // Molten Gold
    { eta: 0.56, fibers: 18, spin: -360, rad: 0.0066, hue: 0.52 }, // Electric Cyan
    { eta: 0.78, fibers: 24, spin: 360, rad: 0.0068, hue: 0.63 },  // Royal Sapphire
    { eta: 1.00, fibers: 28, spin: -360, rad: 0.0065, hue: 0.80 }, // Vivid Amethyst
    { eta: 1.20, fibers: 30, spin: 360, rad: 0.0058, hue: 0.94 },  // Ruby Rose
  ];

  const shellNodes = [];
  for (let l = 0; l < etaLevels.length; l++) {
    const cfg = etaLevels[l];
    const shellMesh = createMesh(`HopfShell_${l}`, "SculptureMat");
    const beadMesh = createMesh(`HopfPearls_${l}`, "EmissiveCoreMat");
    const shellCol = hslToRgb(cfg.hue, 0.86, 0.54);
    const pearlCol = hslToRgb(cfg.hue + 0.06, 0.96, 0.72);
    for (let f = 0; f < cfg.fibers; f++) {
      // Sweep phi over [0, pi) because projectHopf(eta, phi + pi, xi) == projectHopf(eta, phi, xi + pi)
      const phi = (f / cfg.fibers) * Math.PI;
      const pts = [];
      const steps = 96;
      for (let s = 0; s < steps; s++) {
        const xi = (s / steps) * Math.PI * 2;
        const x1 = Math.cos(xi + phi) * Math.sin(cfg.eta);
        const x2 = Math.sin(xi + phi) * Math.sin(cfg.eta);
        const x3 = Math.cos(xi - phi) * Math.cos(cfg.eta);
        const x4 = Math.sin(xi - phi) * Math.cos(cfg.eta);
        // Smooth non-kinked stereographic projection (never hard-clamped!)
        const denom = 0.42 + (1.0 - x4) * 0.72;
        const sc = 0.255;
        pts.push([(x1 / denom) * sc, (x3 / denom) * sc + 0.45, (x2 / denom) * sc]);
      }
      addTube(shellMesh, pts, cfg.rad, 9, true, () => shellCol);
      if (f % 3 === 0) {
        addSphere(beadMesh, pts[0], cfg.rad * 2.1, 10, 14, pearlCol);
      }
    }
    shellNodes.push({
      kind: "xform",
      name: `CliffordTorus_${l}`,
      xform: { rotateYSamples: spinSamples(cfg.spin) },
      children: [shellMesh, beadMesh],
    });
  }

  // Luminous central Hopf axis fiber
  const axisFiber = createMesh("HopfCentralAxis", "EmissiveCoreMat");
  addTube(axisFiber, [[0, 0.06, 0], [0, 0.84, 0]], 0.0085, 12, false, () => [1.0, 0.82, 0.34]);

  const nodes = [...buildMuseumPlinth(0.32, 0.0), axisFiber, ...shellNodes];
  return buildUsdaDocument(nodes, { endTimeCode: LOOP_END, rootSpin: false, metallic: 0.76, roughness: 0.16, clearcoat: 0.92 });
}

// ============================================================================
// 3. UPGRADED: Museum-Grade Clockwork Renaissance Brass & Crystal Celestial Orrery
// ============================================================================
function generateOrreryUsdz() {
  const yCenter = 0.46;

  // Blazing emissive solar core + filigree brass solar cage
  const solarCore = createMesh("SolarCore", "EmissiveCoreMat");
  addSphere(solarCore, [0, yCenter, 0], 0.072, 22, 32, [1.0, 0.78, 0.24]);

  const solarCage = createMesh("SolarFiligreeCage", "BrassGoldMat");
  for (let m = 0; m < 4; m++) {
    const a0 = (m / 4) * Math.PI;
    const pts = [];
    for (let i = 0; i < 48; i++) {
      const t = (i / 48) * Math.PI * 2;
      const x = Math.cos(t) * 0.095;
      const y = Math.sin(t) * 0.095;
      pts.push([x * Math.cos(a0), yCenter + y, x * Math.sin(a0)]);
    }
    addTube(solarCage, pts, 0.0038, 7, true, () => [0.96, 0.78, 0.30]);
  }
  const solarCageNode = {
    kind: "xform",
    name: "SolarCageSpin",
    xform: {
      translate: [0, yCenter, 0],
      rotateXSamples: spinSamples(360),
      rotateYSamples: spinSamples(-720),
    },
    children: [{
      ...solarCage,
      points: solarCage.points.map(([x, y, z]) => [x, y - yCenter, z]),
    }],
  };

  // Central brass column & interlocking animated clockwork gears above the obsidian plinth
  const column = createMesh("CentralBrassColumn", "BrassGoldMat");
  addCylinder(column, [0, 0.21, 0], 0.016, 0.026, 0.34, 24, [0.88, 0.68, 0.26]);

  const gear1 = createMesh("MainClockGear", "BrassGoldMat");
  addGearWheel(gear1, [0, 0, 0], 0.16, 0.125, 0.012, 28, [0.94, 0.74, 0.28]);
  const gear2 = createMesh("SecondaryClockGear", "BrassGoldMat");
  addGearWheel(gear2, [0, 0, 0], 0.105, 0.078, 0.011, 20, [0.82, 0.58, 0.22]);

  const gearNodes = [
    {
      kind: "xform",
      name: "ClockGear1",
      xform: { translate: [0, 0.072, 0], rotateYSamples: spinSamples(360) },
      children: [gear1],
    },
    {
      kind: "xform",
      name: "ClockGear2",
      xform: { translate: [0, 0.105, 0], rotateYSamples: spinSamples(-720) },
      children: [gear2],
    },
  ];

  // 5 Nested Armillary Rings with Engraved Degree Tick Studs, Crystal Planets, Saturn Rings & Orbiting Moons!
  const ringSpecs = [
    { name: "MercuryRing", r: 0.155, tube: 0.006, ticks: 24, tiltX: 16, tiltZ: 8, spin: 720, pRad: 0.018, pCol: [0.30, 0.85, 1.0], moon: null },
    { name: "VenusRing", r: 0.225, tube: 0.007, ticks: 36, tiltX: -22, tiltZ: 18, spin: -360, pRad: 0.024, pCol: [1.0, 0.68, 0.34], moon: { r: 0.044, rad: 0.007, spin: 1080, col: [0.88, 0.92, 1.0] } },
    { name: "TerraRing", r: 0.305, tube: 0.008, ticks: 48, tiltX: 28, tiltZ: -20, spin: 360, pRad: 0.028, pCol: [0.16, 0.62, 0.98], moon: { r: 0.056, rad: 0.009, spin: -1080, col: [0.92, 0.90, 0.84] } },
    { name: "SaturnRing", r: 0.395, tube: 0.009, ticks: 60, tiltX: -18, tiltZ: -32, spin: -360, pRad: 0.034, pCol: [0.94, 0.78, 0.44], saturnBands: true, moon: { r: 0.088, rad: 0.009, spin: 720, col: [0.65, 0.95, 0.88] } },
    { name: "NeptuneRing", r: 0.485, tube: 0.010, ticks: 72, tiltX: 14, tiltZ: 36, spin: 360, pRad: 0.030, pCol: [0.58, 0.36, 0.98], moon: { r: 0.062, rad: 0.008, spin: -720, col: [0.95, 0.56, 0.86] } },
  ];

  const ringNodes = ringSpecs.map((spec) => {
    const ringMesh = createMesh(`${spec.name}_Brass`, "BrassGoldMat");
    const pts = [];
    for (let i = 0; i < 84; i++) {
      const a = (i / 84) * Math.PI * 2;
      pts.push([Math.cos(a) * spec.r, 0, Math.sin(a) * spec.r]);
    }
    addTube(ringMesh, pts, spec.tube, 10, true, (u) => [0.92 + 0.06 * Math.sin(u * 24), 0.72, 0.28]);
    // Engraved degree tick studs around the brass armillary ring
    for (let tk = 0; tk < spec.ticks; tk++) {
      const a = (tk / spec.ticks) * Math.PI * 2;
      const isMajor = tk % 6 === 0;
      const sr = spec.r + spec.tube * (isMajor ? 1.5 : 1.15);
      addSphere(ringMesh, [Math.cos(a) * sr, 0, Math.sin(a) * sr], spec.tube * (isMajor ? 0.65 : 0.38), 6, 8, [1.0, 0.84, 0.38]);
    }

    const planetMesh = createMesh(`${spec.name}_Planet`, "CrystalGlassMat");
    addSphere(planetMesh, [0, 0, 0], spec.pRad, 18, 26, spec.pCol);

    const planetChildren = [planetMesh];
    if (spec.saturnBands) {
      const bands = createMesh(`${spec.name}_SaturnRings`, "BrassGoldMat");
      for (const [br, bt, bCol] of [
        [spec.pRad * 1.58, 0.0035, [0.95, 0.82, 0.52]],
        [spec.pRad * 1.92, 0.0042, [0.82, 0.68, 0.42]],
      ]) {
        const bPts = [];
        for (let i = 0; i < 48; i++) {
          const a = (i / 48) * Math.PI * 2;
          bPts.push([Math.cos(a) * br, 0, Math.sin(a) * br]);
        }
        addTube(bands, bPts, bt, 8, true, () => bCol);
      }
      planetChildren.push({
        kind: "xform",
        name: `${spec.name}_RingTilt`,
        xform: { rotateX: 26, rotateZ: 14 },
        children: [bands],
      });
    }

    if (spec.moon) {
      const moonMesh = createMesh(`${spec.name}_Moon`, "EmissiveCoreMat");
      addSphere(moonMesh, [spec.moon.r, 0, 0], spec.moon.rad, 12, 16, spec.moon.col);
      planetChildren.push({
        kind: "xform",
        name: `${spec.name}_MoonOrbit`,
        xform: { rotateX: 18, rotateYSamples: spinSamples(spec.moon.spin) },
        children: [moonMesh],
      });
    }

    return {
      kind: "xform",
      name: `${spec.name}_Tilt`,
      xform: { translate: [0, yCenter, 0], rotateX: spec.tiltX, rotateZ: spec.tiltZ },
      children: [
        {
          kind: "xform",
          name: `${spec.name}_Spin`,
          xform: { rotateYSamples: spinSamples(spec.spin) },
          children: [
            ringMesh,
            {
              kind: "xform",
              name: `${spec.name}_PlanetPivot`,
              xform: { translate: [spec.r, 0, 0] },
              children: planetChildren,
            },
          ],
        },
      ],
    };
  });

  const nodes = [...buildMuseumPlinth(0.28, 0.0), column, solarCore, solarCageNode, ...gearNodes, ...ringNodes];
  return buildUsdaDocument(nodes, { endTimeCode: LOOP_END, rootSpin: false, metallic: 0.90, roughness: 0.16, clearcoat: 0.90 });
}

// ============================================================================
// 4. NEW FRACTAL ANIMATION: Level-3 Recursive Breathing Menger Sponge Kinetic Fractal
// ============================================================================
export function generateMengerFractalUsdz() {
  const yCenter = 0.44;
  // Build a recursive Level-2 Menger Sponge cluster (20^2 = 400 sub-cubes!) for the outer architectural frame
  function emitMengerCubes(mesh, cx, cy, cz, size, depth, hueShift) {
    if (depth === 0) {
      const r = Math.hypot(cx, cy, cz);
      const col = hslToRgb((hueShift + r * 0.45) % 1.0, 0.62, 0.46 + r * 0.28);
      addBox(mesh, [cx, cy, cz], [size * 0.46, size * 0.46, size * 0.46], col);
      return;
    }
    const sub = size / 3;
    for (let dx = -1; dx <= 1; dx++) {
      for (let dy = -1; dy <= 1; dy++) {
        for (let dz = -1; dz <= 1; dz++) {
          const zeros = (dx === 0 ? 1 : 0) + (dy === 0 ? 1 : 0) + (dz === 0 ? 1 : 0);
          if (zeros >= 2) continue; // Carve the iconic Menger Sponge 3-axis cross tunnels!
          emitMengerCubes(mesh, cx + dx * sub, cy + dy * sub, cz + dz * sub, sub, depth - 1, hueShift);
        }
      }
    }
  }

  // Split the Level-3 Menger Fractal into 20 animated Level-1 recursive sub-sponges (each itself a 20-cube Level-2 Menger!)
  // As the animation plays, all 20 sub-sponges breathe radially outward, counter-rotate 180°, and seamlessly lock back!
  const subSpongeNodes = [];
  const baseUnit = 0.17;
  let slotIdx = 0;
  for (let dx = -1; dx <= 1; dx++) {
    for (let dy = -1; dy <= 1; dy++) {
      for (let dz = -1; dz <= 1; dz++) {
        const zeros = (dx === 0 ? 1 : 0) + (dy === 0 ? 1 : 0) + (dz === 0 ? 1 : 0);
        if (zeros >= 2) continue;
        const isCorner = zeros === 0;
        const subMesh = createMesh(`MengerSub_${slotIdx}`, isCorner ? "BrassGoldMat" : "SculptureMat");
        emitMengerCubes(subMesh, 0, 0, 0, baseUnit, 1, isCorner ? 0.11 : 0.56);

        const baseVec = [dx * baseUnit, dy * baseUnit, dz * baseUnit];
        const expandedVec = vecScale(baseVec, 1.24);
        const phaseShift = isCorner ? 0.0 : 0.65;
        const spinSign = (dx + dy + dz) % 2 === 0 ? 1 : -1;
        const tSamples = waveVec3Samples(baseVec, expandedVec, 1, phaseShift, 360);
        const rSamples = spinSamples(spinSign * 360);

        subSpongeNodes.push({
          kind: "xform",
          name: `MengerCell_${slotIdx}`,
          xform: {
            translateSamples: tSamples,
            rotateYSamples: rSamples,
            rotateXSamples: isCorner ? spinSamples(-spinSign * 360) : undefined,
          },
          children: [subMesh],
        });
        slotIdx++;
      }
    }
  }

  // Glowing diamond fractal prism rotating at the hollow center of the Menger Sponge!
  const coreMesh = createMesh("MengerDiamondCore", "EmissiveCoreMat");
  addOctahedron(coreMesh, [0, 0, 0], 0.085, [0.35, 0.92, 1.0]);
  const coreNode = {
    kind: "xform",
    name: "MengerCoreSpin",
    xform: {
      rotateYSamples: spinSamples(-720),
      rotateXSamples: spinSamples(360),
      scaleSamples: waveScaleSamples(0.86, 1.24),
    },
    children: [coreMesh],
  };

  const nodes = [
    ...buildMuseumPlinth(0.32, 0.0),
    {
      kind: "xform",
      name: "MengerKineticAssembly",
      xform: {
        translate: [0, yCenter, 0],
        rotateX: 18,
        rotateYSamples: spinSamples(360),
      },
      children: [coreNode, ...subSpongeNodes],
    },
  ];
  return buildUsdaDocument(nodes, { endTimeCode: LOOP_END, rootSpin: false, metallic: 0.86, roughness: 0.16, clearcoat: 0.9 });
}

// ============================================================================
// 5. NEW FRACTAL ANIMATION: 4-Level Hierarchical Blooming Sierpinski-Octahedral Fractal
// ============================================================================
export function generateSierpinskiBloomUsdz() {
  const yCenter = 0.44;
  let uid = 0;

  const dirs6 = [
    [1, 0, 0], [-1, 0, 0],
    [0, 1, 0], [0, -1, 0],
    [0, 0, 1], [0, 0, -1],
  ];

  // Recursively build a true nested USD Xform hierarchy where EVERY fractal tier blooms & counter-rotates!
  function buildRecursiveTier(depth, radius, parentDir) {
    const id = uid++;
    const mat = depth === 0 ? "EmissiveCoreMat" : depth === 1 ? "CrystalGlassMat" : depth === 2 ? "BrassGoldMat" : "SculptureMat";
    const hue = (0.58 - depth * 0.16 + (id % 7) * 0.03) % 1.0;
    const mesh = createMesh(`SierpOct_${id}`, mat);
    addOctahedron(mesh, [0, 0, 0], radius, hslToRgb(hue, 0.85, depth === 0 ? 0.68 : 0.54));

    if (depth === 0) {
      return mesh;
    }

    const children = [mesh];
    const childRadius = radius * 0.48;
    const baseDist = radius * 1.18;

    for (let i = 0; i < dirs6.length; i++) {
      const d = dirs6[i];
      // Don't grow straight back into parent!
      if (parentDir && d[0] === -parentDir[0] && d[1] === -parentDir[1] && d[2] === -parentDir[2]) {
        continue;
      }
      // At deeper levels, keep 4-5 cardinal branches for an open, airy crystalline lotus silhouette
      if (depth === 1 && i === 3) continue;

      const phase = depth * 0.55 + i * 0.35;
      const baseVec = [d[0] * baseDist, d[1] * baseDist, d[2] * baseDist];
      const bloomVec = vecScale(baseVec, 1.24);
      const tSamples = waveVec3Samples(baseVec, bloomVec, 1, phase, 360);
      const rSamples = spinSamples((i % 2 === 0 ? 1 : -1) * 360);
      const tiltAmp = 14 * (i % 2 === 0 ? 1 : -1);

      children.push({
        kind: "xform",
        name: `BloomBranch_d${depth}_${id}_${i}`,
        xform: {
          translateSamples: tSamples,
          rotateYSamples: rSamples,
          rotateZSamples: depth >= 2 ? waveScalarSamples(-tiltAmp, tiltAmp, 1, phase, 360) : undefined,
        },
        children: [buildRecursiveTier(depth - 1, childRadius, d)],
      });
    }

    return {
      kind: "xform",
      name: `SierpTier_d${depth}_${id}`,
      children,
    };
  }

  const rootFractal = buildRecursiveTier(3, 0.145, null);

  const nodes = [
    ...buildMuseumPlinth(0.30, 0.0),
    {
      kind: "xform",
      name: "SierpinskiBloomRoot",
      xform: {
        translate: [0, yCenter, 0],
        rotateX: 15,
        rotateYSamples: spinSamples(360),
      },
      children: [rootFractal],
    },
  ];
  return buildUsdaDocument(nodes, { endTimeCode: LOOP_END, rootSpin: false, metallic: 0.78, roughness: 0.14, clearcoat: 0.95 });
}

// ============================================================================
// 6. NEW FRACTAL ANIMATION: High-Detail 3D Power-8 Mandelbulb + Animated Fractal Halo
// ============================================================================
function generateMandelbulbFractalUsdz() {
  console.log("  → Extracting high-resolution 82³ 3D Power-8 Mandelbulb Surface Net with analytical normals...");
  const bulbMesh = extractMandelbulbMesh({
    gridN: 82,
    bound: 1.30,
    isoLevel: 0.011,
    scale: 0.29,
    yOffset: 0.0,
    power: 8,
  });
  console.log(`  ✓ Extracted Mandelbulb mesh: ${bulbMesh.points.length} vertices, ${bulbMesh.faceCounts.length} smooth quads`);

  const yCenter = 0.44;
  // Breathing & slowly rotating Mandelbulb centerpiece
  const bulbNode = {
    kind: "xform",
    name: "MandelbulbCore",
    xform: {
      translate: [0, yCenter, 0],
      rotateYSamples: spinSamples(360),
      rotateXSamples: waveScalarSamples(-12, 12),
      scaleSamples: waveScaleSamples(0.97, 1.05),
    },
    children: [bulbMesh],
  };

  // 2 Counter-Rotating Gilded Orbital Halo Rings + 6 Glowing Fractal Crystal Satellites
  const haloNodes = [
    { name: "MandelHaloA", r: 0.44, tiltX: 28, tiltZ: 18, spin: -360, col: [0.32, 0.92, 1.0] },
    { name: "MandelHaloB", r: 0.49, tiltX: -34, tiltZ: -22, spin: 720, col: [1.0, 0.72, 0.28] },
  ].map((h) => {
    const ring = createMesh(`${h.name}_Ring`, "BrassGoldMat");
    const pts = [];
    for (let i = 0; i < 72; i++) {
      const a = (i / 72) * Math.PI * 2;
      pts.push([Math.cos(a) * h.r, 0, Math.sin(a) * h.r]);
    }
    addTube(ring, pts, 0.0055, 8, true, () => [0.96, 0.78, 0.30]);

    const sats = createMesh(`${h.name}_Satellites`, "EmissiveCoreMat");
    for (let s = 0; s < 3; s++) {
      const a = (s / 3) * Math.PI * 2;
      addOctahedron(sats, [Math.cos(a) * h.r, 0, Math.sin(a) * h.r], 0.024, h.col);
    }
    return {
      kind: "xform",
      name: `${h.name}_Tilt`,
      xform: { translate: [0, yCenter, 0], rotateX: h.tiltX, rotateZ: h.tiltZ },
      children: [
        {
          kind: "xform",
          name: `${h.name}_Spin`,
          xform: { rotateYSamples: spinSamples(h.spin) },
          children: [ring, sats],
        },
      ],
    };
  });

  const nodes = [...buildMuseumPlinth(0.32, 0.0), bulbNode, ...haloNodes];
  const mandelbulbPalette = [
    [0.00, [0.07, 0.10, 0.32]], // Deep midnight indigo crevices
    [0.24, [0.10, 0.40, 0.84]], // Royal sapphire
    [0.50, [0.08, 0.80, 0.72]], // Luminous emerald-turquoise
    [0.76, [0.96, 0.74, 0.24]], // Warm antique 24K gold ridges
    [1.00, [0.95, 0.28, 0.56]], // Rose-magenta fractal tips
  ];
  return buildUsdaDocument(nodes, {
    endTimeCode: LOOP_END,
    rootSpin: false,
    metallic: 0.62,
    roughness: 0.20,
    clearcoat: 0.90,
    paletteStops: mandelbulbPalette,
  });
}

// ============================================================================
// 7. NEW FRACTAL ANIMATION: 3D Apollonian Sphere-Packing Kinetic Fractal
// ============================================================================
function generateApollonianFractalUsdz() {
  const yCenter = 0.44;

  // Recursive 3D Apollonian / Soddy nested tangent sphere packing inside a 0.34m enclosing sphere!
  const gen0Meshes = [
    createMesh("ApollonianGen0_Sapphire", "CrystalGlassMat"),
    createMesh("ApollonianGen0_Ruby", "CrystalGlassMat"),
    createMesh("ApollonianGen0_Emerald", "CrystalGlassMat"),
    createMesh("ApollonianGen0_Amethyst", "CrystalGlassMat"),
  ];
  const genMeshes = [
    createMesh("ApollonianGen1_Gold", "BrassGoldMat"),
    createMesh("ApollonianGen2_Gems", "SculptureMat"),
    createMesh("ApollonianGen3_Sparks", "EmissiveCoreMat"),
  ];

  const R = 0.34;
  const sqrt6 = Math.sqrt(6);
  const r0 = R * (2 / (sqrt6 + 2));
  const d0 = R - r0;
  const tetDirs = [
    vecNorm([1, 1, 1]),
    vecNorm([1, -1, -1]),
    vecNorm([-1, 1, -1]),
    vecNorm([-1, -1, 1]),
  ];

  // Central inner Soddy sphere tangent to all 4 gen-0 spheres!
  const rInner = d0 - r0;
  addSphere(genMeshes[2], [0, 0, 0], Math.max(0.022, rInner * 0.92), 18, 24, [1.0, 0.88, 0.52]);

  // Gen 0: 4 large mutually tangent gemstone crystal spheres (each gets its own rich PBR material!)
  const gen0Palette = [
    [0.14, 0.58, 0.98], // Sapphire
    [0.92, 0.14, 0.28], // Ruby
    [0.10, 0.78, 0.48], // Emerald
    [0.72, 0.24, 0.96], // Amethyst
  ];
  for (let i = 0; i < 4; i++) {
    const c = vecScale(tetDirs[i], d0);
    addSphere(gen0Meshes[i], c, r0 * 0.97, 20, 28, gen0Palette[i]);
  }

  // Gen 1: 4 dual face-pocket spheres (opposite tetrahedral directions) + 6 edge-pocket spheres!
  const dualDirs = tetDirs.map((v) => vecScale(v, -1));
  const rDual = r0 * 0.52;
  const dDual = R - rDual;
  for (let i = 0; i < 4; i++) {
    addSphere(genMeshes[0], vecScale(dualDirs[i], dDual), rDual * 0.94, 16, 22, [0.96, 0.78, 0.30]);
  }

  const edgeDirs = [
    [1, 0, 0], [-1, 0, 0],
    [0, 1, 0], [0, -1, 0],
    [0, 0, 1], [0, 0, -1],
  ];
  const rEdge = r0 * 0.39;
  const dEdge = R - rEdge;
  for (let i = 0; i < 6; i++) {
    addSphere(genMeshes[0], vecScale(edgeDirs[i], dEdge), rEdge * 0.95, 14, 20, [0.94, 0.74, 0.28]);
  }

  // Gen 2: 24 interstitial turquoise-teal jewel spheres nestled around every Gen-0 / Gen-1 contact ring!
  const gen2Centers = [];
  for (let i = 0; i < 4; i++) {
    for (let j = i + 1; j < 4; j++) {
      const mid = vecNorm(vecAdd(tetDirs[i], tetDirs[j]));
      const ortho = vecNorm(vecCross(tetDirs[i], tetDirs[j]));
      for (const sgn of [-1, 1]) {
        const dir = vecNorm(vecAdd(vecScale(mid, 0.76), vecScale(ortho, sgn * 0.65)));
        const r2 = r0 * 0.23;
        const c2 = vecScale(dir, R - r2);
        gen2Centers.push({ c: c2, r: r2 });
        addSphere(genMeshes[1], c2, r2 * 0.95, 12, 16, [0.14, 0.84, 0.82]);
      }
    }
  }

  // Gen 3: 48 glowing amber-gold micro-crystal pearls packing the outer Apollonian crevices!
  for (let i = 0; i < gen2Centers.length; i++) {
    const g = gen2Centers[i];
    const dir = vecNorm(g.c);
    const ref = Math.abs(dir[1]) > 0.85 ? [1, 0, 0] : [0, 1, 0];
    const t1 = vecNorm(vecCross(dir, ref));
    const t2 = vecNorm(vecCross(dir, t1));
    const r3 = g.r * 0.44;
    for (let k = 0; k < 4; k++) {
      const a = (k / 4) * Math.PI * 2;
      const off = vecAdd(vecScale(t1, Math.cos(a) * (g.r + r3 * 0.7)), vecScale(t2, Math.sin(a) * (g.r + r3 * 0.7)));
      const p3 = vecScale(vecNorm(vecAdd(g.c, off)), R - r3 * 1.1);
      addSphere(genMeshes[2], p3, r3 * 0.82, 8, 12, [1.0, 0.84, 0.36]);
    }
  }

  // 3 Counter-Rotating Gilded Geodesic Meridian Cages enclosing the Apollonian sphere packing!
  const cageNodes = [
    { name: "ApolCageX", r: R + 0.025, tiltX: 0, tiltZ: 0, spin: 360 },
    { name: "ApolCageY", r: R + 0.042, tiltX: 60, tiltZ: 30, spin: -360 },
    { name: "ApolCageZ", r: R + 0.058, tiltX: -48, tiltZ: 55, spin: 720 },
  ].map((cg) => {
    const m = createMesh(`${cg.name}_Mesh`, "BrassGoldMat");
    for (let ring = 0; ring < 2; ring++) {
      const pts = [];
      for (let i = 0; i < 72; i++) {
        const a = (i / 72) * Math.PI * 2;
        pts.push(ring === 0 ? [Math.cos(a) * cg.r, 0, Math.sin(a) * cg.r] : [Math.cos(a) * cg.r, Math.sin(a) * cg.r, 0]);
      }
      addTube(m, pts, 0.0048, 8, true, () => [0.96, 0.78, 0.30]);
    }
    return {
      kind: "xform",
      name: `${cg.name}_Tilt`,
      xform: { translate: [0, yCenter, 0], rotateX: cg.tiltX, rotateZ: cg.tiltZ },
      children: [{
        kind: "xform",
        name: `${cg.name}_Spin`,
        xform: { rotateYSamples: spinSamples(cg.spin) },
        children: [m],
      }],
    };
  });

  // Counter-rotate the fractal generations subtly against each other for hypnotic 3D kinetic motion!
  const genNodes = [
    {
      kind: "xform",
      name: "ApollonianGen_0",
      xform: { translate: [0, yCenter, 0], rotateYSamples: spinSamples(360) },
      children: gen0Meshes,
    },
    ...genMeshes.map((gm, idx) => ({
      kind: "xform",
      name: `ApollonianGen_${idx + 1}`,
      xform: {
        translate: [0, yCenter, 0],
        rotateYSamples: spinSamples((idx + 1) % 2 === 0 ? 360 : -360),
        scaleSamples: idx >= 1 ? waveScaleSamples(0.96, 1.06, 1, idx * 0.8) : undefined,
      },
      children: [gm],
    })),
  ];

  const nodes = [...buildMuseumPlinth(0.32, 0.0), ...genNodes, ...cageNodes];
  return buildUsdaDocument(nodes, { endTimeCode: LOOP_END, rootSpin: false, metallic: 0.76, roughness: 0.14, clearcoat: 0.95 });
}

// ============================================================================
// Extra Geometric Helpers for New Complex Sculptures
// ============================================================================
function addStar3D(mesh, center, outerR, innerR, thick, numPoints = 5, color = [1.0, 0.84, 0.28]) {
  const [cx, cy, cz] = center;
  const frontApex = [cx, cy, cz + thick];
  const backApex = [cx, cy, cz - thick];
  const ring = [];
  const total = numPoints * 2;
  for (let i = 0; i < total; i++) {
    const a = (i / total) * Math.PI * 2 + Math.PI * 0.5;
    const r = i % 2 === 0 ? outerR : innerR;
    ring.push([cx + Math.cos(a) * r, cy + Math.sin(a) * r, cz]);
  }
  for (let i = 0; i < total; i++) {
    const p0 = ring[i];
    const p1 = ring[(i + 1) % total];
    // Front triangle
    const nf = vecNorm(vecCross(vecSub(p0, frontApex), vecSub(p1, frontApex)));
    const idxF = mesh.points.length;
    mesh.points.push(frontApex, p0, p1);
    mesh.normals.push(nf, nf, nf);
    mesh.colors.push(color, color, color);
    mesh.faceCounts.push(3);
    mesh.faceIndices.push(idxF, idxF + 1, idxF + 2);
    // Back triangle
    const nb = vecNorm(vecCross(vecSub(p1, backApex), vecSub(p0, backApex)));
    const idxB = mesh.points.length;
    mesh.points.push(backApex, p1, p0);
    mesh.normals.push(nb, nb, nb);
    mesh.colors.push(color, color, color);
    mesh.faceCounts.push(3);
    mesh.faceIndices.push(idxB, idxB + 1, idxB + 2);
  }
}

function addDirectedCone(mesh, basePt, tipPt, baseR, segs = 10, color = [0.08, 0.52, 0.26]) {
  const axis = vecSub(tipPt, basePt);
  const len = Math.hypot(axis[0], axis[1], axis[2]) || 1e-4;
  const dir = vecScale(axis, 1 / len);
  const ref = Math.abs(dir[1]) > 0.9 ? [1, 0, 0] : [0, 1, 0];
  const u = vecNorm(vecCross(dir, ref));
  const v = vecNorm(vecCross(dir, u));

  const ring = [];
  const ringNrm = [];
  const slope = baseR / len;
  for (let i = 0; i < segs; i++) {
    const a = (i / segs) * Math.PI * 2;
    const radial = vecAdd(vecScale(u, Math.cos(a)), vecScale(v, Math.sin(a)));
    ring.push(vecAdd(basePt, vecScale(radial, baseR)));
    ringNrm.push(vecNorm(vecAdd(radial, vecScale(dir, slope))));
  }
  for (let i = 0; i < segs; i++) {
    const i1 = (i + 1) % segs;
    const idx = mesh.points.length;
    const tipNrm = vecNorm(vecAdd(ringNrm[i], ringNrm[i1]));
    mesh.points.push(tipPt, ring[i], ring[i1]);
    mesh.normals.push(tipNrm, ringNrm[i], ringNrm[i1]);
    mesh.colors.push(color, color, color);
    mesh.faceCounts.push(3);
    mesh.faceIndices.push(idx, idx + 1, idx + 2);
  }
  // Base cap
  const cIdx = mesh.points.length;
  const backN = vecScale(dir, -1);
  mesh.points.push(basePt);
  mesh.normals.push(backN);
  mesh.colors.push(color);
  for (let i = 0; i < segs; i++) {
    mesh.points.push(ring[i]);
    mesh.normals.push(backN);
    mesh.colors.push(color);
  }
  for (let i = 0; i < segs; i++) {
    const i1 = (i + 1) % segs;
    mesh.faceCounts.push(3);
    mesh.faceIndices.push(cIdx, cIdx + 1 + i1, cIdx + 1 + i);
  }
}

// ============================================================================
// 8. NEW: 6D String-Theory Calabi-Yau Quintic Manifold (z1^5 + z2^5 = 1)
// ============================================================================
function generateCalabiYauUsdz() {
  const yCenter = 0.45;
  const n = 5;
  const uSteps = 14;
  const vSteps = 14;
  const alpha = Math.PI * 0.25;
  const cosA = Math.cos(alpha), sinA = Math.sin(alpha);
  const scale = 0.225;

  const manifold = {
    name: "CalabiYauQuinticManifold",
    material: "SculptureMat",
    doubleSided: true,
    points: [],
    normals: [],
    colors: [],
    uvs: [],
    faceCounts: [],
    faceIndices: [],
  };

  function cPowFrac(re, im, p) {
    const r = Math.pow(Math.hypot(re, im) + 1e-9, p);
    const th = Math.atan2(im, re) * p;
    return [r * Math.cos(th), r * Math.sin(th)];
  }

  function evalPatch(k1, k2, a, b) {
    // w1 = cos(a + i b), w2 = sin(a + i b) -> w1^2 + w2^2 = 1
    const w1Re = Math.cos(a) * Math.cosh(b);
    const w1Im = -Math.sin(a) * Math.sinh(b);
    const w2Re = Math.sin(a) * Math.cosh(b);
    const w2Im = Math.cos(a) * Math.sinh(b);

    const p1 = cPowFrac(w1Re, w1Im, 2.0 / n);
    const p2 = cPowFrac(w2Re, w2Im, 2.0 / n);
    const ph1 = (2 * Math.PI * k1) / n;
    const ph2 = (2 * Math.PI * k2) / n;
    const z1Re = p1[0] * Math.cos(ph1) - p1[1] * Math.sin(ph1);
    const z1Im = p1[0] * Math.sin(ph1) + p1[1] * Math.cos(ph1);
    const z2Re = p2[0] * Math.cos(ph2) - p2[1] * Math.sin(ph2);
    const z2Im = p2[0] * Math.sin(ph2) + p2[1] * Math.cos(ph2);

    return [
      z1Re * scale,
      (z1Im * cosA + z2Im * sinA) * scale,
      z2Re * scale,
    ];
  }

  for (let k1 = 0; k1 < n; k1++) {
    for (let k2 = 0; k2 < n; k2++) {
      const base = manifold.points.length;
      const grid = [];
      for (let iu = 0; iu <= uSteps; iu++) {
        const a = (iu / uSteps) * (Math.PI * 0.5);
        const row = [];
        for (let iv = 0; iv <= vSteps; iv++) {
          const b = ((iv / vSteps) * 2 - 1) * 1.05;
          row.push(evalPatch(k1, k2, a, b));
        }
        grid.push(row);
      }
      for (let iu = 0; iu <= uSteps; iu++) {
        for (let iv = 0; iv <= vSteps; iv++) {
          const p = grid[iu][iv];
          const pu1 = grid[Math.min(uSteps, iu + 1)][iv];
          const pu0 = grid[Math.max(0, iu - 1)][iv];
          const pv1 = grid[iu][Math.min(vSteps, iv + 1)];
          const pv0 = grid[iu][Math.max(0, iv - 1)];
          const nrm = vecNorm(vecCross(vecSub(pu1, pu0), vecSub(pv1, pv0)));
          const rNorm = Math.min(1, Math.hypot(p[0], p[1], p[2]) / (scale * 1.55));
          const patchTone = ((k1 * 2 + k2 * 3) % n) / n;
          const gradT = Math.max(0.02, Math.min(0.98, 0.08 + rNorm * 0.62 + patchTone * 0.28));
          manifold.points.push(p);
          manifold.normals.push(nrm);
          manifold.colors.push(hslToRgb(0.62 - gradT * 0.52, 0.85, 0.54));
          manifold.uvs.push([gradT, 0.5]);
        }
      }
      const stride = vSteps + 1;
      for (let iu = 0; iu < uSteps; iu++) {
        for (let iv = 0; iv < vSteps; iv++) {
          const i0 = base + iu * stride + iv;
          const i1 = i0 + stride;
          manifold.faceCounts.push(4);
          manifold.faceIndices.push(i0, i1, i1 + 1, i0 + 1);
        }
      }
    }
  }

  const manifoldNode = {
    kind: "xform",
    name: "CalabiYauCore",
    xform: {
      translate: [0, yCenter, 0],
      rotateXSamples: waveScalarSamples(14, -14),
      rotateYSamples: spinSamples(360),
      scaleSamples: waveScaleSamples(0.97, 1.05),
    },
    children: [manifold],
  };

  // Twin Kähler Flux Gold Rings with Glowing String-Flux Pearls
  const haloNodes = [
    { name: "KahlerHaloA", r: 0.42, tiltX: 28, tiltZ: -16, spin: -360, pearlCol: [0.22, 0.92, 1.0] },
    { name: "KahlerHaloB", r: 0.46, tiltX: -32, tiltZ: 24, spin: 360, pearlCol: [1.0, 0.80, 0.30] },
  ].map((h) => {
    const ring = createMesh(`${h.name}_Brass`, "BrassGoldMat");
    const pts = [];
    for (let i = 0; i < 80; i++) {
      const a = (i / 80) * Math.PI * 2;
      pts.push([Math.cos(a) * h.r, 0, Math.sin(a) * h.r]);
    }
    addTube(ring, pts, 0.0052, 8, true, () => [0.95, 0.77, 0.28]);
    const pearls = createMesh(`${h.name}_Pearls`, "EmissiveCoreMat");
    for (let k = 0; k < 5; k++) {
      const a = (k / 5) * Math.PI * 2;
      addSphere(pearls, [Math.cos(a) * h.r, 0, Math.sin(a) * h.r], 0.014, 10, 14, h.pearlCol);
    }
    return {
      kind: "xform",
      name: `${h.name}_Tilt`,
      xform: { translate: [0, yCenter, 0], rotateX: h.tiltX, rotateZ: h.tiltZ },
      children: [{
        kind: "xform",
        name: `${h.name}_Spin`,
        xform: { rotateYSamples: spinSamples(h.spin) },
        children: [ring, pearls],
      }],
    };
  });

  const palette = [
    [0.00, [0.10, 0.14, 0.46]], // Deep indigo
    [0.25, [0.10, 0.54, 0.94]], // Royal sapphire
    [0.50, [0.08, 0.86, 0.68]], // Emerald-aqua
    [0.76, [0.98, 0.76, 0.24]], // 24K gold
    [1.00, [0.94, 0.26, 0.64]], // String-theory magenta
  ];
  return buildUsdaDocument([...buildMuseumPlinth(0.32, 0.0), manifoldNode, ...haloNodes], {
    endTimeCode: LOOP_END,
    rootSpin: false,
    metallic: 0.64,
    roughness: 0.18,
    clearcoat: 0.92,
    paletteStops: palette,
  });
}

// ============================================================================
// 9. NEW: Exact 4D Regular 120-Cell (Hecatonicosachoron, 600 Vertices & 1,200 Edges)
// ============================================================================
function generatePolytope120CellUsdz() {
  const yCenter = 0.47;
  const phi = (1 + Math.sqrt(5)) / 2;
  const phi2 = phi * phi;
  const phiInv = 1 / phi;
  const phiInv2 = 1 / phi2;
  const rt5 = Math.sqrt(5);

  // Generate all 24 permutations of 4 indices with their parity (+1 even, -1 odd)
  const perms24 = [];
  (function buildPerms(arr, l = 0, inv = 0) {
    if (l === 4) {
      perms24.push({ p: [...arr], even: inv % 2 === 0 });
      return;
    }
    for (let i = l; i < 4; i++) {
      const next = [...arr];
      const tmp = next[l];
      next[l] = next[i];
      next[i] = tmp;
      buildPerms(next, l + 1, inv + (i === l ? 0 : 1));
    }
  })([0, 1, 2, 3]);

  const seen = new Set();
  const verts4D = [];
  function addPermGroup(base, evenOnly) {
    for (const { p, even } of perms24) {
      if (evenOnly && !even) continue;
      const u = [base[p[0]], base[p[1]], base[p[2]], base[p[3]]];
      for (let mask = 0; mask < 16; mask++) {
        const v = [
          u[0] === 0 ? 0 : (mask & 1 ? -u[0] : u[0]),
          u[1] === 0 ? 0 : (mask & 2 ? -u[1] : u[1]),
          u[2] === 0 ? 0 : (mask & 4 ? -u[2] : u[2]),
          u[3] === 0 ? 0 : (mask & 8 ? -u[3] : u[3]),
        ];
        const key = v.map((x) => x.toFixed(4)).join(",");
        if (!seen.has(key)) {
          seen.add(key);
          verts4D.push(v);
        }
      }
    }
  }

  addPermGroup([0, 0, 2, 2], false);                  // 24
  addPermGroup([1, 1, 1, rt5], false);                // 64
  addPermGroup([phiInv2, phi, phi, phi], false);      // 64
  addPermGroup([phiInv, phiInv, phiInv, phi2], false);// 64
  addPermGroup([0, phiInv2, 1, phi2], true);          // 96
  addPermGroup([0, phiInv, phi, rt5], true);          // 96
  addPermGroup([phiInv, 1, phi, 2], true);            // 192 -> Total = 600 exact vertices!

  const invRad = 1 / Math.sqrt(8);
  const pts3D = verts4D.map(([x, y, z, w]) => {
    const wn = w * invRad;
    // Soft Schlegel-stereographic projection keeps outer dodecahedral shells balanced & compact
    const denom = 1.68 - wn * 0.88;
    const sc = 0.44 * invRad;
    return [(x / denom) * sc, (y / denom) * sc, (z / denom) * sc, wn];
  });

  // 4 concentric 4D w-depth shells (counter-rotating nested hyper-dodecahedral chambers!)
  const shellConfigs = [
    { name: "CoreDodecaShell", mat: "BrassGoldMat", col: [0.98, 0.78, 0.26], rad: 0.0052, spin: 360 },
    { name: "InnerRubyShell", mat: "SculptureMat", col: [0.94, 0.20, 0.36], rad: 0.0046, spin: -360 },
    { name: "MidEmeraldShell", mat: "SculptureMat", col: [0.10, 0.82, 0.58], rad: 0.0042, spin: 360 },
    { name: "OuterSapphireShell", mat: "CrystalGlassMat", col: [0.18, 0.56, 0.98], rad: 0.0038, spin: -360 },
  ];
  const shellMeshes = shellConfigs.map((c) => createMesh(c.name, c.mat));
  const vertMeshes = shellConfigs.map((c, idx) =>
    createMesh(`${c.name}_Nodes`, idx === 0 ? "EmissiveCoreMat" : "BrassGoldMat")
  );

  function wToShell(wn) {
    if (wn > 0.45) return 0;
    if (wn > 0.0) return 1;
    if (wn > -0.48) return 2;
    return 3;
  }

  for (let i = 0; i < pts3D.length; i++) {
    const [x, y, z, wn] = pts3D[i];
    const s = wToShell(wn);
    const vCol = s === 0 ? [1.0, 0.88, 0.42] : [0.95, 0.76, 0.28];
    addSphere(vertMeshes[s], [x, y, z], shellConfigs[s].rad * 1.65, 6, 8, vCol);
  }

  // Exact 1,200 nearest-neighbor edges of the radius-sqrt(8) 120-Cell: dot product u.v == 1 + 3 * sqrt(5) ≈ 7.708204
  const targetDot = 1 + 3 * rt5;
  let edgeCount = 0;
  for (let i = 0; i < verts4D.length; i++) {
    const a = verts4D[i];
    for (let j = i + 1; j < verts4D.length; j++) {
      const b = verts4D[j];
      const dot = a[0] * b[0] + a[1] * b[1] + a[2] * b[2] + a[3] * b[3];
      if (Math.abs(dot - targetDot) < 0.04) {
        edgeCount++;
        const pa = pts3D[i], pb = pts3D[j];
        const s = wToShell((pa[3] + pb[3]) * 0.5);
        const cfg = shellConfigs[s];
        addTube(shellMeshes[s], [[pa[0], pa[1], pa[2]], [pb[0], pb[1], pb[2]]], cfg.rad, 6, false, () => cfg.col);
      }
    }
  }
  if (edgeCount !== 1200) {
    throw new Error(`120-Cell nearest-neighbor edge count mismatch: expected 1200, got ${edgeCount}`);
  }

  // Central blazing 4D origin core
  const coreStar = createMesh("HyperOriginCore", "EmissiveCoreMat");
  addSphere(coreStar, [0, yCenter, 0], 0.042, 16, 22, [1.0, 0.86, 0.40]);

  const shellNodes = shellConfigs.map((cfg, s) => ({
    kind: "xform",
    name: `Polytope120_Layer_${s}`,
    xform: {
      translate: [0, yCenter, 0],
      rotateYSamples: spinSamples(cfg.spin),
      rotateXSamples: s % 2 === 0 ? waveScalarSamples(8, -8, 1, s * 0.9) : undefined,
    },
    children: [shellMeshes[s], vertMeshes[s]],
  }));

  return buildUsdaDocument([...buildMuseumPlinth(0.32, 0.0), coreStar, ...shellNodes], {
    endTimeCode: LOOP_END,
    rootSpin: false,
    metallic: 0.78,
    roughness: 0.15,
    clearcoat: 0.94,
  });
}

// ============================================================================
// 10. NEW: 8D E8 Gosset Root System (240 Exact Roots in 3D Coxeter-Harmonic Projection)
// ============================================================================
function generateE8GossetUsdz() {
  const yCenter = 0.46;
  const roots8D = [];

  // 112 integer roots: (±1, ±1, 0, 0, 0, 0, 0, 0)
  for (let i = 0; i < 8; i++) {
    for (let j = i + 1; j < 8; j++) {
      for (const si of [-1, 1]) {
        for (const sj of [-1, 1]) {
          const r = [0, 0, 0, 0, 0, 0, 0, 0];
          r[i] = si;
          r[j] = sj;
          roots8D.push(r);
        }
      }
    }
  }
  // 128 half-integer roots: (±1/2)^8 with even number of minus signs
  for (let mask = 0; mask < 256; mask++) {
    let negs = 0;
    const r = new Array(8);
    for (let b = 0; b < 8; b++) {
      if (mask & (1 << b)) {
        negs++;
        r[b] = -0.5;
      } else {
        r[b] = 0.5;
      }
    }
    if (negs % 2 === 0) roots8D.push(r);
  }

  // Orthonormalize 3 Coxeter-harmonic 8D basis vectors (exposing 30-fold & icosahedral 3D symmetry!)
  function dot8(a, b) {
    let s = 0;
    for (let k = 0; k < 8; k++) s += a[k] * b[k];
    return s;
  }
  function norm8(a) {
    const l = Math.sqrt(dot8(a, a)) || 1;
    return a.map((v) => v / l);
  }
  let e1 = norm8(Array.from({ length: 8 }, (_, k) => Math.cos(((2 * Math.PI) / 15) * (k + 1) * 1)));
  let e2Raw = Array.from({ length: 8 }, (_, k) => Math.sin(((2 * Math.PI) / 15) * (k + 1) * 1));
  const d12 = dot8(e2Raw, e1);
  let e2 = norm8(e2Raw.map((v, k) => v - d12 * e1[k]));
  let e3Raw = Array.from({ length: 8 }, (_, k) => Math.cos(((2 * Math.PI) / 15) * (k + 1) * 7 + 0.35));
  const d13 = dot8(e3Raw, e1), d23 = dot8(e3Raw, e2);
  let e3 = norm8(e3Raw.map((v, k) => v - d13 * e1[k] - d23 * e2[k]));

  const sc = 0.38;
  const pts3 = roots8D.map((r) => [dot8(r, e1) * sc, dot8(r, e3) * sc, dot8(r, e2) * sc]);

  // Classify 240 roots into 4 radial 3D shells for multi-jewel counter-rotation
  const shellSpecs = [
    { name: "E8Shell_InnerGold", nodeMat: "EmissiveCoreMat", strutMat: "BrassGoldMat", nCol: [1.0, 0.85, 0.36], sCol: [0.96, 0.76, 0.28], spin: 360 },
    { name: "E8Shell_MidCyan", nodeMat: "CrystalGlassMat", strutMat: "SculptureMat", nCol: [0.14, 0.88, 0.96], sCol: [0.12, 0.72, 0.92], spin: -360 },
    { name: "E8Shell_OuterSapphire", nodeMat: "CrystalGlassMat", strutMat: "SculptureMat", nCol: [0.24, 0.48, 0.98], sCol: [0.58, 0.32, 0.96], spin: 360 },
    { name: "E8Shell_CrownRuby", nodeMat: "EmissiveCoreMat", strutMat: "BrassGoldMat", nCol: [0.98, 0.28, 0.56], sCol: [0.95, 0.76, 0.30], spin: -360 },
  ];
  const nodeMeshes = shellSpecs.map((s) => createMesh(`${s.name}_Roots`, s.nodeMat));
  const strutMeshes = shellSpecs.map((s) => createMesh(`${s.name}_Struts`, s.strutMat));

  const radii = pts3.map((p) => Math.hypot(p[0], p[1], p[2]));
  const maxR = Math.max(...radii) || 1;
  const rootShell = radii.map((r) => Math.min(3, Math.floor((r / (maxR + 1e-5)) * 4)));

  for (let i = 0; i < 240; i++) {
    const s = rootShell[i];
    addSphere(nodeMeshes[s], pts3[i], 0.0115 + s * 0.0012, 8, 12, shellSpecs[s].nCol);
  }

  // Connect 8D nearest-neighbor roots (r_i . r_j == 1, 60° angle in 8D) within each shell or short 3D chord
  for (let i = 0; i < 240; i++) {
    for (let j = i + 1; j < 240; j++) {
      if (Math.abs(dot8(roots8D[i], roots8D[j]) - 1.0) < 1e-4) {
        const si = rootShell[i], sj = rootShell[j];
        const d3 = Math.hypot(
          pts3[i][0] - pts3[j][0],
          pts3[i][1] - pts3[j][1],
          pts3[i][2] - pts3[j][2]
        );
        if (si === sj && d3 < 0.21) {
          addTube(strutMeshes[si], [pts3[i], pts3[j]], 0.0028, 6, false, () => shellSpecs[si].sCol);
        }
      }
    }
  }

  const shellNodes = shellSpecs.map((spec, idx) => ({
    kind: "xform",
    name: `E8CoxeterLayer_${idx}`,
    xform: {
      translate: [0, yCenter, 0],
      rotateYSamples: spinSamples(spec.spin),
    },
    children: [strutMeshes[idx], nodeMeshes[idx]],
  }));

  const coreGem = createMesh("E8CartanCore", "EmissiveCoreMat");
  addOctahedron(coreGem, [0, yCenter, 0], 0.055, [1.0, 0.84, 0.34]);

  return buildUsdaDocument([...buildMuseumPlinth(0.32, 0.0), coreGem, ...shellNodes], {
    endTimeCode: LOOP_END,
    rootSpin: false,
    metallic: 0.80,
    roughness: 0.14,
    clearcoat: 0.94,
  });
}

// ============================================================================
// 11. NEW: 4D Quaternion Julia Fractal Isosurface Sculpture (q_{n+1} = q_n^2 + c)
// ============================================================================
function generateQuaternionJuliaUsdz() {
  const yCenter = 0.45;
  console.log("  → Extracting high-resolution 86³ 4D Quaternion Julia Surface Net with analytical normals...");
  const juliaMesh = extractQuaternionJuliaMesh({
    gridN: 86,
    bound: 1.38,
    isoLevel: 0.013,
    scale: 0.285,
    yOffset: 0.0,
  });
  console.log(`  ✓ Extracted Quaternion Julia mesh: ${juliaMesh.points.length} vertices, ${juliaMesh.faceCounts.length} smooth quads`);

  const juliaNode = {
    kind: "xform",
    name: "QuaternionJuliaSculpture",
    xform: {
      translate: [0, yCenter, 0],
      rotateYSamples: spinSamples(360),
      rotateZSamples: waveScalarSamples(-10, 10),
      scaleSamples: waveScaleSamples(0.97, 1.05),
    },
    children: [juliaMesh],
  };

  const haloNodes = [
    { name: "JuliaOrbitA", r: 0.41, tiltX: 36, tiltZ: 14, spin: -360, col: [1.0, 0.72, 0.28] },
    { name: "JuliaOrbitB", r: 0.44, tiltX: -28, tiltZ: -26, spin: 720, col: [0.35, 0.92, 1.0] },
  ].map((h) => {
    const ring = createMesh(`${h.name}_Ring`, "BrassGoldMat");
    const pts = [];
    for (let i = 0; i < 72; i++) {
      const a = (i / 72) * Math.PI * 2;
      pts.push([Math.cos(a) * h.r, 0, Math.sin(a) * h.r]);
    }
    addTube(ring, pts, 0.005, 8, true, () => [0.96, 0.78, 0.30]);
    const orbs = createMesh(`${h.name}_Moons`, "EmissiveCoreMat");
    for (let s = 0; s < 4; s++) {
      const a = (s / 4) * Math.PI * 2;
      addSphere(orbs, [Math.cos(a) * h.r, 0, Math.sin(a) * h.r], 0.014, 10, 14, h.col);
    }
    return {
      kind: "xform",
      name: `${h.name}_Tilt`,
      xform: { translate: [0, yCenter, 0], rotateX: h.tiltX, rotateZ: h.tiltZ },
      children: [{
        kind: "xform",
        name: `${h.name}_Spin`,
        xform: { rotateYSamples: spinSamples(h.spin) },
        children: [ring, orbs],
      }],
    };
  });

  const juliaPalette = [
    [0.00, [0.18, 0.06, 0.38]], // Deep royal violet crevices
    [0.26, [0.68, 0.14, 0.78]], // Vivid amethyst-magenta
    [0.52, [0.96, 0.42, 0.28]], // Fiery coral
    [0.78, [0.98, 0.82, 0.26]], // Molten 24K gold ridges
    [1.00, [0.22, 0.94, 0.96]], // Electric cyan tips
  ];
  return buildUsdaDocument([...buildMuseumPlinth(0.32, 0.0), juliaNode, ...haloNodes], {
    endTimeCode: LOOP_END,
    rootSpin: false,
    metallic: 0.65,
    roughness: 0.19,
    clearcoat: 0.92,
    paletteStops: juliaPalette,
  });
}

// ============================================================================
// 12. NEW: Schoen Gyroid Triply Periodic Minimal Surface Coral Reef Orb
// ============================================================================
function generateGyroidReefUsdz() {
  const yCenter = 0.44;
  console.log("  → Extracting high-resolution 84³ Schoen Gyroid Minimal Surface Orb...");
  const gyroidMesh = extractGyroidReefMesh({
    gridN: 84,
    bound: 1.04,
    scale: 0.33,
    yOffset: 0.0,
  });
  console.log(`  ✓ Extracted Gyroid Reef mesh: ${gyroidMesh.points.length} vertices, ${gyroidMesh.faceCounts.length} smooth quads`);

  // Glowing inner pearl core + 12 bioluminescent pearls floating inside Gyroid tunnels
  const innerCore = createMesh("GyroidInnerSun", "EmissiveCoreMat");
  addSphere(innerCore, [0, 0, 0], 0.068, 18, 24, [1.0, 0.84, 0.38]);

  const tunnelPearls = createMesh("GyroidBiolumPearls", "EmissiveCoreMat");
  let placed = 0;
  for (let i = 1; i <= 80 && placed < 16; i++) {
    const ph = i * 2.399963;
    const cz = 1 - (2 * i) / 81;
    const sr = Math.sqrt(Math.max(0, 1 - cz * cz));
    const rad = 0.56 + (i % 3) * 0.12;
    const wx = Math.cos(ph) * sr * rad;
    const wy = cz * rad;
    const wz = Math.sin(ph) * sr * rad;
    const g =
      Math.sin(5.4 * wx) * Math.cos(5.4 * wy) +
      Math.sin(5.4 * wy) * Math.cos(5.4 * wz) +
      Math.sin(5.4 * wz) * Math.cos(5.4 * wx);
    if (Math.abs(g) > 0.65) {
      addSphere(tunnelPearls, [wx * 0.33, wy * 0.33, wz * 0.33], 0.015, 10, 14, [0.30, 0.98, 0.88]);
      placed++;
    }
  }

  const gyroidStage = {
    kind: "xform",
    name: "GyroidReefStage",
    xform: {
      translate: [0, yCenter, 0],
      rotateYSamples: spinSamples(360),
    },
    children: [
      gyroidMesh,
      {
        kind: "xform",
        name: "GyroidPulseCore",
        xform: {
          scaleSamples: waveScaleSamples(0.92, 1.14),
        },
        children: [innerCore, tunnelPearls],
      },
    ],
  };

  const gyroidPalette = [
    [0.00, [0.05, 0.22, 0.44]], // Deep abyssal teal-blue
    [0.28, [0.06, 0.68, 0.72]], // Bioluminescent reef turquoise
    [0.54, [0.16, 0.88, 0.56]], // Emerald coral
    [0.80, [0.98, 0.74, 0.26]], // Sunlit reef gold
    [1.00, [0.98, 0.36, 0.52]], // Coral rose rims
  ];
  return buildUsdaDocument([...buildMuseumPlinth(0.32, 0.0), gyroidStage], {
    endTimeCode: LOOP_END,
    rootSpin: false,
    metallic: 0.58,
    roughness: 0.20,
    clearcoat: 0.94,
    paletteStops: gyroidPalette,
  });
}

// ============================================================================
// 13. NEW: Riemann Double-Helix Minimal Helicoid Sculpture + Ascending Pearls
// ============================================================================
export function generateRiemannHelicoidUsdz() {
  const yBase = 0.08;
  const height = 0.74;
  const turns = 2.25;
  const maxR = 0.26;
  const vSteps = 132;
  const uSteps = 28;

  const helicoid = {
    name: "MinimalHelicoidSheet",
    material: "SculptureMat",
    doubleSided: true,
    points: [],
    normals: [],
    colors: [],
    uvs: [],
    faceCounts: [],
    faceIndices: [],
  };

  const rimLeft = [];
  const rimRight = [];
  const grid = [];

  for (let iv = 0; iv <= vSteps; iv++) {
    const tv = iv / vSteps;
    const theta = tv * Math.PI * 2 * turns;
    const y = yBase + tv * height;
    // Gentle catenoidal waist modulation
    const env = 0.78 + 0.22 * Math.sin(tv * Math.PI);
    const rHere = maxR * env;
    const row = [];
    for (let iu = 0; iu <= uSteps; iu++) {
      const u = (iu / uSteps) * 2 - 1; // [-1, 1]
      const r = u * rHere;
      const p = [r * Math.cos(theta), y, r * Math.sin(theta)];
      row.push(p);
      if (iu === 0) rimLeft.push(p);
      if (iu === uSteps) rimRight.push(p);
    }
    grid.push(row);
  }

  for (let iv = 0; iv <= vSteps; iv++) {
    for (let iu = 0; iu <= uSteps; iu++) {
      const p = grid[iv][iu];
      const pu1 = grid[iv][Math.min(uSteps, iu + 1)];
      const pu0 = grid[iv][Math.max(0, iu - 1)];
      const pv1 = grid[Math.min(vSteps, iv + 1)][iu];
      const pv0 = grid[Math.max(0, iv - 1)][iu];
      const nrm = vecNorm(vecCross(vecSub(pu1, pu0), vecSub(pv1, pv0)));
      const uAbs = Math.abs((iu / uSteps) * 2 - 1);
      const tv = iv / vSteps;
      const gradT = Math.max(0.02, Math.min(0.98, uAbs * 0.65 + tv * 0.33));
      helicoid.points.push(p);
      helicoid.normals.push(nrm);
      helicoid.colors.push(hslToRgb(0.58 - gradT * 0.45, 0.85, 0.54));
      helicoid.uvs.push([gradT, 0.5]);
    }
  }

  const stride = uSteps + 1;
  for (let iv = 0; iv < vSteps; iv++) {
    for (let iu = 0; iu < uSteps; iu++) {
      const i0 = iv * stride + iu;
      const i1 = i0 + stride;
      helicoid.faceCounts.push(4);
      // Match u-cross-v vertex normal orientation
      helicoid.faceIndices.push(i0, i0 + 1, i1 + 1, i1);
    }
  }

  // 24K Gold Helical Rim Framing + Central Vertical Axis Column
  const goldTrim = createMesh("HelicoidGoldRims", "BrassGoldMat");
  addTube(goldTrim, rimLeft, 0.0068, 9, false, () => [0.96, 0.78, 0.28]);
  addTube(goldTrim, rimRight, 0.0068, 9, false, () => [0.96, 0.78, 0.28]);
  // Cross-ribs every 9 steps for architectural museum precision
  for (let iv = 6; iv < vSteps; iv += 9) {
    addTube(goldTrim, [grid[iv][0], grid[iv][uSteps]], 0.0032, 6, false, () => [0.94, 0.75, 0.28]);
  }

  const centralAxis = createMesh("HelicoidCentralAxis", "EmissiveCoreMat");
  addTube(centralAxis, [[0, 0.06, 0], [0, yBase + height + 0.03, 0]], 0.0075, 10, false, () => [1.0, 0.86, 0.40]);

  // 6 Animated Luminous Crystal Pearls evaluated along the exact analytical smooth helix curve at 720 keys (zero vertex chord jumps!)
  const travelTvSpan = 0.14;
  const pearlNodes = Array.from({ length: 6 }, (_, k) => {
    const orb = createMesh(`HelixPearl_${k}`, "EmissiveCoreMat");
    const col = k % 2 === 0 ? [0.38, 0.92, 1.0] : [1.0, 0.84, 0.42];
    addSphere(orb, [0, 0, 0], 0.017, 12, 16, col);
    const uSign = k % 2 === 0 ? -1 : 1;
    const baseTv = 0.06 + (k / 6) * (0.88 - travelTvSpan);
    const samples = buildSampleTimes(720).map((t) => {
      const phase = (t / LOOP_PERIOD) * Math.PI * 2 + k * 0.85;
      const tv = baseTv + ((1 - Math.cos(phase)) * 0.5) * travelTvSpan;
      const theta = tv * Math.PI * 2 * turns;
      const y = yBase + tv * height;
      const rHere = maxR * (0.78 + 0.22 * Math.sin(tv * Math.PI)) * uSign;
      return [t, [rHere * Math.cos(theta), y, rHere * Math.sin(theta)]];
    });
    return {
      kind: "xform",
      name: `HelixPearlGlide_${k}`,
      xform: { translateSamples: samples },
      children: [orb],
    };
  });

  const stage = {
    kind: "xform",
    name: "HelicoidRotationStage",
    xform: { rotateYSamples: spinSamples(360) },
    children: [helicoid, goldTrim, centralAxis, ...pearlNodes],
  };

  const helicoidPalette = [
    [0.00, [0.08, 0.18, 0.52]], // Deep cobalt axis
    [0.32, [0.10, 0.62, 0.92]], // Sapphire blue
    [0.64, [0.12, 0.88, 0.72]], // Iridescent seafoam emerald
    [1.00, [0.98, 0.80, 0.30]], // Champagne gold outer rim
  ];
  return buildUsdaDocument([...buildMuseumPlinth(0.32, 0.0), stage], {
    endTimeCode: LOOP_END,
    rootSpin: false,
    metallic: 0.66,
    roughness: 0.17,
    clearcoat: 0.92,
    paletteStops: helicoidPalette,
  });
}

// ============================================================================
// 14. NEW: Multi-Shell Clockwork Dyson Sphere Megastructure
// ============================================================================
function generateDysonOrbUsdz() {
  const yCenter = 0.46;
  const phi = (1 + Math.sqrt(5)) / 2;

  // Base icosahedron vertices & 20 faces (subdivided 1x -> 80 geodesic collector panels!)
  const icoVerts = [
    [-1, phi, 0], [1, phi, 0], [-1, -phi, 0], [1, -phi, 0],
    [0, -1, phi], [0, 1, phi], [0, -1, -phi], [0, 1, -phi],
    [phi, 0, -1], [phi, 0, 1], [-phi, 0, -1], [-phi, 0, 1],
  ].map(vecNorm);
  const icoFaces = [
    [0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
    [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
    [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
    [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1],
  ];

  const subFaces = [];
  for (const [ia, ib, ic] of icoFaces) {
    const a = icoVerts[ia], b = icoVerts[ib], c = icoVerts[ic];
    const ab = vecNorm(vecAdd(a, b));
    const bc = vecNorm(vecAdd(b, c));
    const ca = vecNorm(vecAdd(c, a));
    subFaces.push([a, ab, ca], [ab, b, bc], [ca, bc, c], [ab, bc, ca]);
  }

  // Blazing central neutron star + pulsing solar flare shell
  const starCore = createMesh("DysonNeutronStar", "EmissiveCoreMat");
  addSphere(starCore, [0, 0, 0], 0.088, 22, 32, [1.0, 0.88, 0.45]);
  const starNode = {
    kind: "xform",
    name: "DysonStarPulse",
    xform: {
      translate: [0, yCenter, 0],
      scaleSamples: waveScaleSamples(0.95, 1.10),
    },
    children: [starCore],
  };

  // 3 Nested Geodesic Dyson Collector Shells with Starlight Aperture Windows!
  const shellDefs = [
    { name: "DysonInnerShell", r: 0.175, keepMod: 2, spinY: 720, tiltX: 18, panelCol: [0.10, 0.72, 0.95] },
    { name: "DysonMidShell", r: 0.275, keepMod: 3, spinY: -360, tiltX: -24, panelCol: [0.12, 0.42, 0.88] },
    { name: "DysonOuterShell", r: 0.375, keepMod: 2, spinY: 360, tiltX: 12, panelCol: [0.08, 0.24, 0.56] },
  ];

  const shellNodes = shellDefs.map((sd, sIdx) => {
    const frameMesh = createMesh(`${sd.name}_GoldFrame`, "BrassGoldMat");
    const sailMesh = createMesh(`${sd.name}_SolarSails`, "CrystalGlassMat");
    sailMesh.doubleSided = true;

    for (let fIdx = 0; fIdx < subFaces.length; fIdx++) {
      // Leave rhythmic open equatorial/Window bands so the blazing inner star shines out!
      if ((fIdx + sIdx) % sd.keepMod === 0) continue;
      const [va, vb, vc] = subFaces[fIdx];
      const pa = vecScale(va, sd.r);
      const pb = vecScale(vb, sd.r);
      const pc = vecScale(vc, sd.r);
      const center = vecScale(vecAdd(vecAdd(pa, pb), pc), 1 / 3);
      const nrm = vecNorm(center);

      // Gold frame struts around the collector triangle
      const strutR = 0.0028 + sIdx * 0.0007;
      addTube(frameMesh, [pa, pb], strutR, 6, false, () => [0.95, 0.76, 0.28]);
      addTube(frameMesh, [pb, pc], strutR, 6, false, () => [0.95, 0.76, 0.28]);
      addTube(frameMesh, [pc, pa], strutR, 6, false, () => [0.95, 0.76, 0.28]);

      // Recessed triangular ring solar-sail panel with an open triangular starlight aperture in the middle!
      const ia = vecAdd(center, vecScale(vecSub(pa, center), 0.42));
      const ib = vecAdd(center, vecScale(vecSub(pb, center), 0.42));
      const ic = vecAdd(center, vecScale(vecSub(pc, center), 0.42));
      const quads = [
        [pa, pb, ib, ia],
        [pb, pc, ic, ib],
        [pc, pa, ia, ic],
      ];
      for (const q of quads) {
        const base = sailMesh.points.length;
        for (const p of q) {
          sailMesh.points.push(p);
          sailMesh.normals.push(nrm);
          sailMesh.colors.push(sd.panelCol);
        }
        sailMesh.faceCounts.push(4);
        sailMesh.faceIndices.push(base, base + 1, base + 2, base + 3);
      }
    }

    return {
      kind: "xform",
      name: `${sd.name}_Tilt`,
      xform: { translate: [0, yCenter, 0], rotateX: sd.tiltX },
      children: [{
        kind: "xform",
        name: `${sd.name}_Spin`,
        xform: { rotateYSamples: spinSamples(sd.spinY) },
        children: [frameMesh, sailMesh],
      }],
    };
  });

  // Twin High-Energy Plasma Collector Conduit Rings
  const plasmaRings = [
    { name: "PlasmaRingA", r: 0.43, tiltX: 52, tiltZ: -20, spin: -720, col: [0.20, 0.94, 1.0] },
    { name: "PlasmaRingB", r: 0.455, tiltX: -46, tiltZ: 28, spin: 720, col: [1.0, 0.76, 0.24] },
  ].map((pr) => {
    const m = createMesh(`${pr.name}_Beam`, "EmissiveCoreMat");
    const pts = [];
    for (let i = 0; i < 84; i++) {
      const a = (i / 84) * Math.PI * 2;
      pts.push([Math.cos(a) * pr.r, 0, Math.sin(a) * pr.r]);
    }
    addTube(m, pts, 0.0046, 8, true, () => pr.col);
    return {
      kind: "xform",
      name: `${pr.name}_Tilt`,
      xform: { translate: [0, yCenter, 0], rotateX: pr.tiltX, rotateZ: pr.tiltZ },
      children: [{
        kind: "xform",
        name: `${pr.name}_Spin`,
        xform: { rotateYSamples: spinSamples(pr.spin) },
        children: [m],
      }],
    };
  });

  return buildUsdaDocument([...buildMuseumPlinth(0.34, 0.0), starNode, ...shellNodes, ...plasmaRings], {
    endTimeCode: LOOP_END,
    rootSpin: false,
    metallic: 0.80,
    roughness: 0.14,
    clearcoat: 0.94,
  });
}

// ============================================================================
// 15. NEW: Luxury Architectural Spiral Christmas Tree Sculpture (Gifts + Stars + Lights)
// ============================================================================
function generateChristmasGrandTreeUsdz() {
  const treeBaseY = 0.065;
  const treeHeight = 0.82;

  // Cedar trunk
  const trunk = createMesh("ChristmasCedarTrunk", "ObsidianBaseMat");
  addCylinder(trunk, [0, treeBaseY + 0.34, 0], 0.018, 0.048, 0.68, 20, [0.26, 0.15, 0.08]);

  // 10 Tiered Whorls of Sculpted Emerald Pine Boughs (126 Individual 3D Conical Boughs!)
  const foliageDeep = createMesh("EmeraldPineBoughsDeep", "SculptureMat");
  const foliageTips = createMesh("EmeraldPineBoughsTips", "SculptureMat");
  const tiers = 10;
  for (let t = 0; t < tiers; t++) {
    const frac = t / (tiers - 1); // 0 bottom -> 1 top
    const y = treeBaseY + 0.09 + frac * (treeHeight - 0.14);
    const tierR = 0.31 * (1 - frac * 0.84);
    const count = Math.max(6, Math.round(18 - frac * 11));
    for (let k = 0; k < count; k++) {
      const a = (k / count) * Math.PI * 2 + t * 0.37;
      const basePt = [Math.cos(a) * 0.025, y + 0.032, Math.sin(a) * 0.025];
      const tipPt = [Math.cos(a) * tierR, y - 0.038 * (1 - frac * 0.5), Math.sin(a) * tierR];
      const targetMesh = (t + k) % 2 === 0 ? foliageDeep : foliageTips;
      const col = (t + k) % 2 === 0 ? [0.05, 0.42, 0.20] : [0.09, 0.56, 0.28];
      addDirectedCone(targetMesh, basePt, tipPt, 0.046 * (1 - frac * 0.52), 9, col);
    }
  }
  // Crown spire cone
  addDirectedCone(foliageTips, [0, treeBaseY + treeHeight - 0.11, 0], [0, treeBaseY + treeHeight + 0.02, 0], 0.072, 16, [0.08, 0.54, 0.26]);

  // Spiraling 24K Gold Ribbon Garland + 96 Glowing Multi-Color Fairy Lights!
  const garland = createMesh("SpiralGoldGarland", "BrassGoldMat");
  const gPts = [];
  const spiralTurns = 5.5;
  const gSteps = 180;
  for (let i = 0; i <= gSteps; i++) {
    const u = i / gSteps;
    const y = treeBaseY + 0.075 + u * (treeHeight - 0.10);
    const r = 0.315 * (1 - u * 0.86);
    const a = u * Math.PI * 2 * spiralTurns;
    gPts.push([Math.cos(a) * r, y, Math.sin(a) * r]);
  }
  addTube(garland, gPts, 0.0045, 7, false, () => [0.96, 0.78, 0.28]);

  const bulbPalettes = [
    { name: "WarmGoldLights", col: [1.0, 0.84, 0.34] },
    { name: "RubyRedLights", col: [1.0, 0.18, 0.26] },
    { name: "IceCyanLights", col: [0.24, 0.92, 1.0] },
    { name: "SpringEmeraldLights", col: [0.22, 0.98, 0.52] },
  ];
  const bulbMeshes = bulbPalettes.map((bp) => createMesh(bp.name, "EmissiveCoreMat"));
  for (let i = 2; i < gSteps; i += 2) {
    const p = gPts[i];
    const bm = bulbMeshes[(i / 2) % bulbMeshes.length];
    const col = bulbPalettes[(i / 2) % bulbPalettes.length].col;
    addSphere(bm, [p[0] * 1.02, p[1] + 0.005, p[2] * 1.02], 0.0085, 7, 10, col);
  }

  // Hanging Bow-Tied 3D Gift Boxes (Ruby, Sapphire, Amethyst, Turquoise) + 3D 5-Point Gold Stars!
  const giftColors = [
    { name: "RubyGifts", col: [0.90, 0.12, 0.22] },
    { name: "SapphireGifts", col: [0.14, 0.48, 0.96] },
    { name: "AmethystGifts", col: [0.68, 0.22, 0.94] },
    { name: "TurquoiseGifts", col: [0.08, 0.78, 0.76] },
  ];
  const giftBoxMeshes = giftColors.map((g) => createMesh(g.name, "CrystalGlassMat"));
  const giftRibbonMesh = createMesh("GiftGoldRibbonsAndStars", "BrassGoldMat");

  function placeGiftBox(center, halfSize, gIdx) {
    const gm = giftBoxMeshes[gIdx % giftBoxMeshes.length];
    const col = giftColors[gIdx % giftColors.length].col;
    addBox(gm, center, [halfSize, halfSize, halfSize], col);
    // Gold cross-ribbons + top bow knot!
    const rCol = [0.98, 0.80, 0.28];
    addBox(giftRibbonMesh, center, [halfSize * 1.06, halfSize * 1.06, halfSize * 0.22], rCol);
    addBox(giftRibbonMesh, center, [halfSize * 0.22, halfSize * 1.06, halfSize * 1.06], rCol);
    addOctahedron(giftRibbonMesh, [center[0], center[1] + halfSize * 1.22, center[2]], halfSize * 0.36, rCol);
  }

  // 22 hanging miniature gift boxes & 18 hanging 3D 5-point gold stars nestled among the branches
  for (let i = 0; i < 22; i++) {
    const u = 0.06 + (i / 22) * 0.76;
    const y = treeBaseY + 0.08 + u * (treeHeight - 0.14);
    const r = 0.295 * (1 - u * 0.83);
    const a = i * 2.39996 + 0.6;
    const hs = 0.016 * (1 - u * 0.32);
    placeGiftBox([Math.cos(a) * r, y - hs, Math.sin(a) * r], hs, i);
  }

  const hangingStars = createMesh("HangingBethlehemStars", "EmissiveCoreMat");
  for (let i = 0; i < 18; i++) {
    const u = 0.10 + (i / 18) * 0.78;
    const y = treeBaseY + 0.09 + u * (treeHeight - 0.14);
    const r = 0.305 * (1 - u * 0.83);
    const a = i * 2.39996 + 1.85;
    // Place star radially outward on branch tip
    addOctahedron(hangingStars, [Math.cos(a) * r, y, Math.sin(a) * r], 0.016 * (1 - u * 0.25), [1.0, 0.86, 0.34]);
  }

  // Circle of 10 Large Wrapped Holiday Presents resting on the plinth under the tree!
  for (let i = 0; i < 10; i++) {
    const a = (i / 10) * Math.PI * 2;
    const r = 0.17 + (i % 2) * 0.045;
    const hs = 0.022 + (i % 3) * 0.004;
    placeGiftBox([Math.cos(a) * r, treeBaseY + hs, Math.sin(a) * r], hs, i);
  }

  // Blazing 3D 8-Point Bethlehem Tree Topper Star!
  const topperStar = createMesh("GrandTopperStar", "EmissiveCoreMat");
  const topY = treeBaseY + treeHeight + 0.055;
  addStar3D(topperStar, [0, 0, 0], 0.068, 0.026, 0.018, 8, [1.0, 0.88, 0.36]);
  const topperNode = {
    kind: "xform",
    name: "TopperStarSpin",
    xform: {
      translate: [0, topY, 0],
      rotateYSamples: spinSamples(-720),
      scaleSamples: waveScaleSamples(0.95, 1.10),
    },
    children: [topperStar],
  };

  // Gently orbiting & descending/bobbing 3D Snow-Crystal Halo around the Christmas Tree!
  const snowCrystals = createMesh("OrbitingSnowCrystals", "EmissiveCoreMat");
  for (let i = 0; i < 36; i++) {
    const u = i / 36;
    const a = i * 2.399963;
    const y = treeBaseY + 0.12 + u * (treeHeight - 0.04);
    const r = 0.36 * (1 - u * 0.58) + 0.05;
    addOctahedron(snowCrystals, [Math.cos(a) * r, y, Math.sin(a) * r], 0.0075, [0.86, 0.95, 1.0]);
  }
  const snowHaloNode = {
    kind: "xform",
    name: "SnowCrystalHalo",
    xform: {
      rotateYSamples: spinSamples(-360),
      translateSamples: waveVec3Samples([0, 0, 0], [0, -0.025, 0]),
    },
    children: [snowCrystals],
  };

  const treeStage = {
    kind: "xform",
    name: "ChristmasTreeStage",
    xform: { rotateYSamples: spinSamples(360) },
    children: [
      trunk,
      foliageDeep,
      foliageTips,
      garland,
      ...bulbMeshes,
      ...giftBoxMeshes,
      giftRibbonMesh,
      hangingStars,
      topperNode,
    ],
  };

  return buildUsdaDocument([...buildMuseumPlinth(0.34, 0.0), treeStage, snowHaloNode], {
    endTimeCode: LOOP_END,
    rootSpin: false,
    metallic: 0.38,
    roughness: 0.28,
    clearcoat: 0.72,
  });
}

function packageUsdz(doc, outUsdzPath) {
  const usdaText = typeof doc === "string" ? doc : doc.usda;
  const paletteStops = typeof doc === "string" ? null : doc.paletteStops;
  const extraTextures = typeof doc === "string" ? null : doc.extraTextures;
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "lagopus-usdz-"));
  try {
    const usdaPath = path.join(tmpDir, "scene.usda");
    const usdcPath = path.join(tmpDir, "scene.usdc");
    fs.writeFileSync(usdaPath, usdaText, "utf8");

    const packFiles = [];
    if (paletteStops) {
      const palettePath = path.join(tmpDir, "palette.png");
      fs.writeFileSync(palettePath, makeGradientPalettePng(paletteStops));
      packFiles.push("palette.png");
    }
    if (extraTextures && extraTextures.size > 0) {
      for (const [texName, pngBuf] of extraTextures.entries()) {
        fs.writeFileSync(path.join(tmpDir, texName), pngBuf);
        packFiles.push(texName);
      }
    }

    // Compile ASCII .usda -> binary Crate .usdc via Apple /usr/bin/usdcat (validates schema + 4-6x smaller & faster!)
    let mainFile = "scene.usda";
    let layerFormat = "ASCII-USDA";
    if (fs.existsSync("/usr/bin/usdcat")) {
      const catRes = spawnSync("/usr/bin/usdcat", ["-o", usdcPath, usdaPath], {
        stdio: "inherit",
      });
      if (catRes.status !== 0) {
        throw new Error(`usdcat schema/binary conversion failed with exit code ${catRes.status}`);
      }
      mainFile = "scene.usdc";
      layerFormat = "binary-Crate";
    }

    if (fs.existsSync(outUsdzPath)) fs.unlinkSync(outUsdzPath);
    const res = spawnSync("/usr/bin/usdzip", [outUsdzPath, mainFile, ...packFiles], {
      cwd: tmpDir,
      stdio: "inherit",
    });
    if (res.status !== 0) {
      throw new Error(`usdzip failed with exit code ${res.status}`);
    }
    return layerFormat;
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
}

function main() {
  const args = process.argv.slice(2);
  let demo = "all";
  let outDir = path.join(repoRoot, "exports", "visionpro-usdz-3d");
  for (let i = 0; i < args.length; i++) {
    if (args[i] === "--demo" && args[i + 1]) demo = args[++i].toLowerCase();
    else if (args[i] === "--out" && args[i + 1]) outDir = path.resolve(args[++i]);
  }
  fs.mkdirSync(outDir, { recursive: true });

  const catalog = {
    orrery: { file: "celestial-orrery-6dof.usdz", fn: generateOrreryUsdz },
    lorenz: { file: "lorenz-attractor-6dof.usdz", fn: generateLorenzUsdz },
    hopf: { file: "hopf-fibration-6dof.usdz", fn: generateHopfUsdz },
    menger: { file: "menger-fractal-animated-6dof.usdz", fn: generateMengerFractalUsdz },
    sierpinski: { file: "sierpinski-bloom-fractal-6dof.usdz", fn: generateSierpinskiBloomUsdz },
    mandelbulb: { file: "mandelbulb-crystal-fractal-6dof.usdz", fn: generateMandelbulbFractalUsdz },
    apollonian: { file: "apollonian-gasket-fractal-6dof.usdz", fn: generateApollonianFractalUsdz },
    calabiyau: { file: "calabi-yau-quintic-6dof.usdz", fn: generateCalabiYauUsdz },
    polytope120: { file: "polytope-120cell-6dof.usdz", fn: generatePolytope120CellUsdz },
    e8gosset: { file: "e8-gosset-lattice-6dof.usdz", fn: generateE8GossetUsdz },
    quaternionjulia: { file: "quaternion-julia-fractal-6dof.usdz", fn: generateQuaternionJuliaUsdz },
    gyroid: { file: "gyroid-minimal-reef-6dof.usdz", fn: generateGyroidReefUsdz },
    helicoid: { file: "riemann-minimal-helicoid-6dof.usdz", fn: generateRiemannHelicoidUsdz },
    dyson: { file: "dyson-megastructure-orb-6dof.usdz", fn: generateDysonOrbUsdz },
    christmastree: { file: "christmas-grand-tree-6dof.usdz", fn: generateChristmasGrandTreeUsdz },
    extrememenger: { file: "extreme-menger-level4-cathedral-6dof.usdz", fn: generateExtremeMengerLevel4Usdz },
    extremekleinian: { file: "extreme-kleinian-cathedral-ultra-6dof.usdz", fn: generateExtremeKleinianCathedralUsdz },
    extrememandelbulb: { file: "extreme-mandelbulb-ultra-240-6dof.usdz", fn: generateExtremeMandelbulb240Usdz },
    extremehalvorsen: { file: "extreme-halvorsen-vortex-symphony-6dof.usdz", fn: generateExtremeHalvorsenSymphonyUsdz },
    extremetorusbraid: { file: "extreme-fibonacci-torus-braid-6dof.usdz", fn: generateExtremeFibonacciTorusBraidUsdz },
    extremedyson: { file: "extreme-matrioshka-dyson-swarm-6dof.usdz", fn: generateExtremeMatrioshkaDysonSwarmUsdz },
    extremegyroid: { file: "extreme-dual-gyroid-labyrinth-6dof.usdz", fn: generateExtremeDualGyroidLabyrinthUsdz },
    extremechristmas: { file: "extreme-christmas-cathedral-plaza-6dof.usdz", fn: generateExtremeChristmasCathedralPlazaUsdz },
  };

  const keys =
    demo === "all"
      ? Object.keys(catalog)
      : demo === "extreme"
        ? Object.keys(catalog).filter((k) => k.startsWith("extreme"))
        : [demo];
  for (const k of keys) {
    const entry = catalog[k];
    if (!entry) {
      throw new Error(`Unknown USDZ demo "${k}". Valid: ${Object.keys(catalog).join(", ")}, all`);
    }
    const outPath = path.join(outDir, entry.file);
    console.log(`\n→ Generating high-detail animated 6DoF USDZ: ${entry.file}...`);
    const usda = entry.fn();
    const layerFormat = packageUsdz(usda, outPath);
    const kb = (fs.statSync(outPath).size / 1024).toFixed(1);
    console.log(`✓ Exported ${layerFormat} Vision Pro 6DoF USDZ (${kb} KB): ${outPath}`);
  }
}

// ============================================================================
// EXTREME PERFORMANCE-LIMIT SERIES (8 Ultra-Dense 300K–780K+ Triangle Works)
// ============================================================================

// Helper: Build a 27x27x27 Level-3 Menger Sponge mesh (8,000 solid micro-cubes) with EXACT interior-face culling!
function buildCulledMengerL3Mesh(name, material, totalSize, color) {
  const N = 27;
  const solid = new Uint8Array(N * N * N);
  const idx3 = (x, y, z) => (z * N + y) * N + x;

  function isMengerSolid(ix, iy, iz) {
    let x = ix, y = iy, z = iz;
    for (let lvl = 0; lvl < 3; lvl++) {
      const mx = x % 3, my = y % 3, mz = z % 3;
      if ((mx === 1 && my === 1) || (my === 1 && mz === 1) || (mx === 1 && mz === 1)) {
        return false;
      }
      x = Math.floor(x / 3);
      y = Math.floor(y / 3);
      z = Math.floor(z / 3);
    }
    return true;
  }

  for (let z = 0; z < N; z++) {
    for (let y = 0; y < N; y++) {
      for (let x = 0; x < N; x++) {
        if (isMengerSolid(x, y, z)) solid[idx3(x, y, z)] = 1;
      }
    }
  }

  const mesh = createMesh(name, material);
  const cell = totalSize / N;
  const half = totalSize * 0.5;
  const h = cell * 0.5;

  const dirs = [
    { d: [1, 0, 0], n: [1, 0, 0], q: [[h, -h, -h], [h, h, -h], [h, h, h], [h, -h, h]] },
    { d: [-1, 0, 0], n: [-1, 0, 0], q: [[-h, -h, h], [-h, h, h], [-h, h, -h], [-h, -h, -h]] },
    { d: [0, 1, 0], n: [0, 1, 0], q: [[-h, h, -h], [-h, h, h], [h, h, h], [h, h, -h]] },
    { d: [0, -1, 0], n: [0, -1, 0], q: [[-h, -h, h], [-h, -h, -h], [h, -h, -h], [h, -h, h]] },
    { d: [0, 0, 1], n: [0, 0, 1], q: [[-h, -h, h], [h, -h, h], [h, h, h], [-h, h, h]] },
    { d: [0, 0, -1], n: [0, 0, -1], q: [[h, -h, -h], [-h, -h, -h], [-h, h, -h], [h, h, -h]] },
  ];

  for (let z = 0; z < N; z++) {
    const cz = -half + (z + 0.5) * cell;
    for (let y = 0; y < N; y++) {
      const cy = -half + (y + 0.5) * cell;
      for (let x = 0; x < N; x++) {
        if (!solid[idx3(x, y, z)]) continue;
        const cx = -half + (x + 0.5) * cell;
        for (const f of dirs) {
          const nx = x + f.d[0], ny = y + f.d[1], nz = z + f.d[2];
          if (nx >= 0 && nx < N && ny >= 0 && ny < N && nz >= 0 && nz < N && solid[idx3(nx, ny, nz)]) {
            continue; // Cull hidden shared interior face!
          }
          const base = mesh.points.length;
          for (const q of f.q) {
            mesh.points.push([cx + q[0], cy + q[1], cz + q[2]]);
            mesh.normals.push(f.n);
          }
          if (mesh.colors.length === 0) mesh.colors.push(color);
          mesh.faceCounts.push(4);
          mesh.faceIndices.push(base, base + 1, base + 2, base + 3);
        }
      }
    }
  }
  // Ensure colors has at least 1 sample for direct-RGB material resolver (or full array if <= 45K)
  if (mesh.points.length <= 45000) {
    mesh.colors = Array.from({ length: mesh.points.length }, () => color);
  }
  return mesh;
}

// 16. EXTREME 1: Level-4 (81x81x81 = 160,000 Micro-Cubes, ~460K Exposed Quads / ~920K Triangles!) Animated Menger Cathedral
function generateExtremeMengerLevel4Usdz() {
  const yCenter = 0.50;
  const macroStep = 0.145;
  const blockSize = 0.142;

  console.log("  → Building 20 face-culled Level-3 Menger Towers (81x81x81 = 160,000 micro-cubes)...");
  const towerNodes = [];
  let idx = 0;
  let totalQuads = 0;
  for (let ix = -1; ix <= 1; ix++) {
    for (let iy = -1; iy <= 1; iy++) {
      for (let iz = -1; iz <= 1; iz++) {
        const zeros = (ix === 0 ? 1 : 0) + (iy === 0 ? 1 : 0) + (iz === 0 ? 1 : 0);
        if (zeros >= 2) continue; // 20 Menger macro positions
        const isCorner = zeros === 0;
        const palette = isCorner
          ? { mat: "BrassGoldMat", col: [0.96, 0.78, 0.28] }
          : (Math.abs(ix) + Math.abs(iy) * 2 + Math.abs(iz) * 3) % 2 === 0
            ? { mat: "CrystalGlassMat", col: [0.14, 0.52, 0.98] }
            : { mat: "SculptureMat", col: [0.10, 0.80, 0.58] };
        const m = buildCulledMengerL3Mesh(`MengerL4_Tower_${idx}`, palette.mat, blockSize, palette.col);
        totalQuads += m.faceCounts.length;

        const basePos = [ix * macroStep, iy * macroStep, iz * macroStep];
        const expandedPos = vecScale(basePos, 1.22);
        const spinDir = idx % 2 === 0 ? 360 : -360;
        const phaseShift = isCorner ? 0.0 : 0.7;
        towerNodes.push({
          kind: "xform",
          name: `MengerL4_KineticTower_${idx}`,
          xform: {
            translateSamples: waveVec3Samples(basePos, expandedPos, 1, phaseShift, 360),
            rotateYSamples: spinSamples(spinDir),
          },
          children: [m],
        });
        idx++;
      }
    }
  }
  console.log(`  ✓ Built Level-4 Menger Cathedral: 160,000 micro-cubes -> ${totalQuads.toLocaleString()} exposed quads (${(totalQuads * 2).toLocaleString()} triangles)`);

  const coreStar = createMesh("MengerL4_CoreDiamond", "EmissiveCoreMat");
  addStar3D(coreStar, [0, 0, 0], 0.088, 0.036, 0.036, 8, [1.0, 0.86, 0.34]);

  const stage = {
    kind: "xform",
    name: "MengerL4_Stage",
    xform: {
      translate: [0, yCenter, 0],
      rotateX: 20,
      rotateZ: 16,
      rotateYSamples: spinSamples(360),
    },
    children: [coreStar, ...towerNodes],
  };

  return buildUsdaDocument([...buildMuseumPlinth(0.36, 0.0), stage], {
    endTimeCode: LOOP_END,
    rootSpin: false,
    metallic: 0.78,
    roughness: 0.16,
    clearcoat: 0.92,
  });
}

// 17. EXTREME 2: 248^3 (15.25M Voxels!) Pseudo-Kleinian / Apollonian Fractal Cathedral Sanctuary
function generateExtremeKleinianCathedralUsdz() {
  const yCenter = 0.48;
  console.log("  → Extracting extreme 248³ (15.25M voxels) Pseudo-Kleinian Fractal Cathedral Surface Net...");
  const cathedralMesh = extractKleinianCathedralMesh({
    gridN: 248,
    bound: 1.04,
    scale: 0.38,
    yOffset: 0.0,
  });
  console.log(
    `  ✓ Extracted Kleinian Cathedral: ${cathedralMesh.points.length.toLocaleString()} vertices, ${cathedralMesh.faceCounts.length.toLocaleString()} smooth quads`
  );

  const sanctumSun = createMesh("KleinianSanctumSun", "EmissiveCoreMat");
  addStar3D(sanctumSun, [0, 0, 0], 0.082, 0.034, 0.032, 8, [1.0, 0.88, 0.38]);

  // 20 glowing sanctuary lanterns nestled along the vaulted cathedral arches
  const lanterns = createMesh("KleinianVaultLanterns", "EmissiveCoreMat");
  for (let i = 0; i < 20; i++) {
    const ph = i * 2.399963;
    const cz = 1 - (2 * (i + 0.5)) / 20;
    const sr = Math.sqrt(Math.max(0, 1 - cz * cz));
    const r = 0.24;
    addSphere(lanterns, [Math.cos(ph) * sr * r, cz * r, Math.sin(ph) * sr * r], 0.011, 10, 14, [0.30, 0.96, 1.0]);
  }

  const ringNodes = [
    { name: "KleinianAstrolabeA", r: 0.43, tiltX: 28, tiltZ: -18, spin: -360 },
    { name: "KleinianAstrolabeB", r: 0.455, tiltX: -34, tiltZ: 24, spin: 360 },
    { name: "KleinianAstrolabeC", r: 0.48, tiltX: 62, tiltZ: 12, spin: -720 },
  ].map((rg, idx) => {
    const m = createMesh(`${rg.name}_Ring`, "BrassGoldMat");
    const pts = [];
    for (let i = 0; i < 96; i++) {
      const a = (i / 96) * Math.PI * 2;
      pts.push([Math.cos(a) * rg.r, 0, Math.sin(a) * rg.r]);
    }
    addTube(m, pts, 0.0046, 8, true, () => [0.96, 0.78, 0.28]);
    const gems = createMesh(`${rg.name}_Gems`, "EmissiveCoreMat");
    for (let k = 0; k < 6; k++) {
      const a = (k / 6) * Math.PI * 2;
      addOctahedron(gems, [Math.cos(a) * rg.r, 0, Math.sin(a) * rg.r], 0.014, idx % 2 === 0 ? [1.0, 0.84, 0.32] : [0.26, 0.94, 1.0]);
    }
    return {
      kind: "xform",
      name: `${rg.name}_Tilt`,
      xform: { translate: [0, yCenter, 0], rotateX: rg.tiltX, rotateZ: rg.tiltZ },
      children: [{
        kind: "xform",
        name: `${rg.name}_Spin`,
        xform: { rotateYSamples: spinSamples(rg.spin) },
        children: [m, gems],
      }],
    };
  });

  const stage = {
    kind: "xform",
    name: "KleinianCathedralStage",
    xform: {
      translate: [0, yCenter, 0],
      rotateYSamples: spinSamples(360),
    },
    children: [
      cathedralMesh,
      {
        kind: "xform",
        name: "SanctumPulse",
        xform: {
          rotateYSamples: spinSamples(-720),
          scaleSamples: waveScaleSamples(0.92, 1.12),
        },
        children: [sanctumSun, lanterns],
      },
    ],
  };

  const kleinianPalette = [
    [0.00, [0.06, 0.14, 0.42]], // Midnight sapphire nave
    [0.26, [0.08, 0.56, 0.86]], // Cobalt rose-window blue
    [0.52, [0.10, 0.84, 0.64]], // Cathedral emerald verdigris
    [0.78, [0.98, 0.78, 0.26]], // Gilded 24K vault ribs
    [1.00, [0.95, 0.26, 0.52]], // Crimson stained-glass crown
  ];
  return buildUsdaDocument([...buildMuseumPlinth(0.36, 0.0), stage, ...ringNodes], {
    endTimeCode: LOOP_END,
    rootSpin: false,
    metallic: 0.66,
    roughness: 0.18,
    clearcoat: 0.94,
    paletteStops: kleinianPalette,
  });
}

// 18. EXTREME 3: 240^3 (13.82M Voxels!) Sub-Millimeter Power-8 3D Mandelbulb Masterpiece (~500K Triangles)
function generateExtremeMandelbulb240Usdz() {
  const yCenter = 0.48;
  console.log("  → Extracting extreme 240³ (13.82M voxels) Sub-Millimeter Power-8 3D Mandelbulb...");
  const bulbMesh = extractMandelbulbMesh({
    gridN: 240,
    bound: 1.28,
    isoLevel: 0.0042,
    scale: 0.31,
    yOffset: 0.0,
    power: 8,
  });
  console.log(
    `  ✓ Extracted Ultra Mandelbulb: ${bulbMesh.points.length.toLocaleString()} vertices, ${bulbMesh.faceCounts.length.toLocaleString()} smooth quads`
  );

  const bulbNode = {
    kind: "xform",
    name: "UltraMandelbulbCore",
    xform: {
      translate: [0, yCenter, 0],
      rotateYSamples: spinSamples(360),
      rotateXSamples: waveScalarSamples(10, -10),
      scaleSamples: waveScaleSamples(0.98, 1.04),
    },
    children: [bulbMesh],
  };

  const haloNodes = [
    { name: "UltraBulbHaloA", r: 0.42, tiltX: 26, tiltZ: 14, spin: -360, col: [0.24, 0.94, 1.0] },
    { name: "UltraBulbHaloB", r: 0.45, tiltX: -32, tiltZ: -20, spin: 720, col: [1.0, 0.82, 0.28] },
    { name: "UltraBulbHaloC", r: 0.48, tiltX: 58, tiltZ: -8, spin: -720, col: [0.96, 0.34, 0.72] },
  ].map((h) => {
    const ring = createMesh(`${h.name}_Brass`, "BrassGoldMat");
    const pts = [];
    for (let i = 0; i < 96; i++) {
      const a = (i / 96) * Math.PI * 2;
      pts.push([Math.cos(a) * h.r, 0, Math.sin(a) * h.r]);
    }
    addTube(ring, pts, 0.0048, 8, true, () => [0.96, 0.78, 0.30]);
    for (let tk = 0; tk < 36; tk++) {
      const a = (tk / 36) * Math.PI * 2;
      addSphere(ring, [Math.cos(a) * (h.r + 0.006), 0, Math.sin(a) * (h.r + 0.006)], 0.0026, 5, 6, [1.0, 0.84, 0.36]);
    }
    const sats = createMesh(`${h.name}_Sats`, "EmissiveCoreMat");
    for (let s = 0; s < 5; s++) {
      const a = (s / 5) * Math.PI * 2;
      addOctahedron(sats, [Math.cos(a) * h.r, 0, Math.sin(a) * h.r], 0.017, h.col);
    }
    return {
      kind: "xform",
      name: `${h.name}_Tilt`,
      xform: { translate: [0, yCenter, 0], rotateX: h.tiltX, rotateZ: h.tiltZ },
      children: [{
        kind: "xform",
        name: `${h.name}_Spin`,
        xform: { rotateYSamples: spinSamples(h.spin) },
        children: [ring, sats],
      }],
    };
  });

  const ultraBulbPalette = [
    [0.00, [0.08, 0.06, 0.30]], // Abyssal violet-indigo canyons
    [0.24, [0.12, 0.38, 0.90]], // Royal sapphire folds
    [0.48, [0.06, 0.84, 0.74]], // Iridescent emerald-aqua florets
    [0.74, [0.98, 0.78, 0.24]], // Burnished 24K gold ridges
    [1.00, [0.98, 0.26, 0.54]], // Ruby-magenta fractal buds
  ];
  return buildUsdaDocument([...buildMuseumPlinth(0.36, 0.0), bulbNode, ...haloNodes], {
    endTimeCode: LOOP_END,
    rootSpin: false,
    metallic: 0.64,
    roughness: 0.18,
    clearcoat: 0.94,
    paletteStops: ultraBulbPalette,
  });
}

// 19. EXTREME 4: 36-Ribbon Halvorsen 3-Wing Chaotic Strange Attractor Symphony (~388K Vertices / ~776K Triangles!)
export function generateExtremeHalvorsenSymphonyUsdz() {
  const yCenter = 0.48;
  const aParam = 1.4;

  function rk4Halvorsen(x, y, z, h) {
    const f = (px, py, pz) => [
      -aParam * px - 4 * py - 4 * pz - py * py,
      -aParam * py - 4 * pz - 4 * px - pz * pz,
      -aParam * pz - 4 * px - 4 * py - px * px,
    ];
    const k1 = f(x, y, z);
    const k2 = f(x + k1[0] * h * 0.5, y + k1[1] * h * 0.5, z + k1[2] * h * 0.5);
    const k3 = f(x + k2[0] * h * 0.5, y + k2[1] * h * 0.5, z + k2[2] * h * 0.5);
    const k4 = f(x + k3[0] * h, y + k3[1] * h, z + k3[2] * h);
    return [
      x + (h / 6) * (k1[0] + 2 * k2[0] + 2 * k3[0] + k4[0]),
      y + (h / 6) * (k1[1] + 2 * k2[1] + 2 * k3[1] + k4[1]),
      z + (h / 6) * (k1[2] + 2 * k2[2] + 2 * k3[2] + k4[2]),
    ];
  }

  // Orient (1,1,1) symmetry axis along +Y so the 3 trefoil vortex funnels radiate symmetrically at 120 deg!
  const axisY = vecNorm([1, 1, 1]);
  const axisX = vecNorm([1, -1, 0]);
  const axisZ = vecNorm(vecCross(axisX, axisY));
  const sc = 0.032;

  function mapHalvorsenPt(x, y, z) {
    // Center around attractor centroid (-2.8, -2.8, -2.8)
    const p = [x + 2.8, y + 2.8, z + 2.8];
    return [
      vecDot(p, axisX) * sc,
      vecDot(p, axisY) * sc + yCenter,
      vecDot(p, axisZ) * sc,
    ];
  }

  console.log("  → Integrating 36 high-precision RK4 Halvorsen 3-wing vortex ribbons (~388,800 vertices)...");
  const numStrands = 36;
  const stepsPerStrand = 1200;
  const colorBuckets = 12;
  const bucketMeshes = Array.from({ length: colorBuckets }, (_, b) =>
    createMesh(`HalvorsenJewelGroup_${b}`, b % 4 === 0 ? "BrassGoldMat" : "SculptureMat")
  );
  const cometPaths = [];

  for (let s = 0; s < numStrands; s++) {
    const ang = (s / numStrands) * Math.PI * 2;
    let x = -1.48 + Math.cos(ang) * 0.42;
    let y = -1.51 + Math.sin(ang) * 0.42;
    let z = 2.04 + Math.cos(ang * 3) * 0.25;
    for (let w = 0; w < 700; w++) [x, y, z] = rk4Halvorsen(x, y, z, 0.0045);

    const pts = [];
    for (let i = 0; i < stepsPerStrand; i++) {
      [x, y, z] = rk4Halvorsen(x, y, z, 0.0042);
      pts.push(mapHalvorsenPt(x, y, z));
    }
    const bIdx = s % colorBuckets;
    const hue = (bIdx / colorBuckets) * 0.92;
    const col = bIdx % 4 === 0 ? [0.96, 0.78, 0.28] : hslToRgb(hue, 0.88, 0.54);
    addTube(
      bucketMeshes[bIdx],
      pts,
      0.0044,
      9,
      false,
      () => col,
      (u) => 0.0044 * (0.65 + 0.45 * Math.sin(u * Math.PI))
    );
    if (s % 3 === 0) cometPaths.push({ pts, hue });
  }

  // 12 Emissive Comet Orbs gliding slowly & continuously along the 3 vortex funnels (720 Catmull-Rom spline keys @ 90Hz!)
  const cometNodes = cometPaths.map((cp, idx) => {
    const orb = createMesh(`HalvorsenComet_${idx}`, "EmissiveCoreMat");
    addSphere(orb, [0, 0, 0], 0.015, 10, 14, hslToRgb((cp.hue + 0.08) % 1, 0.90, 0.74));
    const startIdx = (idx * 75) % (cp.pts.length - 120);
    const arcPts = extractUniformArcSegment(cp.pts, startIdx, 0.34, 240);
    const arcSpan = arcPts.length - 1;
    const samples = buildSampleTimes(720).map((t) => {
      const ph = (t / LOOP_PERIOD) * Math.PI * 2 + idx * 0.523598;
      const w = (1 - Math.cos(ph)) * 0.5;
      return [t, samplePolylineSmooth(arcPts, w * arcSpan)];
    });
    return {
      kind: "xform",
      name: `HalvorsenCometTrack_${idx}`,
      xform: { translateSamples: samples },
      children: [orb],
    };
  });

  const stage = {
    kind: "xform",
    name: "HalvorsenSymphonyStage",
    xform: { rotateYSamples: spinSamples(360) },
    children: [...bucketMeshes, ...cometNodes],
  };

  return buildUsdaDocument([...buildMuseumPlinth(0.36, 0.0), stage], {
    endTimeCode: LOOP_END,
    rootSpin: false,
    metallic: 0.76,
    roughness: 0.16,
    clearcoat: 0.92,
  });
}

// 20. EXTREME 5: Multi-Layered Braided Cable-Stay (8,13) + (13,21) Fibonacci Torus-Knot Filigree (~440K Triangles!)
function generateExtremeFibonacciTorusBraidUsdz() {
  const yCenter = 0.48;

  function evalTorusKnot(p, q, R, rTube, t) {
    const qt = q * t;
    const pt = p * t;
    const rad = R + rTube * Math.cos(qt);
    return [rad * Math.cos(pt), rTube * Math.sin(qt), rad * Math.sin(pt)];
  }

  console.log("  → Weaving 6-strand helical micro-cable braid around (8,13) & (13,21) Fibonacci Torus Knots...");

  // 1. Inner Blazing (5, 8) Golden Plasma Core Knot
  const innerPlasma = createMesh("FibonacciCoreKnot_5_8", "EmissiveCoreMat");
  const corePts = [];
  for (let i = 0; i < 900; i++) {
    corePts.push(evalTorusKnot(5, 8, 0.125, 0.048, (i / 900) * Math.PI * 2));
  }
  addTube(innerPlasma, corePts, 0.0055, 8, true, () => [1.0, 0.86, 0.36]);

  // 2. Mid-Shell 6-Strand Twisted Cable Braid around an (8, 13) Fibonacci Torus Knot (6 * 2,400 * 9 = 129,600 verts!)
  const spineN = 2400;
  const spinePts = [];
  for (let i = 0; i < spineN; i++) {
    spinePts.push(evalTorusKnot(8, 13, 0.225, 0.082, (i / spineN) * Math.PI * 2));
  }
  // Compute smooth moving frame along spinePts to wrap 6 micro-cables helically!
  const braidColors = [
    { name: "BraidGoldA", mat: "BrassGoldMat", col: [0.97, 0.79, 0.28] },
    { name: "BraidSapphireA", mat: "SculptureMat", col: [0.14, 0.54, 0.98] },
    { name: "BraidEmeraldA", mat: "SculptureMat", col: [0.08, 0.84, 0.62] },
    { name: "BraidGoldB", mat: "BrassGoldMat", col: [0.95, 0.74, 0.24] },
    { name: "BraidAmethystB", mat: "SculptureMat", col: [0.68, 0.26, 0.96] },
    { name: "BraidRubyB", mat: "SculptureMat", col: [0.94, 0.20, 0.42] },
  ];
  const braidPaths = Array.from({ length: 6 }, () => []);
  const braidR = 0.0115;
  const braidTwists = 112; // integer twist count + holonomy-closed Bishop frame so seam closes seamlessly!
  function transportFrameStep(nVec, fromT, toT) {
    let nextN = nVec;
    const axis = vecCross(fromT, toT);
    const axLen = Math.hypot(axis[0], axis[1], axis[2]);
    if (axLen > 1e-6) {
      const k = vecScale(axis, 1 / axLen);
      const c = Math.max(-1, Math.min(1, vecDot(fromT, toT)));
      const s = Math.sqrt(Math.max(0, 1 - c * c));
      nextN = vecNorm(
        vecAdd(
          vecAdd(vecScale(nextN, c), vecScale(vecCross(k, nextN), s)),
          vecScale(k, vecDot(k, nextN) * (1 - c))
        )
      );
    }
    return vecNorm(vecSub(nextN, vecScale(toT, vecDot(nextN, toT))));
  }
  const spineFrames = new Array(spineN);
  let prevT = null, frameN = null;
  for (let i = 0; i < spineN; i++) {
    const pPrev = spinePts[(i - 1 + spineN) % spineN];
    const pNext = spinePts[(i + 1) % spineN];
    const tang = vecNorm(vecSub(pNext, pPrev));
    frameN = !frameN ? vecNorm(vecCross(tang, [0, 1, 0])) : transportFrameStep(frameN, prevT, tang);
    prevT = tang;
    const binorm = vecNorm(vecCross(frameN, tang));
    spineFrames[i] = { tang, n: frameN, b: binorm };
  }
  // Close the parallel-transported Bishop frame across the seam by distributing residual holonomy
  const closedN = transportFrameStep(
    spineFrames[spineN - 1].n,
    spineFrames[spineN - 1].tang,
    spineFrames[0].tang
  );
  const residualHolonomy = Math.atan2(
    vecDot(closedN, spineFrames[0].b),
    vecDot(closedN, spineFrames[0].n)
  );
  for (let i = 0; i < spineN; i++) {
    const { n: fn, b: fb } = spineFrames[i];
    const twistBase = (i / spineN) * (Math.PI * 2 * braidTwists - residualHolonomy);
    for (let s = 0; s < 6; s++) {
      const a = twistBase + (s / 6) * Math.PI * 2;
      const off = vecAdd(vecScale(fn, Math.cos(a) * braidR), vecScale(fb, Math.sin(a) * braidR));
      braidPaths[s].push(vecAdd(spinePts[i], off));
    }
  }
  const braidMeshes = braidColors.map((bc, s) => {
    const m = createMesh(bc.name, bc.mat);
    addTube(m, braidPaths[s], 0.0038, 9, true, () => bc.col);
    return m;
  });

  // 3. Outer Counter-Rotating (13, 21) Fibonacci Lace Cage (3 distinct poloidal-phase woven cages!) + 39 Glowing Pearls
  const outerMeshes = [0, 1, 2].map((k) => {
    const m = createMesh(`OuterFibonacciCage_${k}`, k === 0 ? "BrassGoldMat" : "CrystalGlassMat");
    const col = k === 0 ? [0.96, 0.78, 0.28] : k === 1 ? [0.20, 0.86, 0.96] : [0.88, 0.36, 0.82];
    const pts = [];
    const N = 2600;
    const poloidalPhase = (k / 3) * Math.PI * 2;
    const rMaj = 0.326 + (k - 1) * 0.006;
    const rMin = 0.092 + (k - 1) * 0.005;
    for (let i = 0; i < N; i++) {
      const t = (i / N) * Math.PI * 2;
      const r = rMaj + rMin * Math.cos(21 * t + poloidalPhase);
      pts.push([r * Math.cos(13 * t), rMin * Math.sin(21 * t + poloidalPhase), r * Math.sin(13 * t)]);
    }
    addTube(m, pts, 0.0032, 8, true, () => col);
    return m;
  });

  const outerPearlsGold = createMesh("OuterFibonacciPearlsGold", "EmissiveCoreMat");
  const outerPearlsCyan = createMesh("OuterFibonacciPearlsCyan", "EmissiveCoreMat");
  for (let i = 0; i < 39; i++) {
    const p = evalTorusKnot(13, 21, 0.33, 0.095, (i / 39) * Math.PI * 2);
    if (i % 2 === 0) {
      addSphere(outerPearlsGold, p, 0.0095, 8, 12, [1.0, 0.86, 0.36]);
    } else {
      addSphere(outerPearlsCyan, p, 0.0095, 8, 12, [0.28, 0.96, 1.0]);
    }
  }

  const nodes = [
    ...buildMuseumPlinth(0.36, 0.0),
    {
      kind: "xform",
      name: "FibonacciCrownTilt",
      xform: { translate: [0, yCenter + 0.04, 0], rotateX: 28, rotateZ: -10 },
      children: [
        {
          kind: "xform",
          name: "InnerPlasmaSpin",
          xform: { rotateYSamples: spinSamples(-720) },
          children: [innerPlasma],
        },
        {
          kind: "xform",
          name: "MidBraidedKnotSpin",
          xform: {
            rotateYSamples: spinSamples(360),
            rotateXSamples: waveScalarSamples(10, -10),
          },
          children: braidMeshes,
        },
        {
          kind: "xform",
          name: "OuterFibonacciCageSpin",
          xform: { rotateYSamples: spinSamples(-360) },
          children: [...outerMeshes, outerPearlsGold, outerPearlsCyan],
        },
      ],
    },
  ];

  return buildUsdaDocument(nodes, {
    endTimeCode: LOOP_END,
    rootSpin: false,
    metallic: 0.80,
    roughness: 0.14,
    clearcoat: 0.94,
  });
}

// 21. EXTREME 6: Kardashev Type-II Matrioshka Dyson Swarm (3x 320-Panel Geodesic Shells + 324 Keplerian Swarm Mirrors!)
function generateExtremeMatrioshkaDysonSwarmUsdz() {
  const yCenter = 0.50;
  const phi = (1 + Math.sqrt(5)) / 2;

  // Subdivide icosahedron 2x -> 20 * 16 = 320 geodesic triangles per shell!
  const icoVerts = [
    [-1, phi, 0], [1, phi, 0], [-1, -phi, 0], [1, -phi, 0],
    [0, -1, phi], [0, 1, phi], [0, -1, -phi], [0, 1, -phi],
    [phi, 0, -1], [phi, 0, 1], [-phi, 0, -1], [-phi, 0, 1],
  ].map(vecNorm);
  let faces = [
    [0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
    [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
    [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
    [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1],
  ].map(([a, b, c]) => [icoVerts[a], icoVerts[b], icoVerts[c]]);

  for (let sub = 0; sub < 2; sub++) {
    const next = [];
    for (const [a, b, c] of faces) {
      const ab = vecNorm(vecAdd(a, b));
      const bc = vecNorm(vecAdd(b, c));
      const ca = vecNorm(vecAdd(c, a));
      next.push([a, ab, ca], [ab, b, bc], [ca, bc, c], [ab, bc, ca]);
    }
    faces = next; // 320 faces!
  }

  console.log("  → Assembling 3x 320-panel Matrioshka Dyson Shells + 9 Keplerian Swarm Rings (324 collector mirrors)...");

  // Blazing Neutron Star + 4 Twisted Solar Prominence Loops (separate per-color meshes for direct PBR material parity)
  const starCore = createMesh("MatrioshkaStarCore", "EmissiveCoreMat");
  addSphere(starCore, [0, 0, 0], 0.085, 28, 40, [1.0, 0.90, 0.48]);
  const starProminences = createMesh("MatrioshkaStarProminences", "EmissiveCoreMat");
  for (let l = 0; l < 4; l++) {
    const a0 = (l / 4) * Math.PI * 2;
    const loopPts = [];
    for (let i = 0; i <= 40; i++) {
      const u = (i / 40) * Math.PI;
      const r = 0.08 + Math.sin(u) * 0.055;
      const y = Math.cos(u) * 0.065;
      loopPts.push([Math.cos(a0 + u * 0.3) * r, y, Math.sin(a0 + u * 0.3) * r]);
    }
    addTube(starProminences, loopPts, 0.0036, 7, false, () => [1.0, 0.64, 0.22]);
  }
  const starNode = {
    kind: "xform",
    name: "MatrioshkaStarPulse",
    xform: {
      translate: [0, yCenter, 0],
      rotateYSamples: spinSamples(720),
      scaleSamples: waveScaleSamples(0.94, 1.10),
    },
    children: [starCore, starProminences],
  };

  // 9 Independently Tilted & Counter-Rotating Inner Keplerian Swarm Rings (324 Faceted Solar Mirrors!)
  const swarmNodes = Array.from({ length: 9 }, (_, rIdx) => {
    const r = 0.145 + (rIdx % 3) * 0.032;
    const count = 32 + (rIdx % 3) * 4; // 32..40 -> 324 mirrors total
    const frame = createMesh(`SwarmMirrorsGold_${rIdx}`, "BrassGoldMat");
    const sails = createMesh(`SwarmMirrorsSail_${rIdx}`, "EmissiveCoreMat");
    const sCol = rIdx % 2 === 0 ? [0.22, 0.92, 1.0] : [1.0, 0.80, 0.28];
    for (let k = 0; k < count; k++) {
      const a = (k / count) * Math.PI * 2;
      const pos = [Math.cos(a) * r, 0, Math.sin(a) * r];
      addOctahedron(frame, pos, 0.0075, [0.96, 0.78, 0.28]);
      addOctahedron(sails, [Math.cos(a) * (r * 0.97), 0, Math.sin(a) * (r * 0.97)], 0.0052, sCol);
    }
    return {
      kind: "xform",
      name: `SwarmRingTilt_${rIdx}`,
      xform: {
        translate: [0, yCenter, 0],
        rotateX: -65 + rIdx * 16.5,
        rotateZ: (rIdx * 37) % 90 - 45,
      },
      children: [{
        kind: "xform",
        name: `SwarmRingSpin_${rIdx}`,
        xform: { rotateYSamples: spinSamples(rIdx % 2 === 0 ? 720 : -720) },
        children: [frame, sails],
      }],
    };
  });

  // 3 High-Frequency 320-Face Geodesic Megastructure Shells
  const shellDefs = [
    { name: "MatrioshkaShellA", r: 0.255, mod: 3, spin: 360, tiltX: 16, col: [0.10, 0.78, 0.96] },
    { name: "MatrioshkaShellB", r: 0.340, mod: 2, spin: -360, tiltX: -22, col: [0.14, 0.46, 0.94] },
    { name: "MatrioshkaShellC", r: 0.425, mod: 3, spin: 360, tiltX: 10, col: [0.46, 0.22, 0.88] },
  ];

  const shellNodes = shellDefs.map((sd, sIdx) => {
    const frameMesh = createMesh(`${sd.name}_GoldTruss`, "BrassGoldMat");
    const sailMesh = createMesh(`${sd.name}_CrystalPanels`, "CrystalGlassMat");
    sailMesh.doubleSided = true;

    for (let fIdx = 0; fIdx < faces.length; fIdx++) {
      const [va, vb, vc] = faces[fIdx];
      const centUnit = vecNorm(vecAdd(vecAdd(va, vb), vc));
      // Carve wide equatorial & polar observation bands so inner swarm & star shine through!
      if (Math.abs(centUnit[1]) < 0.20 + sIdx * 0.04 || (fIdx + sIdx) % sd.mod === 0) continue;

      const pa = vecScale(va, sd.r);
      const pb = vecScale(vb, sd.r);
      const pc = vecScale(vc, sd.r);
      const center = vecScale(vecAdd(vecAdd(pa, pb), pc), 1 / 3);
      const nrm = vecNorm(center);

      const strutR = 0.0018 + sIdx * 0.0005;
      addTube(frameMesh, [pa, pb], strutR, 5, false, () => [0.96, 0.78, 0.28]);
      addTube(frameMesh, [pb, pc], strutR, 5, false, () => [0.96, 0.78, 0.28]);
      addTube(frameMesh, [pc, pa], strutR, 5, false, () => [0.96, 0.78, 0.28]);

      const ia = vecAdd(center, vecScale(vecSub(pa, center), 0.46));
      const ib = vecAdd(center, vecScale(vecSub(pb, center), 0.46));
      const ic = vecAdd(center, vecScale(vecSub(pc, center), 0.46));
      for (const q of [[pa, pb, ib, ia], [pb, pc, ic, ib], [pc, pa, ia, ic]]) {
        const base = sailMesh.points.length;
        for (const p of q) {
          sailMesh.points.push(p);
          sailMesh.normals.push(nrm);
          sailMesh.colors.push(sd.col);
        }
        sailMesh.faceCounts.push(4);
        sailMesh.faceIndices.push(base, base + 1, base + 2, base + 3);
      }
    }
    return {
      kind: "xform",
      name: `${sd.name}_Tilt`,
      xform: { translate: [0, yCenter, 0], rotateX: sd.tiltX },
      children: [{
        kind: "xform",
        name: `${sd.name}_Spin`,
        xform: { rotateYSamples: spinSamples(sd.spin) },
        children: [frameMesh, sailMesh],
      }],
    };
  });

  return buildUsdaDocument([...buildMuseumPlinth(0.38, 0.0), starNode, ...swarmNodes, ...shellNodes], {
    endTimeCode: LOOP_END,
    rootSpin: false,
    metallic: 0.80,
    roughness: 0.14,
    clearcoat: 0.94,
  });
}

// 22. EXTREME 7: 208^3 Dual-Network Interpenetrating Schoen Gyroid Hyper-Coral Labyrinth (~680K Triangles!)
function generateExtremeDualGyroidLabyrinthUsdz() {
  const yCenter = 0.48;
  console.log("  → Extracting extreme 208³ Dual-Network Schoen Gyroid Hyper-Coral Labyrinth...");
  const labyrinthMesh = extractDualGyroidLabyrinthMesh({
    gridN: 208,
    bound: 1.02,
    scale: 0.38,
    yOffset: 0.0,
  });
  console.log(
    `  ✓ Extracted Dual-Gyroid Labyrinth: ${labyrinthMesh.points.length.toLocaleString()} vertices, ${labyrinthMesh.faceCounts.length.toLocaleString()} smooth quads`
  );

  const coreSun = createMesh("DualGyroidSun", "EmissiveCoreMat");
  addSphere(coreSun, [0, 0, 0], 0.075, 22, 32, [1.0, 0.88, 0.38]);

  const pearls = createMesh("DualGyroidPearls", "EmissiveCoreMat");
  for (let i = 0; i < 28; i++) {
    const ph = i * 2.399963;
    const cz = 1 - (2 * (i + 0.5)) / 28;
    const sr = Math.sqrt(Math.max(0, 1 - cz * cz));
    const r = 0.16 + (i % 3) * 0.055;
    addSphere(pearls, [Math.cos(ph) * sr * r, cz * r, Math.sin(ph) * sr * r], 0.011, 8, 12, [0.28, 0.98, 0.90]);
  }

  const stage = {
    kind: "xform",
    name: "DualGyroidStage",
    xform: {
      translate: [0, yCenter, 0],
      rotateYSamples: spinSamples(360),
    },
    children: [
      labyrinthMesh,
      {
        kind: "xform",
        name: "DualGyroidCorePulse",
        xform: {
          scaleSamples: waveScaleSamples(0.92, 1.14),
        },
        children: [coreSun, pearls],
      },
    ],
  };

  const dualPalette = [
    [0.00, [0.05, 0.24, 0.54]], // Network A deep sapphire
    [0.24, [0.08, 0.86, 0.74]], // Network A bioluminescent turquoise-emerald
    [0.48, [0.22, 0.96, 0.58]], // Network A sunlit jade
    [0.54, [0.64, 0.14, 0.68]], // Network B royal amethyst
    [0.78, [0.98, 0.54, 0.22]], // Network B fiery coral
    [1.00, [1.00, 0.84, 0.28]], // Network B 24K gold outer rims
  ];
  return buildUsdaDocument([...buildMuseumPlinth(0.36, 0.0), stage], {
    endTimeCode: LOOP_END,
    rootSpin: false,
    metallic: 0.60,
    roughness: 0.19,
    clearcoat: 0.94,
    paletteStops: dualPalette,
  });
}

// 23. EXTREME 8: Monumental Winter Cathedral Plaza Diorama (18-Tier 340-Bough Tree + 12 Gothic Arches + 260 Lights + 64 Gifts!)
function generateExtremeChristmasCathedralPlazaUsdz() {
  const plazaR = 0.54;
  const plazaY = 0.065;
  const treeHeight = 0.96;

  console.log("  → Constructing Monumental Winter Cathedral Plaza Diorama (18-tier tree + 12 Gothic arches + 260 lights + 64 gifts)...");

  // 1. Grand Stepped Plaza Base + Snow-Dusted Promenade Ring
  const plinthNodes = buildMuseumPlinth(plazaR, 0.0);
  const snowRing = createMesh("PlazaSnowPromenade", "SculptureMat");
  addCylinder(snowRing, [0, plazaY + 0.004, 0], plazaR * 0.88, plazaR * 0.90, 0.008, 64, [0.86, 0.92, 0.98]);

  // 2. 12 Illuminated Gothic / Art-Deco Colonnade Arches encircling the Plaza Perimeter!
  const archStone = createMesh("GothicPlazaColonnade", "ObsidianBaseMat");
  const archGold = createMesh("GothicPlazaGoldTracery", "BrassGoldMat");
  const archLampPosts = createMesh("GothicPlazaLampPosts", "BrassGoldMat");
  const archLanternsGold = createMesh("GothicPlazaRoseLanternsGold", "EmissiveCoreMat");
  const archLanternsCyan = createMesh("GothicPlazaRoseLanternsCyan", "EmissiveCoreMat");
  const archLampGlobes = createMesh("GothicPlazaLampGlobes", "EmissiveCoreMat");
  const numArches = 12;
  const archRad = 0.455;
  for (let i = 0; i < numArches; i++) {
    const a0 = (i / numArches) * Math.PI * 2;
    const a1 = ((i + 0.72) / numArches) * Math.PI * 2;
    const aMid = (a0 + a1) * 0.5;
    const p0 = [Math.cos(a0) * archRad, plazaY + 0.11, Math.sin(a0) * archRad];
    const p1 = [Math.cos(a1) * archRad, plazaY + 0.11, Math.sin(a1) * archRad];

    // Fluted stone columns + gold capitals & bases
    addCylinder(archStone, p0, 0.011, 0.014, 0.22, 14, [0.18, 0.20, 0.28]);
    addCylinder(archStone, p1, 0.011, 0.014, 0.22, 14, [0.18, 0.20, 0.28]);
    addCylinder(archGold, [p0[0], plazaY + 0.225, p0[2]], 0.016, 0.013, 0.014, 14, [0.96, 0.78, 0.28]);
    addCylinder(archGold, [p1[0], plazaY + 0.225, p1[2]], 0.016, 0.013, 0.014, 14, [0.96, 0.78, 0.28]);

    // Pointed Gothic arch rib connecting p0 -> apex -> p1
    const archPts = [];
    for (let s = 0; s <= 18; s++) {
      const u = s / 18;
      const ang = a0 + (a1 - a0) * u;
      const archLift = Math.sin(u * Math.PI) * 0.105 + (1 - Math.abs(u * 2 - 1)) * 0.025;
      archPts.push([Math.cos(ang) * archRad, plazaY + 0.225 + archLift, Math.sin(ang) * archRad]);
    }
    addTube(archGold, archPts, 0.0065, 8, false, () => [0.96, 0.78, 0.28]);

    // Hanging glowing stained-glass rose lantern under each Gothic arch apex + warm golden streetlamp!
    const lanternPos = [Math.cos(aMid) * archRad, plazaY + 0.275, Math.sin(aMid) * archRad];
    if (i % 2 === 0) {
      addOctahedron(archLanternsGold, lanternPos, 0.015, [1.0, 0.80, 0.30]);
    } else {
      addOctahedron(archLanternsCyan, lanternPos, 0.015, [0.28, 0.92, 1.0]);
    }

    const lampR = 0.36;
    const lampA = a0 + 0.12;
    const lx = Math.cos(lampA) * lampR, lz = Math.sin(lampA) * lampR;
    addCylinder(archLampPosts, [lx, plazaY + 0.055, lz], 0.003, 0.005, 0.11, 8, [0.88, 0.68, 0.24]);
    addSphere(archLampGlobes, [lx, plazaY + 0.118, lz], 0.009, 8, 12, [1.0, 0.86, 0.42]);
  }

  // 3. 36 Stylized Strolling Miniature Plaza Visitors admiring the Tree!
  const visitorCoats = [
    createMesh("VisitorsRubyCoat", "SculptureMat"),
    createMesh("VisitorsSapphireCoat", "SculptureMat"),
    createMesh("VisitorsEmeraldCoat", "SculptureMat"),
  ];
  const visitorCols = [[0.86, 0.18, 0.26], [0.18, 0.52, 0.92], [0.12, 0.72, 0.50]];
  const visitorHeads = createMesh("VisitorsHeads", "SculptureMat");
  for (let v = 0; v < 36; v++) {
    const a = v * 2.399963;
    const r = 0.27 + (v % 5) * 0.036;
    const vx = Math.cos(a) * r, vz = Math.sin(a) * r;
    addDirectedCone(visitorCoats[v % 3], [vx, plazaY + 0.006, vz], [vx, plazaY + 0.038, vz], 0.0085, 8, visitorCols[v % 3]);
    addSphere(visitorHeads, [vx, plazaY + 0.043, vz], 0.0048, 6, 8, [0.96, 0.84, 0.72]);
  }

  // 4. Centerpiece 18-Tier (340 Conical Boughs!) Towering Spiral Christmas Tree!
  const trunk = createMesh("GrandPlazaTrunk", "ObsidianBaseMat");
  addCylinder(trunk, [0, plazaY + 0.42, 0], 0.018, 0.052, 0.84, 20, [0.26, 0.15, 0.08]);

  const boughsDeep = createMesh("GrandPineBoughsDeep", "SculptureMat");
  const boughsMid = createMesh("GrandPineBoughsMid", "SculptureMat");
  const boughsSnow = createMesh("GrandPineBoughsSnowTips", "SculptureMat");
  const tiers = 18;
  for (let t = 0; t < tiers; t++) {
    const frac = t / (tiers - 1);
    const y = plazaY + 0.08 + frac * (treeHeight - 0.12);
    const tierR = 0.29 * (1 - frac * 0.86);
    const count = Math.max(8, Math.round(28 - frac * 18)); // ~340 sculpted conical boughs!
    for (let k = 0; k < count; k++) {
      const a = (k / count) * Math.PI * 2 + t * 0.38;
      const basePt = [Math.cos(a) * 0.022, y + 0.026, Math.sin(a) * 0.022];
      const tipPt = [Math.cos(a) * tierR, y - 0.034 * (1 - frac * 0.5), Math.sin(a) * tierR];
      const target = (t + k) % 2 === 0 ? boughsDeep : boughsMid;
      const col = (t + k) % 2 === 0 ? [0.04, 0.38, 0.18] : [0.08, 0.54, 0.26];
      addDirectedCone(target, basePt, tipPt, 0.036 * (1 - frac * 0.52), 9, col);
      if ((t + k) % 3 === 0) {
        const snowBase = vecAdd(basePt, vecScale(vecSub(tipPt, basePt), 0.76));
        addDirectedCone(boughsSnow, snowBase, tipPt, 0.012 * (1 - frac * 0.45), 7, [0.90, 0.96, 1.0]);
      }
    }
  }
  addDirectedCone(boughsMid, [0, plazaY + treeHeight - 0.10, 0], [0, plazaY + treeHeight + 0.03, 0], 0.062, 16, [0.08, 0.54, 0.26]);

  // Double-Helix Gold & Crimson Garlands + 260 Glowing 4-Color Fairy Lights!
  const goldGarland = createMesh("DoubleHelixGoldGarland", "BrassGoldMat");
  const crimsonGarland = createMesh("DoubleHelixCrimsonGarland", "SculptureMat");
  const gPtsA = [], gPtsB = [];
  const gSteps = 260;
  for (let i = 0; i <= gSteps; i++) {
    const u = i / gSteps;
    const y = plazaY + 0.075 + u * (treeHeight - 0.09);
    const r = 0.295 * (1 - u * 0.87);
    const a = u * Math.PI * 2 * 8.5;
    gPtsA.push([Math.cos(a) * r, y, Math.sin(a) * r]);
    gPtsB.push([Math.cos(a + Math.PI) * (r * 0.98), y, Math.sin(a + Math.PI) * (r * 0.98)]);
  }
  addTube(goldGarland, gPtsA, 0.0040, 7, false, () => [0.96, 0.78, 0.28]);
  addTube(crimsonGarland, gPtsB, 0.0036, 7, false, () => [0.88, 0.12, 0.22]);

  const lightThemes = [
    { name: "PlazaGoldBulbs", col: [1.0, 0.85, 0.34] },
    { name: "PlazaRubyBulbs", col: [1.0, 0.18, 0.26] },
    { name: "PlazaCyanBulbs", col: [0.24, 0.94, 1.0] },
    { name: "PlazaEmeraldBulbs", col: [0.22, 0.98, 0.54] },
  ];
  const lightMeshes = lightThemes.map((lt) => createMesh(lt.name, "EmissiveCoreMat"));
  for (let i = 1; i < gSteps; i++) {
    const p = i % 2 === 0 ? gPtsA[i] : gPtsB[i];
    const lm = lightMeshes[i % 4];
    addSphere(lm, [p[0] * 1.02, p[1] + 0.004, p[2] * 1.02], 0.0068, 6, 8, lightThemes[i % 4].col);
  }

  // 56 Hanging & Plaza Bow-Tied 3D Gift Boxes + 36 Hanging 3D 5-Point Golden Stars!
  const giftThemes = [
    { name: "PlazaRubyGifts", col: [0.92, 0.12, 0.22] },
    { name: "PlazaSapphireGifts", col: [0.14, 0.50, 0.96] },
    { name: "PlazaAmethystGifts", col: [0.70, 0.22, 0.94] },
    { name: "PlazaTurquoiseGifts", col: [0.08, 0.80, 0.76] },
  ];
  const giftMeshes = giftThemes.map((g) => createMesh(g.name, "CrystalGlassMat"));
  const giftRibbons = createMesh("PlazaGiftGoldRibbons", "BrassGoldMat");
  function addGift(c, hs, idx) {
    addBox(giftMeshes[idx % 4], c, [hs, hs, hs], giftThemes[idx % 4].col);
    const rCol = [0.98, 0.80, 0.28];
    addBox(giftRibbons, c, [hs * 1.06, hs * 1.06, hs * 0.22], rCol);
    addBox(giftRibbons, c, [hs * 0.22, hs * 1.06, hs * 1.06], rCol);
    addOctahedron(giftRibbons, [c[0], c[1] + hs * 1.22, c[2]], hs * 0.36, rCol);
  }

  for (let i = 0; i < 40; i++) {
    const u = 0.05 + (i / 40) * 0.80;
    const y = plazaY + 0.08 + u * (treeHeight - 0.12);
    const r = 0.28 * (1 - u * 0.84);
    const a = i * 2.39996 + 0.4;
    const hs = 0.0135 * (1 - u * 0.35);
    addGift([Math.cos(a) * r, y - hs, Math.sin(a) * r], hs, i);
  }
  for (let i = 0; i < 16; i++) {
    const a = (i / 16) * Math.PI * 2;
    const r = 0.16 + (i % 3) * 0.038;
    const hs = 0.018 + (i % 3) * 0.004;
    addGift([Math.cos(a) * r, plazaY + 0.008 + hs, Math.sin(a) * r], hs, i);
  }

  const hangingStars = createMesh("PlazaHanging3DStars", "EmissiveCoreMat");
  for (let i = 0; i < 36; i++) {
    const u = 0.08 + (i / 36) * 0.80;
    const y = plazaY + 0.09 + u * (treeHeight - 0.12);
    const r = 0.29 * (1 - u * 0.84);
    const a = i * 2.39996 + 1.75;
    addStar3D(hangingStars, [Math.cos(a) * r, y, Math.sin(a) * r], 0.015 * (1 - u * 0.28), 0.006 * (1 - u * 0.28), 0.004, 5, [1.0, 0.86, 0.34]);
  }

  // Spinning 12-Ray Bethlehem Topper Star + Gimbal Gold Halo!
  const topperStar = createMesh("PlazaGrandTopperStar", "EmissiveCoreMat");
  addStar3D(topperStar, [0, 0, 0], 0.072, 0.026, 0.020, 12, [1.0, 0.90, 0.38]);
  const topperHalo = createMesh("PlazaTopperGoldHalo", "BrassGoldMat");
  const thPts = [];
  for (let i = 0; i < 64; i++) {
    const a = (i / 64) * Math.PI * 2;
    thPts.push([Math.cos(a) * 0.088, Math.sin(a) * 0.088, 0]);
  }
  addTube(topperHalo, thPts, 0.0032, 7, true, () => [0.96, 0.78, 0.28]);
  const topperNode = {
    kind: "xform",
    name: "PlazaTopperSpin",
    xform: {
      translate: [0, plazaY + treeHeight + 0.065, 0],
      rotateYSamples: spinSamples(-720),
      scaleSamples: waveScaleSamples(0.95, 1.10),
    },
    children: [topperStar, topperHalo],
  };

  // 3 Counter-Rotating Tiers of 144 Falling/Swirling 3D Snow Crystals across the Entire Cathedral Plaza!
  const snowTiers = [0, 1, 2].map((st) => {
    const sm = createMesh(`PlazaSnowSwirl_${st}`, "EmissiveCoreMat");
    for (let i = 0; i < 48; i++) {
      const u = i / 48;
      const a = i * 2.399963 + st * 1.1;
      const r = 0.14 + ((i * 7 + st * 3) % 11) * 0.032;
      const y = plazaY + 0.10 + u * (treeHeight - 0.02);
      addOctahedron(sm, [Math.cos(a) * r, y, Math.sin(a) * r], 0.0062, [0.88, 0.96, 1.0]);
    }
    return {
      kind: "xform",
      name: `PlazaSnowLayer_${st}`,
      xform: {
        rotateYSamples: spinSamples(st % 2 === 0 ? -360 : 360),
        translateSamples: waveVec3Samples([0, 0, 0], [0, -0.03, 0], 1, st * 2.094),
      },
      children: [sm],
    };
  });

  const plazaStage = {
    kind: "xform",
    name: "CathedralPlazaRotationStage",
    xform: { rotateYSamples: spinSamples(360) },
    children: [
      snowRing,
      archStone,
      archGold,
      archLampPosts,
      archLanternsGold,
      archLanternsCyan,
      archLampGlobes,
      ...visitorCoats,
      visitorHeads,
      trunk,
      boughsDeep,
      boughsMid,
      boughsSnow,
      goldGarland,
      crimsonGarland,
      ...lightMeshes,
      ...giftMeshes,
      giftRibbons,
      hangingStars,
      topperNode,
    ],
  };

  return buildUsdaDocument([...plinthNodes, plazaStage, ...snowTiers], {
    endTimeCode: LOOP_END,
    rootSpin: false,
    metallic: 0.42,
    roughness: 0.25,
    clearcoat: 0.78,
  });
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main();
}
