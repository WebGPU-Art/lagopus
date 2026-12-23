#!/usr/bin/env node
// Lagopus 3D Gaussian Splatting (.ply) Exporter for Apple Vision Pro 6DoF Splat Players
// (Compatible with MetalSplatter, Spatial Film, Splat Studio, RealityKit, SuperSplat, Luma)
// Generates standard binary little-endian 3DGS PLY files (x,y,z, nx,ny,nz, f_dc_0..2, opacity, scale_0..2, rot_0..3).
//
// Usage:
//   node scripts/export-gaussian-splat.mjs [--demo all|quantum|nebula|aurora] [--out ./exports/gaussian-splats]

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "..");

const SH_C0 = 0.28209479177387814;

function mulberry32(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function logit(p) {
  const c = Math.max(0.002, Math.min(0.998, p));
  return Math.log(c / (1 - c));
}

function writeGaussianPly(splats, outPath) {
  const count = splats.length;
  const header = [
    "ply",
    "format binary_little_endian 1.0",
    `element vertex ${count}`,
    "property float x",
    "property float y",
    "property float z",
    "property float nx",
    "property float ny",
    "property float nz",
    "property float f_dc_0",
    "property float f_dc_1",
    "property float f_dc_2",
    "property float opacity",
    "property float scale_0",
    "property float scale_1",
    "property float scale_2",
    "property float rot_0",
    "property float rot_1",
    "property float rot_2",
    "property float rot_3",
    "end_header\n",
  ].join("\n");

  const headerBuf = Buffer.from(header, "ascii");
  const floatsPerVertex = 17;
  const bodyBuf = Buffer.allocUnsafe(count * floatsPerVertex * 4);
  const f32 = new Float32Array(bodyBuf.buffer, bodyBuf.byteOffset, count * floatsPerVertex);

  for (let i = 0; i < count; i++) {
    const s = splats[i];
    const o = i * floatsPerVertex;
    f32[o + 0] = s.pos[0];
    f32[o + 1] = s.pos[1];
    f32[o + 2] = s.pos[2];
    f32[o + 3] = 0;
    f32[o + 4] = 0;
    f32[o + 5] = 0;
    // Standard 3DGS DC Spherical Harmonics coefficient: (rgb - 0.5) / SH_C0
    f32[o + 6] = (s.rgb[0] - 0.5) / SH_C0;
    f32[o + 7] = (s.rgb[1] - 0.5) / SH_C0;
    f32[o + 8] = (s.rgb[2] - 0.5) / SH_C0;
    f32[o + 9] = logit(s.alpha);
    f32[o + 10] = Math.log(Math.max(1e-4, s.scale[0]));
    f32[o + 11] = Math.log(Math.max(1e-4, s.scale[1]));
    f32[o + 12] = Math.log(Math.max(1e-4, s.scale[2]));
    const q = s.rot || [1, 0, 0, 0];
    const ql = Math.hypot(q[0], q[1], q[2], q[3]) || 1;
    f32[o + 13] = q[0] / ql;
    f32[o + 14] = q[1] / ql;
    f32[o + 15] = q[2] / ql;
    f32[o + 16] = q[3] / ql;
  }

  fs.writeFileSync(outPath, Buffer.concat([headerBuf, bodyBuf]));
}

// 1. Hydrogenic Quantum Orbital 3d_z2 + 4f Electron Probability Cloud (48,000 6DoF splats)
function generateQuantumSplats() {
  const rand = mulberry32(42001);
  const splats = [];
  const target = 48000;
  while (splats.length < target) {
    // Rejection-sample |psi_3d_z2|^2 in [-2.6, 2.6]^3
    const x = (rand() * 2 - 1) * 2.4;
    const y = (rand() * 2 - 1) * 2.4;
    const z = (rand() * 2 - 1) * 2.4;
    const r = Math.hypot(x, y, z) + 1e-4;
    const cosT = y / r;
    const ang = 3 * cosT * cosT - 1; // 3d_z2 dumbbell + equatorial torus
    const radial = r * r * Math.exp(-r * 1.45);
    const prob = Math.min(1.0, radial * radial * ang * ang * 22.0);
    if (rand() < prob) {
      const lobe = ang >= 0;
      const rgb = lobe
        ? [0.16 + 0.35 * prob, 0.82 + 0.16 * prob, 1.0]
        : [0.96, 0.34 + 0.35 * prob, 0.84];
      const sc = 0.014 + rand() * 0.022;
      splats.push({
        pos: [x * 0.65, y * 0.65, z * 0.65],
        rgb,
        alpha: 0.32 + prob * 0.55,
        scale: [sc, sc, sc],
      });
    }
  }
  return splats;
}

// 2. Volumetric Cosmic Spiral Nebula (60,000 anisotropic gas & star splats)
function generateNebulaSplats() {
  const rand = mulberry32(88002);
  const splats = [];
  const count = 60000;
  for (let i = 0; i < count; i++) {
    const arm = i % 3;
    const u = Math.pow(rand(), 0.72);
    const r = 0.12 + u * 2.6;
    const theta = arm * ((Math.PI * 2) / 3) + r * 2.15 + (rand() - 0.5) * (0.55 + u * 0.45);
    const y = (rand() - 0.5) * (0.42 * Math.exp(-r * 0.45) + 0.14);
    const x = Math.cos(theta) * r;
    const z = Math.sin(theta) * r;

    const isStar = rand() > 0.92;
    const t = Math.min(1, r / 2.6);
    const rgb = isStar
      ? [1.0, 0.94, 0.82]
      : [
          0.95 * (1 - t) + 0.14 * t,
          0.38 * (1 - t) + 0.74 * t,
          0.32 * (1 - t) + 0.98 * t,
        ];
    const baseSc = isStar ? 0.008 + rand() * 0.01 : 0.026 + rand() * 0.048;
    const stretch = isStar ? 1.0 : 2.2;
    const halfA = -theta * 0.5;
    splats.push({
      pos: [x, y, z],
      rgb,
      alpha: isStar ? 0.92 : 0.18 + rand() * 0.28,
      scale: [baseSc * stretch, baseSc * 0.65, baseSc],
      rot: [Math.cos(halfA), 0, Math.sin(halfA), 0],
    });
  }
  return splats;
}

// 3. 3D Curl-Noise Fluid Aurora Curtain (50,000 elongated glowing ribbon splats)
function generateAuroraSplats() {
  const rand = mulberry32(99003);
  const splats = [];
  const ribbons = 8;
  const perRibbon = 6250;
  for (let rb = 0; rb < ribbons; rb++) {
    const zBase = (rb / (ribbons - 1) - 0.5) * 2.4;
    for (let i = 0; i < perRibbon; i++) {
      const u = rand() * 2 - 1; // [-1, 1] along curtain width
      const h = rand(); // [0, 1] curtain height
      const wave = Math.sin(u * 4.2 + rb * 1.1) * 0.42 + Math.cos(u * 7.5 - rb * 0.8) * 0.16;
      const x = u * 2.4;
      const z = zBase + wave + (rand() - 0.5) * 0.08;
      const y = -0.65 + h * 1.75 + Math.sin(u * 3.0 + rb) * 0.15;

      // Emerald base -> electric cyan mid -> violet crown
      let rgb;
      if (h < 0.5) {
        const k = h * 2;
        rgb = [0.10 * (1 - k) + 0.12 * k, 0.96 * (1 - k) + 0.84 * k, 0.48 * (1 - k) + 1.0 * k];
      } else {
        const k = (h - 0.5) * 2;
        rgb = [0.12 * (1 - k) + 0.78 * k, 0.84 * (1 - k) + 0.24 * k, 1.0 * (1 - k) + 0.96 * k];
      }
      const w = 0.012 + rand() * 0.014;
      splats.push({
        pos: [x, y, z],
        rgb,
        alpha: 0.22 + (1 - Math.abs(h - 0.35)) * 0.42,
        scale: [w, w * 3.8, w], // vertically elongated aurora rays!
      });
    }
  }
  return splats;
}

function main() {
  const args = process.argv.slice(2);
  let demo = "all";
  let outDir = path.join(repoRoot, "exports", "gaussian-splats");
  for (let i = 0; i < args.length; i++) {
    if (args[i] === "--demo" && args[i + 1]) demo = args[++i].toLowerCase();
    else if (args[i] === "--out" && args[i + 1]) outDir = path.resolve(args[++i]);
  }
  fs.mkdirSync(outDir, { recursive: true });

  const catalog = {
    quantum: { file: "quantum-orbital-3dgs.ply", fn: generateQuantumSplats },
    nebula: { file: "nebula-spiral-3dgs.ply", fn: generateNebulaSplats },
    aurora: { file: "curl-aurora-3dgs.ply", fn: generateAuroraSplats },
  };
  const keys = demo === "all" ? Object.keys(catalog) : [demo];
  for (const k of keys) {
    const entry = catalog[k];
    if (!entry) throw new Error(`Unknown Gaussian Splat demo "${k}". Valid: quantum, nebula, aurora, all`);
    const outPath = path.join(outDir, entry.file);
    const splats = entry.fn();
    writeGaussianPly(splats, outPath);
    const mb = (fs.statSync(outPath).size / (1024 * 1024)).toFixed(2);
    console.log(`✓ Exported Vision Pro 6DoF 3DGS PLY (${splats.length} splats, ${mb} MB): ${outPath}`);
  }
}

main();
