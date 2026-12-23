#!/usr/bin/env node
// Lagopus 6DoF Animated USDZ Sculpture Exporter for Apple Vision Pro (Quick Look / Files / Safari / RealityKit)
// Generates procedural 3D mathematical/kinetic sculptures as valid USDA (PBR metallic/clearcoat + vertex colors
// + smooth 360° turntable animation) and packages them with Apple's native /usr/bin/usdzip into .usdz!
//
// Usage:
//   node scripts/export-usdz.mjs [--demo all|lorenz|hopf|orrery] [--out ./exports/usdz]

import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "..");

function vecSub(a, b) { return [a[0] - b[0], a[1] - b[1], a[2] - b[2]]; }
function vecAdd(a, b) { return [a[0] + b[0], a[1] + b[1], a[2] + b[2]]; }
function vecScale(a, s) { return [a[0] * s, a[1] * s, a[2] * s]; }
function vecCross(a, b) {
  return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
}
function vecNorm(a) {
  const l = Math.hypot(a[0], a[1], a[2]) || 1;
  return [a[0] / l, a[1] / l, a[2] / l];
}

function hslToRgb(h, s, l) {
  const c = (1 - Math.abs(2 * l - 1)) * s;
  const hp = ((h % 1) + 1) % 1 * 6;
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

// Append a smooth closed or open 3D tube around a polyline into a mesh builder
function addTube(mesh, points, radius, radialSegs = 8, closed = false, colorFn = null) {
  const n = points.length;
  if (n < 2) return;
  const baseIdx = mesh.points.length;

  for (let i = 0; i < n; i++) {
    const prev = points[i > 0 ? i - 1 : closed ? n - 1 : 0];
    const next = points[i < n - 1 ? i + 1 : closed ? 0 : n - 1];
    const tang = vecNorm(vecSub(next, prev));
    const refUp = Math.abs(tang[1]) > 0.92 ? [1, 0, 0] : [0, 1, 0];
    const side = vecNorm(vecCross(tang, refUp));
    const binorm = vecNorm(vecCross(side, tang));
    const col = colorFn ? colorFn(i / Math.max(1, n - 1), points[i]) : [0.7, 0.85, 1.0];

    for (let j = 0; j < radialSegs; j++) {
      const a = (j / radialSegs) * Math.PI * 2;
      const ca = Math.cos(a);
      const sa = Math.sin(a);
      const off = vecAdd(vecScale(side, ca * radius), vecScale(binorm, sa * radius));
      mesh.points.push(vecAdd(points[i], off));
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

// Append a UV sphere into a mesh builder
function addSphere(mesh, center, radius, latSegs = 14, lonSegs = 20, color = [0.95, 0.8, 0.4]) {
  const baseIdx = mesh.points.length;
  for (let y = 0; y <= latSegs; y++) {
    const v = y / latSegs;
    const phi = v * Math.PI;
    const sp = Math.sin(phi);
    const cp = Math.cos(phi);
    for (let x = 0; x <= lonSegs; x++) {
      const u = x / lonSegs;
      const theta = u * Math.PI * 2;
      mesh.points.push([
        center[0] + radius * sp * Math.cos(theta),
        center[1] + radius * cp,
        center[2] + radius * sp * Math.sin(theta),
      ]);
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

function formatVec3Array(arr) {
  return "[" + arr.map((v) => `(${v[0].toFixed(4)}, ${v[1].toFixed(4)}, ${v[2].toFixed(4)})`).join(", ") + "]";
}

function buildUsdaDocument(name, meshes, { metallic = 0.65, roughness = 0.22, clearcoat = 0.6 } = {}) {
  const meshBlocks = meshes.map((m) => {
    const rotAnim = m.spinAxis
      ? `
        float xformOp:rotate${m.spinAxis}.timeSamples = {
            0: 0,
            240: ${m.spinDeg ?? 360},
        }
        uniform token[] xformOpOrder = ["xformOp:rotateX", "xformOp:rotateZ", "xformOp:rotate${m.spinAxis}"]
        float xformOp:rotateX = ${m.tiltX ?? 0}
        float xformOp:rotateZ = ${m.tiltZ ?? 0}`
      : "";
    return `
    def Mesh "${m.name}" (
        prepend apiSchemas = ["MaterialBindingAPI"]
    )
    {
        rel material:binding = </Root/Materials/${m.material || "SculptureMat"}>
        int[] faceVertexCounts = [${m.faceCounts.join(", ")}]
        int[] faceVertexIndices = [${m.faceIndices.join(", ")}]
        point3f[] points = ${formatVec3Array(m.points)}
        color3f[] primvars:displayColor = ${formatVec3Array(m.colors)} (
            interpolation = "vertex"
        )
        uniform token subdivisionScheme = "none"${rotAnim}
    }`;
  });

  return `#usda 1.0
(
    defaultPrim = "Root"
    endTimeCode = 240
    metersPerUnit = 1.0
    startTimeCode = 0
    timeCodesPerSecond = 60
    upAxis = "Y"
)

def Xform "Root"
{
    float xformOp:rotateY.timeSamples = {
        0: 0,
        240: 360,
    }
    uniform token[] xformOpOrder = ["xformOp:rotateY"]

    def Scope "Materials"
    {
        def Material "SculptureMat"
        {
            token outputs:surface.connect = </Root/Materials/SculptureMat/PreviewSurface.outputs:surface>

            def Shader "PreviewSurface"
            {
                uniform token info:id = "UsdPreviewSurface"
                float inputs:clearcoat = ${clearcoat}
                float inputs:clearcoatRoughness = 0.12
                color3f inputs:diffuseColor.connect = </Root/Materials/SculptureMat/ColorReader.outputs:result>
                float inputs:metallic = ${metallic}
                float inputs:roughness = ${roughness}
                token outputs:surface
            }

            def Shader "ColorReader"
            {
                uniform token info:id = "UsdPrimvarReader_float3"
                token inputs:varname = "displayColor"
                float3 outputs:result
            }
        }
    }
${meshBlocks.join("\n")}
}
`;
}

// 1. Lorenz Attractor 6DoF Multi-Strand Ribbon Sculpture (0.8m tabletop hologram)
function generateLorenzUsdz() {
  const mesh = { name: "LorenzRibbons", points: [], colors: [], faceCounts: [], faceIndices: [] };
  const sigma = 10, rho = 28, beta = 8 / 3;
  const strands = [
    [0.1, 0.0, 0.0, 0.56],
    [-0.15, 0.2, 0.0, 0.10],
    [0.25, -0.1, 0.0, 0.78],
  ];
  for (const [x0, y0, z0, hueBase] of strands) {
    let x = x0, y = y0, z = z0;
    const pts = [];
    // Warm up onto attractor
    for (let i = 0; i < 400; i++) {
      const dx = sigma * (y - x);
      const dy = x * (rho - z) - y;
      const dz = x * y - beta * z;
      x += dx * 0.006; y += dy * 0.006; z += dz * 0.006;
    }
    for (let i = 0; i < 950; i++) {
      const dx = sigma * (y - x);
      const dy = x * (rho - z) - y;
      const dz = x * y - beta * z;
      x += dx * 0.0065; y += dy * 0.0065; z += dz * 0.0065;
      pts.push([x * 0.018, (z - 25) * 0.018, y * 0.018]);
    }
    addTube(mesh, pts, 0.0085, 7, false, (t) => hslToRgb(hueBase + t * 0.18, 0.85, 0.58));
  }
  return buildUsdaDocument("LorenzAttractor", [mesh], { metallic: 0.72, roughness: 0.20, clearcoat: 0.8 });
}

// 2. 4D Hopf Fibration Stereographic Nested Torus Fibers (0.8m 6DoF sculpture)
function generateHopfUsdz() {
  const mesh = { name: "HopfFibers", points: [], colors: [], faceCounts: [], faceIndices: [] };
  const etaLevels = [0.45, 0.78, 1.12];
  for (let l = 0; l < etaLevels.length; l++) {
    const eta = etaLevels[l];
    const numFibers = 14 + l * 6;
    for (let f = 0; f < numFibers; f++) {
      const phi = (f / numFibers) * Math.PI * 2;
      const pts = [];
      const steps = 48;
      for (let s = 0; s < steps; s++) {
        const xi = (s / steps) * Math.PI * 2;
        const x1 = Math.cos(xi + phi) * Math.sin(eta);
        const x2 = Math.sin(xi + phi) * Math.sin(eta);
        const x3 = Math.cos(xi - phi) * Math.cos(eta);
        const x4 = Math.sin(xi - phi) * Math.cos(eta);
        const denom = Math.max(0.22, 1.0 - x4);
        const sc = 0.16;
        pts.push([(x1 / denom) * sc, (x3 / denom) * sc, (x2 / denom) * sc]);
      }
      const hue = (l * 0.26 + f / numFibers * 0.65) % 1.0;
      addTube(mesh, pts, 0.0075, 6, true, () => hslToRgb(hue, 0.88, 0.56));
    }
  }
  return buildUsdaDocument("HopfFibration", [mesh], { metallic: 0.78, roughness: 0.16, clearcoat: 0.85 });
}

// 3. Renaissance Kinetic Brass Celestial Orrery (animated counter-rotating rings + crystal planets)
function generateOrreryUsdz() {
  const meshes = [];
  const core = { name: "SolarCore", points: [], colors: [], faceCounts: [], faceIndices: [] };
  addSphere(core, [0, 0, 0], 0.095, 16, 24, [1.0, 0.78, 0.28]);
  meshes.push(core);

  const ringSpecs = [
    { name: "InnerRing", r: 0.22, tube: 0.009, tiltX: 24, tiltZ: 12, spinAxis: "Y", spinDeg: 720, planetCol: [0.22, 0.78, 1.0] },
    { name: "MidRing", r: 0.34, tube: 0.011, tiltX: -32, tiltZ: 28, spinAxis: "Y", spinDeg: -360, planetCol: [0.88, 0.42, 0.96] },
    { name: "OuterRing", r: 0.46, tube: 0.013, tiltX: 18, tiltZ: -38, spinAxis: "Y", spinDeg: 360, planetCol: [0.32, 0.96, 0.74] },
  ];
  for (const spec of ringSpecs) {
    const m = {
      name: spec.name,
      points: [],
      colors: [],
      faceCounts: [],
      faceIndices: [],
      tiltX: spec.tiltX,
      tiltZ: spec.tiltZ,
      spinAxis: spec.spinAxis,
      spinDeg: spec.spinDeg,
    };
    const pts = [];
    for (let i = 0; i < 72; i++) {
      const a = (i / 72) * Math.PI * 2;
      pts.push([Math.cos(a) * spec.r, 0, Math.sin(a) * spec.r]);
    }
    addTube(m, pts, spec.tube, 8, true, (t) => [0.88 + 0.08 * Math.sin(t * 24), 0.68, 0.28]);
    addSphere(m, [spec.r, 0, 0], spec.tube * 3.4, 12, 18, spec.planetCol);
    meshes.push(m);
  }
  return buildUsdaDocument("CelestialOrrery", meshes, { metallic: 0.85, roughness: 0.18, clearcoat: 0.9 });
}

function packageUsdz(usdaText, outUsdzPath) {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "lagopus-usdz-"));
  try {
    const usdaPath = path.join(tmpDir, "scene.usda");
    fs.writeFileSync(usdaPath, usdaText, "utf8");
    if (fs.existsSync(outUsdzPath)) fs.unlinkSync(outUsdzPath);
    const res = spawnSync("/usr/bin/usdzip", [outUsdzPath, usdaPath], { stdio: "inherit" });
    if (res.status !== 0) {
      throw new Error(`usdzip failed with exit code ${res.status}`);
    }
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
}

function main() {
  const args = process.argv.slice(2);
  let demo = "all";
  let outDir = path.join(repoRoot, "exports", "usdz");
  for (let i = 0; i < args.length; i++) {
    if (args[i] === "--demo" && args[i + 1]) demo = args[++i].toLowerCase();
    else if (args[i] === "--out" && args[i + 1]) outDir = path.resolve(args[++i]);
  }
  fs.mkdirSync(outDir, { recursive: true });

  const catalog = {
    lorenz: { file: "lorenz-attractor-6dof.usdz", fn: generateLorenzUsdz },
    hopf: { file: "hopf-fibration-6dof.usdz", fn: generateHopfUsdz },
    orrery: { file: "celestial-orrery-6dof.usdz", fn: generateOrreryUsdz },
  };
  const keys = demo === "all" ? Object.keys(catalog) : [demo];
  for (const k of keys) {
    const entry = catalog[k];
    if (!entry) throw new Error(`Unknown USDZ demo "${k}". Valid: lorenz, hopf, orrery, all`);
    const outPath = path.join(outDir, entry.file);
    const usda = entry.fn();
    packageUsdz(usda, outPath);
    const kb = (fs.statSync(outPath).size / 1024).toFixed(1);
    console.log(`✓ Exported Vision Pro 6DoF USDZ (${kb} KB): ${outPath}`);
  }
}

main();
