#!/usr/bin/env node
// Lagopus Museum-Grade 6DoF Animated USDZ & Fractal Sculpture Exporter for Apple Vision Pro
// Generates high-detail 3D mathematical & recursive animated fractal sculptures with:
//   - Exact smooth vertex normals (Bishop parallel-transport frames on tubes, analytical gradients on fractals)
//   - Multi-material PBR library (Iridescent Metallic Clearcoat, 24K Brushed Brass, Emissive Core, Crystal Glass, Obsidian Base)
//   - Deep hierarchical Xform time-sampled keyframe animations (60fps seamless 6s loops, 100% RealityKit / Quick Look native)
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
  extractGyroidReefMesh,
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

function makeGradientPalettePng(stops, width = 256, height = 4) {
  // stops: [[pos01, [r,g,b]], ...] with r,g,b in [0..1]
  const raw = Buffer.alloc(height * (1 + width * 3));
  for (let x = 0; x < width; x++) {
    const t = x / (width - 1);
    let s0 = stops[0];
    let s1 = stops[stops.length - 1];
    for (let i = 0; i < stops.length - 1; i++) {
      if (t >= stops[i][0] && t <= stops[i + 1][0]) {
        s0 = stops[i];
        s1 = stops[i + 1];
        break;
      }
    }
    const f = s1[0] > s0[0] ? (t - s0[0]) / (s1[0] - s0[0]) : 0;
    const r = Math.round(Math.max(0, Math.min(1, s0[1][0] + (s1[1][0] - s0[1][0]) * f)) * 255);
    const g = Math.round(Math.max(0, Math.min(1, s0[1][1] + (s1[1][1] - s0[1][1]) * f)) * 255);
    const b = Math.round(Math.max(0, Math.min(1, s0[1][2] + (s1[1][2] - s0[1][2]) * f)) * 255);
    for (let y = 0; y < height; y++) {
      const rowOff = y * (1 + width * 3);
      raw[rowOff] = 0;
      raw[rowOff + 1 + x * 3] = r;
      raw[rowOff + 1 + x * 3 + 1] = g;
      raw[rowOff + 1 + x * 3 + 2] = b;
    }
  }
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

function formatTimeSamples(samples, isVec3 = false) {
  const lines = samples.map(([t, val]) => {
    const vStr = isVec3
      ? `(${val[0].toFixed(4)}, ${val[1].toFixed(4)}, ${val[2].toFixed(4)})`
      : Number(val).toFixed(3);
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
  return `
${indent}def Mesh "${m.name}" (
${indent}    prepend apiSchemas = ["MaterialBindingAPI"]
${indent})
${indent}{${doubleSidedLine}
${ind2}rel material:binding = </Root/Materials/${m._resolvedMaterial || m.material || "SculptureMat"}>
${ind2}int[] faceVertexCounts = [${m.faceCounts.join(", ")}]
${ind2}int[] faceVertexIndices = [${m.faceIndices.join(", ")}]
${ind2}point3f[] points = ${formatVec3Array(m.points)}${normalsBlock}${uvsBlock}
${ind2}color3f[] primvars:displayColor = ${formatVec3Array(m.colors)} (
${ind2}    interpolation = "vertex"
${ind2})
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

function buildUsdaDocument(
  nodes,
  {
    endTimeCode = 360,
    rootSpin = true,
    metallic = 0.72,
    roughness = 0.18,
    clearcoat = 0.85,
    paletteStops = null,
  } = {}
) {
  const rootSpinBlock = rootSpin
    ? `    float xformOp:rotateY.timeSamples = {
        0: 0,
        ${endTimeCode}: 360,
    }
    uniform token[] xformOpOrder = ["xformOp:rotateY"]\n`
    : "";

  // Auto-resolve direct-RGB PBR materials (100% native across Apple SceneKit, macOS Quick Look & Vision Pro RealityKit)
  // and bind UV-mapped gradient meshes to PaletteSculptureMat backed by UsdUVTexture @palette.png@.
  const materialDefs = new Map();
  let usesPalette = false;

  const presets = {
    SculptureMat: { metallic, roughness, clearcoat, clearcoatRoughness: 0.10, emissive: false },
    BrassGoldMat: { metallic: 0.92, roughness: 0.20, clearcoat: 0.72, clearcoatRoughness: 0.14, emissive: false },
    EmissiveCoreMat: { metallic: 0.08, roughness: 0.15, clearcoat: 0.20, clearcoatRoughness: 0.10, emissive: true },
    CrystalGlassMat: { metallic: 0.16, roughness: 0.08, clearcoat: 1.0, clearcoatRoughness: 0.04, ior: 1.52, emissive: false },
    ObsidianBaseMat: { metallic: 0.18, roughness: 0.30, clearcoat: 0.65, clearcoatRoughness: 0.16, emissive: false },
  };

  function registerDirectMaterial(baseName, rgb) {
    const r = Math.max(0, Math.min(1, rgb[0]));
    const g = Math.max(0, Math.min(1, rgb[1]));
    const b = Math.max(0, Math.min(1, rgb[2]));
    const hex = [r, g, b].map((v) => Math.round(v * 255).toString(16).padStart(2, "0")).join("");
    const matName = `${baseName}_${hex}`;
    if (!materialDefs.has(matName)) {
      const p = presets[baseName] || presets.SculptureMat;
      const emissiveLine = p.emissive
        ? `\n                color3f inputs:emissiveColor = (${(r * 1.15).toFixed(4)}, ${(g * 1.15).toFixed(4)}, ${(b * 1.15).toFixed(4)})`
        : "";
      const iorLine = p.ior ? `\n                float inputs:ior = ${p.ior}` : "";
      materialDefs.set(
        matName,
        `        def Material "${matName}"
        {
            token outputs:surface.connect = </Root/Materials/${matName}/PreviewSurface.outputs:surface>
            def Shader "PreviewSurface"
            {
                uniform token info:id = "UsdPreviewSurface"
                float inputs:clearcoat = ${p.clearcoat}
                float inputs:clearcoatRoughness = ${p.clearcoatRoughness}
                color3f inputs:diffuseColor = (${r.toFixed(4)}, ${g.toFixed(4)}, ${b.toFixed(4)})${emissiveLine}${iorLine}
                float inputs:metallic = ${p.metallic}
                float inputs:roughness = ${p.roughness}
                token outputs:surface
            }
        }`
      );
    }
    return matName;
  }

  function walkAssign(node) {
    if (node.kind === "xform") {
      for (const c of node.children || []) walkAssign(c);
      return;
    }
    const base = node.material || "SculptureMat";
    if (node.uvs && node.uvs.length === node.points.length && paletteStops) {
      usesPalette = true;
      node._resolvedMaterial = "PaletteSculptureMat";
    } else {
      const col = node.colors && node.colors.length > 0 ? node.colors[0] : [0.85, 0.72, 0.32];
      node._resolvedMaterial = registerDirectMaterial(base, col);
    }
  }
  for (const n of nodes) walkAssign(n);

  if (usesPalette) {
    materialDefs.set(
      "PaletteSculptureMat",
      `        def Material "PaletteSculptureMat"
        {
            token outputs:surface.connect = </Root/Materials/PaletteSculptureMat/PreviewSurface.outputs:surface>
            def Shader "PreviewSurface"
            {
                uniform token info:id = "UsdPreviewSurface"
                float inputs:clearcoat = ${clearcoat}
                float inputs:clearcoatRoughness = 0.09
                color3f inputs:diffuseColor.connect = </Root/Materials/PaletteSculptureMat/PaletteTex.outputs:rgb>
                float inputs:metallic = ${metallic}
                float inputs:roughness = ${roughness}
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
                token inputs:wrapT = "clamp"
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
    timeCodesPerSecond = 60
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
  return { usda, paletteStops: usesPalette ? paletteStops : null };
}

// ============================================================================
// 1. UPGRADED: Museum-Grade Lorenz Attractor (7 Jewel RK4 Ribbons + Orbiting Comets + Plinth)
// ============================================================================
function generateLorenzUsdz() {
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

  // Animated luminous comet orbs flying smoothly along the actual Lorenz attractor wings!
  const cometNodes = cometPaths.map((cp, idx) => {
    const orb = createMesh(`LorenzComet_${idx}`, "EmissiveCoreMat");
    addSphere(orb, [0, 0, 0], 0.022, 12, 18, hslToRgb(cp.hue + 0.04, 0.96, 0.68));
    const samples = [];
    const steps = 60;
    for (let k = 0; k <= steps; k++) {
      const tCode = Math.round((k / steps) * 360);
      const pIdx = Math.floor(((k / steps) * 0.85 + idx * 0.03) * (cp.pts.length - 1));
      samples.push([tCode, cp.pts[pIdx]]);
    }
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
      xform: { rotateYSamples: [[0, 0], [360, 360]] },
      children: [...ribbonMeshes, ...cometNodes],
    },
  ];
  return buildUsdaDocument(nodes, { endTimeCode: 360, rootSpin: false, metallic: 0.72, roughness: 0.18, clearcoat: 0.9 });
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
      xform: { rotateYSamples: [[0, 0], [360, cfg.spin]] },
      children: [shellMesh, beadMesh],
    });
  }

  // Luminous central Hopf axis fiber
  const axisFiber = createMesh("HopfCentralAxis", "EmissiveCoreMat");
  addTube(axisFiber, [[0, 0.06, 0], [0, 0.84, 0]], 0.0085, 12, false, () => [1.0, 0.82, 0.34]);

  const nodes = [...buildMuseumPlinth(0.32, 0.0), axisFiber, ...shellNodes];
  return buildUsdaDocument(nodes, { endTimeCode: 360, rootSpin: false, metallic: 0.76, roughness: 0.16, clearcoat: 0.92 });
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
      rotateXSamples: [[0, 0], [360, 360]],
      rotateYSamples: [[0, 0], [360, -720]],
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
      xform: { translate: [0, 0.072, 0], rotateYSamples: [[0, 0], [360, 360]] },
      children: [gear1],
    },
    {
      kind: "xform",
      name: "ClockGear2",
      xform: { translate: [0, 0.105, 0], rotateYSamples: [[0, 0], [360, -540]] },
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
        xform: { rotateX: 18, rotateYSamples: [[0, 0], [360, spec.moon.spin]] },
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
          xform: { rotateYSamples: [[0, 0], [360, spec.spin]] },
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
  return buildUsdaDocument(nodes, { endTimeCode: 360, rootSpin: false, metallic: 0.90, roughness: 0.16, clearcoat: 0.90 });
}

// ============================================================================
// 4. NEW FRACTAL ANIMATION: Level-3 Recursive Breathing Menger Sponge Kinetic Fractal
// ============================================================================
function generateMengerFractalUsdz() {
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

        const tSamples = [];
        const rSamples = [];
        const steps = 36;
        for (let k = 0; k <= steps; k++) {
          const u = k / steps;
          const tCode = Math.round(u * 360);
          const breathe = 1.0 + 0.34 * Math.pow(Math.sin(u * Math.PI), 1.6);
          tSamples.push([tCode, [dx * baseUnit * breathe, dy * baseUnit * breathe, dz * baseUnit * breathe]]);
          const spinSign = (dx + dy + dz) % 2 === 0 ? 1 : -1;
          rSamples.push([tCode, spinSign * 180 * (0.5 - 0.5 * Math.cos(u * Math.PI * 2))]);
        }

        subSpongeNodes.push({
          kind: "xform",
          name: `MengerCell_${slotIdx}`,
          xform: {
            translateSamples: tSamples,
            rotateYSamples: rSamples,
            rotateXSamples: isCorner ? rSamples : undefined,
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
      rotateYSamples: [[0, 0], [360, -720]],
      rotateXSamples: [[0, 0], [360, 360]],
      scaleSamples: [
        [0, [0.85, 0.85, 0.85]],
        [180, [1.28, 1.28, 1.28]],
        [360, [0.85, 0.85, 0.85]],
      ],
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
        rotateYSamples: [[0, 0], [360, 360]],
      },
      children: [coreNode, ...subSpongeNodes],
    },
  ];
  return buildUsdaDocument(nodes, { endTimeCode: 360, rootSpin: false, metallic: 0.86, roughness: 0.16, clearcoat: 0.9 });
}

// ============================================================================
// 5. NEW FRACTAL ANIMATION: 4-Level Hierarchical Blooming Sierpinski-Octahedral Fractal
// ============================================================================
function generateSierpinskiBloomUsdz() {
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

      const tSamples = [];
      const rSamples = [];
      const steps = 24;
      const phase = depth * 0.8 + i * 0.45;
      for (let k = 0; k <= steps; k++) {
        const u = k / steps;
        const tCode = Math.round(u * 360);
        const bloom = 1.0 + 0.32 * (0.5 - 0.5 * Math.cos(u * Math.PI * 2 + phase * 0.0));
        tSamples.push([tCode, [d[0] * baseDist * bloom, d[1] * baseDist * bloom, d[2] * baseDist * bloom]]);
        const deg = (i % 2 === 0 ? 1 : -1) * (depth === 3 ? 180 : 360) * u;
        rSamples.push([tCode, deg]);
      }

      children.push({
        kind: "xform",
        name: `BloomBranch_d${depth}_${id}_${i}`,
        xform: {
          translateSamples: tSamples,
          rotateYSamples: rSamples,
          rotateZSamples: depth >= 2 ? [[0, 0], [180, 22 * (i % 2 === 0 ? 1 : -1)], [360, 0]] : undefined,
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
        rotateYSamples: [[0, 0], [360, 360]],
      },
      children: [rootFractal],
    },
  ];
  return buildUsdaDocument(nodes, { endTimeCode: 360, rootSpin: false, metallic: 0.78, roughness: 0.14, clearcoat: 0.95 });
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
      rotateYSamples: [[0, 0], [360, 360]],
      rotateXSamples: [[0, -12], [180, 12], [360, -12]],
      scaleSamples: [
        [0, [0.97, 0.97, 0.97]],
        [180, [1.05, 1.05, 1.05]],
        [360, [0.97, 0.97, 0.97]],
      ],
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
          xform: { rotateYSamples: [[0, 0], [360, h.spin]] },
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
    endTimeCode: 360,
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
        xform: { rotateYSamples: [[0, 0], [360, cg.spin]] },
        children: [m],
      }],
    };
  });

  // Counter-rotate the fractal generations subtly against each other for hypnotic 3D kinetic motion!
  const genNodes = [
    {
      kind: "xform",
      name: "ApollonianGen_0",
      xform: { translate: [0, yCenter, 0], rotateYSamples: [[0, 0], [360, 360]] },
      children: gen0Meshes,
    },
    ...genMeshes.map((gm, idx) => ({
      kind: "xform",
      name: `ApollonianGen_${idx + 1}`,
      xform: {
        translate: [0, yCenter, 0],
        rotateYSamples: [[0, 0], [360, (idx + 1) % 2 === 0 ? 360 : -360]],
        scaleSamples:
          idx >= 1
            ? [[0, [0.96, 0.96, 0.96]], [180, [1.06, 1.06, 1.06]], [360, [0.96, 0.96, 0.96]]]
            : undefined,
      },
      children: [gm],
    })),
  ];

  const nodes = [...buildMuseumPlinth(0.32, 0.0), ...genNodes, ...cageNodes];
  return buildUsdaDocument(nodes, { endTimeCode: 360, rootSpin: false, metallic: 0.76, roughness: 0.14, clearcoat: 0.95 });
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
      rotateXSamples: [[0, 14], [180, -14], [360, 14]],
      rotateYSamples: [[0, 0], [360, 360]],
      scaleSamples: [[0, [0.97, 0.97, 0.97]], [180, [1.05, 1.05, 1.05]], [360, [0.97, 0.97, 0.97]]],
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
        xform: { rotateYSamples: [[0, 0], [360, h.spin]] },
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
    endTimeCode: 360,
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
      rotateYSamples: [[0, 0], [360, cfg.spin]],
      rotateXSamples: s % 2 === 0 ? [[0, 8], [180, -8], [360, 8]] : undefined,
    },
    children: [shellMeshes[s], vertMeshes[s]],
  }));

  return buildUsdaDocument([...buildMuseumPlinth(0.32, 0.0), coreStar, ...shellNodes], {
    endTimeCode: 360,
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
      rotateYSamples: [[0, 0], [360, spec.spin]],
    },
    children: [strutMeshes[idx], nodeMeshes[idx]],
  }));

  const coreGem = createMesh("E8CartanCore", "EmissiveCoreMat");
  addOctahedron(coreGem, [0, yCenter, 0], 0.055, [1.0, 0.84, 0.34]);

  return buildUsdaDocument([...buildMuseumPlinth(0.32, 0.0), coreGem, ...shellNodes], {
    endTimeCode: 360,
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
      rotateYSamples: [[0, 0], [360, 360]],
      rotateZSamples: [[0, -10], [180, 10], [360, -10]],
      scaleSamples: [[0, [0.97, 0.97, 0.97]], [180, [1.05, 1.05, 1.05]], [360, [0.97, 0.97, 0.97]]],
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
        xform: { rotateYSamples: [[0, 0], [360, h.spin]] },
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
    endTimeCode: 360,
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
      rotateYSamples: [[0, 0], [360, 360]],
    },
    children: [
      gyroidMesh,
      {
        kind: "xform",
        name: "GyroidPulseCore",
        xform: {
          scaleSamples: [[0, [0.92, 0.92, 0.92]], [180, [1.14, 1.14, 1.14]], [360, [0.92, 0.92, 0.92]]],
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
    endTimeCode: 360,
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
function generateRiemannHelicoidUsdz() {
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

  // 6 Animated Luminous Crystal Pearls gliding smoothly up & back along the helical tracks (periodic seamless loop!)
  const travelSpan = 28;
  const pearlNodes = Array.from({ length: 6 }, (_, k) => {
    const orb = createMesh(`HelixPearl_${k}`, "EmissiveCoreMat");
    const col = k % 2 === 0 ? [0.28, 0.94, 1.0] : [1.0, 0.80, 0.30];
    addSphere(orb, [0, 0, 0], 0.017, 12, 16, col);
    const track = k % 2 === 0 ? rimLeft : rimRight;
    const baseIdx = Math.floor((k / 6) * (vSteps - travelSpan));
    const samples = [];
    for (let s = 0; s <= 36; s++) {
      const tCode = s * 10;
      const phase = (s / 36) * Math.PI * 2;
      const offset = Math.round(((1 - Math.cos(phase)) * 0.5) * travelSpan);
      const idx = Math.min(vSteps, baseIdx + offset);
      samples.push([tCode, track[idx]]);
    }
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
    xform: { rotateYSamples: [[0, 0], [360, 360]] },
    children: [helicoid, goldTrim, centralAxis, ...pearlNodes],
  };

  const helicoidPalette = [
    [0.00, [0.08, 0.18, 0.52]], // Deep cobalt axis
    [0.32, [0.10, 0.62, 0.92]], // Sapphire blue
    [0.64, [0.12, 0.88, 0.72]], // Iridescent seafoam emerald
    [1.00, [0.98, 0.80, 0.30]], // Champagne gold outer rim
  ];
  return buildUsdaDocument([...buildMuseumPlinth(0.32, 0.0), stage], {
    endTimeCode: 360,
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
      scaleSamples: [[0, [0.95, 0.95, 0.95]], [180, [1.10, 1.10, 1.10]], [360, [0.95, 0.95, 0.95]]],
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
        xform: { rotateYSamples: [[0, 0], [360, sd.spinY]] },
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
        xform: { rotateYSamples: [[0, 0], [360, pr.spin]] },
        children: [m],
      }],
    };
  });

  return buildUsdaDocument([...buildMuseumPlinth(0.34, 0.0), starNode, ...shellNodes, ...plasmaRings], {
    endTimeCode: 360,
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
      rotateYSamples: [[0, 0], [360, -720]],
      scaleSamples: [[0, [0.95, 0.95, 0.95]], [180, [1.10, 1.10, 1.10]], [360, [0.95, 0.95, 0.95]]],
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
      rotateYSamples: [[0, 0], [360, -360]],
      translateSamples: [[0, [0, 0, 0]], [180, [0, -0.025, 0]], [360, [0, 0, 0]]],
    },
    children: [snowCrystals],
  };

  const treeStage = {
    kind: "xform",
    name: "ChristmasTreeStage",
    xform: { rotateYSamples: [[0, 0], [360, 360]] },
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
    endTimeCode: 360,
    rootSpin: false,
    metallic: 0.38,
    roughness: 0.28,
    clearcoat: 0.72,
  });
}

function packageUsdz(doc, outUsdzPath) {
  const usdaText = typeof doc === "string" ? doc : doc.usda;
  const paletteStops = typeof doc === "string" ? null : doc.paletteStops;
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
  };

  const keys = demo === "all" ? Object.keys(catalog) : [demo];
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

main();
