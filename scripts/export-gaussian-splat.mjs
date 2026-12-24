#!/usr/bin/env node
// Lagopus High-Density 3D Gaussian Splatting (.ply) Exporter for Apple Vision Pro & WebXR 6DoF Viewers
// (Compatible with MetalSplatter, SuperSplat, Luma Web Viewer, Splat Studio, antimatter15/splat)
// Generates standard binary little-endian 3DGS PLY files (x,y,z, nx,ny,nz, f_dc_0..2, opacity, scale_0..2, rot_0..3)
// using tangent-aligned filament splats and normal-aligned SuGaR-style surface disc splats (105K - 150K splats/scene).
//
// Usage:
//   node scripts/export-gaussian-splat.mjs [--demo all|<name>] [--out ./exports/gaussian-splats]

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { mandelbulbField, quaternionJuliaField } from "./usdz-isosurface.mjs";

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

function vecNorm(v) {
  const l = Math.hypot(v[0], v[1], v[2]) || 1;
  return [v[0] / l, v[1] / l, v[2] / l];
}

// Quaternion [w, x, y, z] rotating local +Z [0,0,1] onto unit vector n
function quatFromZToNormal(n) {
  const [nx, ny, nz] = vecNorm(n);
  if (nz < -0.9999) return [0, 1, 0, 0];
  const w = 1 + nz;
  const x = -ny;
  const y = nx;
  const z = 0;
  const l = Math.hypot(w, x, y, z) || 1;
  return [w / l, x / l, y / l, z / l];
}

// Quaternion [w, x, y, z] rotating local +Y [0,1,0] onto unit tangent vector t
function quatFromYToTangent(t) {
  const [tx, ty, tz] = vecNorm(t);
  if (ty < -0.9999) return [0, 0, 0, 1];
  const w = 1 + ty;
  const x = tz;
  const y = 0;
  const z = -tx;
  const l = Math.hypot(w, x, y, z) || 1;
  return [w / l, x / l, y / l, z / l];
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
    const n = s.nrm || [0, 0, 0];
    f32[o + 3] = n[0];
    f32[o + 4] = n[1];
    f32[o + 5] = n[2];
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

// ============================================================================
// 1. Upgraded Hydrogenic Quantum Orbital Hybrid (3d_z2 + 4f_xyz + Gold Nodal Rings, 105K splats)
// ============================================================================
function generateQuantumSplats() {
  const rand = mulberry32(42001);
  const splats = [];
  // Part A: 55K 4f_xyz 8-lobe jewel probability cloud
  while (splats.length < 55000) {
    const x = (rand() * 2 - 1) * 2.6;
    const y = (rand() * 2 - 1) * 2.6;
    const z = (rand() * 2 - 1) * 2.6;
    const r = Math.hypot(x, y, z) + 1e-4;
    const ang = (x * y * z) / (r * r * r);
    const radial = r * r * r * Math.exp(-r * 1.55);
    const prob = Math.min(1.0, radial * radial * ang * ang * 260.0);
    if (rand() < prob) {
      const signPos = x * y * z >= 0;
      const rgb = signPos
        ? [0.12 + 0.35 * prob, 0.78 + 0.20 * prob, 1.0]
        : [0.96, 0.26 + 0.42 * prob, 0.76];
      const sc = 0.013 + rand() * 0.018;
      splats.push({
        pos: [x * 0.62, y * 0.62, z * 0.62],
        rgb,
        alpha: 0.26 + prob * 0.56,
        scale: [sc, sc, sc],
      });
    }
  }
  // Part B: 42K inner 3d_z2 dumbbell + equatorial torus
  while (splats.length < 97000) {
    const x = (rand() * 2 - 1) * 1.8;
    const y = (rand() * 2 - 1) * 1.8;
    const z = (rand() * 2 - 1) * 1.8;
    const r = Math.hypot(x, y, z) + 1e-4;
    const cosT = y / r;
    const ang = 3 * cosT * cosT - 1;
    const radial = r * r * Math.exp(-r * 1.75);
    const prob = Math.min(1.0, radial * radial * ang * ang * 30.0);
    if (rand() < prob) {
      const rgb = ang >= 0 ? [1.0, 0.80, 0.28] : [0.22, 0.96, 0.74];
      const sc = 0.010 + rand() * 0.015;
      splats.push({
        pos: [x * 0.55, y * 0.55, z * 0.55],
        rgb,
        alpha: 0.30 + prob * 0.58,
        scale: [sc, sc, sc],
      });
    }
  }
  // Part C: 8K sharp golden quantum nodal rings & blazing atomic nucleus
  for (let i = 0; i < 8000; i++) {
    if (i < 1000) {
      const a = rand() * Math.PI * 2, cz = rand() * 2 - 1, sr = Math.sqrt(1 - cz * cz);
      const r = Math.pow(rand(), 0.5) * 0.06;
      splats.push({
        pos: [Math.cos(a) * sr * r, cz * r, Math.sin(a) * sr * r],
        rgb: [1.0, 0.95, 0.75],
        alpha: 0.92,
        scale: [0.008, 0.008, 0.008],
      });
    } else {
      const ringIdx = i % 3;
      const a = rand() * Math.PI * 2;
      const rad = 0.62 + ringIdx * 0.34;
      const tilt = ringIdx * 0.58;
      const x = Math.cos(a) * rad;
      const z0 = Math.sin(a) * rad;
      const y = z0 * Math.sin(tilt) + (rand() - 0.5) * 0.012;
      const z = z0 * Math.cos(tilt) + (rand() - 0.5) * 0.012;
      const tang = [-Math.sin(a), Math.cos(a) * Math.sin(tilt), Math.cos(a) * Math.cos(tilt)];
      splats.push({
        pos: [x, y, z],
        rgb: [1.0, 0.84, 0.36],
        alpha: 0.72,
        scale: [0.005, 0.022, 0.005],
        rot: quatFromYToTangent(tang),
      });
    }
  }
  return splats;
}

// ============================================================================
// 2. Upgraded Grand-Design Barred Spiral Galaxy + Relativistic Polar Jets (130K splats)
// ============================================================================
function generateNebulaSplats() {
  const rand = mulberry32(88002);
  const splats = [];
  // 105K 4-arm spiral disk + H-alpha star-forming pink knots + warm golden galactic bar
  for (let i = 0; i < 105000; i++) {
    const arm = i % 4;
    const u = Math.pow(rand(), 0.70);
    const r = 0.06 + u * 2.55;
    const spiralTight = 2.35;
    const spread = (0.34 + u * 0.38) * (rand() + rand() - 1);
    const theta = arm * (Math.PI * 0.5) + Math.log(1 + r * 2.4) * spiralTight + spread;
    const y = (rand() + rand() - 1) * (0.28 * Math.exp(-r * 0.85) + 0.055);
    const x = Math.cos(theta) * r;
    const z = Math.sin(theta) * r;

    const isStar = rand() > 0.88;
    const isHAlpha = !isStar && rand() > 0.78 && r > 0.45 && Math.abs(spread) < 0.16;
    const t = Math.min(1, r / 2.5);
    let rgb;
    if (isStar) {
      rgb = rand() > 0.4 ? [1.0, 0.96, 0.86] : [0.68, 0.88, 1.0];
    } else if (isHAlpha) {
      rgb = [0.98, 0.24, 0.58];
    } else {
      rgb = [
        0.98 * (1 - t) + 0.12 * t,
        0.64 * (1 - t) + 0.68 * t,
        0.24 * (1 - t) + 0.98 * t,
      ];
    }
    const sc = isStar ? 0.006 + rand() * 0.008 : isHAlpha ? 0.018 + rand() * 0.022 : 0.022 + rand() * 0.042;
    const tang = [-Math.sin(theta), 0, Math.cos(theta)];
    splats.push({
      pos: [x, y, z],
      rgb,
      alpha: isStar ? 0.94 : isHAlpha ? 0.48 : 0.18 + rand() * 0.24,
      scale: isStar ? [sc, sc, sc] : [sc * 0.7, sc * 2.3, sc * 0.55],
      rot: quatFromYToTangent(tang),
    });
  }
  // 25K Glowing galactic bulge + twin relativistic bipolar plasma jets!
  for (let i = 0; i < 25000; i++) {
    if (i < 13000) {
      // Golden ellipsoidal bar/bulge
      const a = rand() * Math.PI * 2, cz = rand() * 2 - 1, sr = Math.sqrt(1 - cz * cz);
      const r = Math.pow(rand(), 0.65) * 0.52;
      splats.push({
        pos: [Math.cos(a) * sr * r * 1.35, cz * r * 0.52, Math.sin(a) * sr * r * 0.78],
        rgb: [1.0, 0.82, 0.44],
        alpha: 0.28 + (1 - r / 0.52) * 0.45,
        scale: [0.022, 0.016, 0.022],
      });
    } else {
      // Bipolar helical plasma jets along ±Y
      const sgn = i % 2 === 0 ? 1 : -1;
      const h = Math.pow(rand(), 0.8) * 1.85;
      const coneR = 0.025 + h * 0.095;
      const a = h * 7.5 + (i % 3) * ((Math.PI * 2) / 3) + (rand() - 0.5) * 0.5;
      const rr = Math.pow(rand(), 0.5) * coneR;
      splats.push({
        pos: [Math.cos(a) * rr, sgn * (0.04 + h), Math.sin(a) * rr],
        rgb: [0.32, 0.86, 1.0],
        alpha: 0.22 + (1 - h / 1.85) * 0.48,
        scale: [0.010, 0.048, 0.010],
      });
    }
  }
  return splats;
}

// ============================================================================
// 3. Upgraded Multi-Curtain Polar Aurora Borealis Crown + Starfield (110K splats)
// ============================================================================
function generateAuroraSplats() {
  const rand = mulberry32(99003);
  const splats = [];
  const curtains = 10;
  const perCurtain = 10200;
  for (let cb = 0; cb < curtains; cb++) {
    const baseR = 0.75 + (cb / (curtains - 1)) * 1.45;
    const phase = cb * 1.15;
    for (let i = 0; i < perCurtain; i++) {
      const s = rand() * Math.PI * 2;
      const h = Math.pow(rand(), 0.85);
      const fold =
        Math.sin(s * 5 + phase) * 0.24 +
        Math.cos(s * 9 - phase * 1.3) * 0.11 +
        Math.sin(s * 15 + h * 2.2) * 0.05;
      const r = baseR + fold + (rand() - 0.5) * 0.045;
      const x = Math.cos(s) * r;
      const z = Math.sin(s) * r;
      const y = -0.55 + h * 1.65 + Math.sin(s * 4 + cb) * 0.14;

      // Authentic oxygen/nitrogen aurora altitude spectrum: crimson lower fringe -> bright emerald -> cyan -> royal violet crown
      let rgb;
      if (h < 0.12) {
        const k = h / 0.12;
        rgb = [0.95 * (1 - k) + 0.12 * k, 0.22 * (1 - k) + 0.98 * k, 0.48];
      } else if (h < 0.58) {
        const k = (h - 0.12) / 0.46;
        rgb = [0.10, 0.98 * (1 - k) + 0.82 * k, 0.46 * (1 - k) + 0.98 * k];
      } else {
        const k = (h - 0.58) / 0.42;
        rgb = [0.14 * (1 - k) + 0.76 * k, 0.82 * (1 - k) + 0.22 * k, 0.98];
      }
      const w = 0.009 + rand() * 0.011;
      // Magnetic field lines converge slightly toward zenith
      const tiltDir = [-x * 0.18, 1.0, -z * 0.18];
      splats.push({
        pos: [x, y, z],
        rgb,
        alpha: (0.18 + Math.sin(Math.PI * Math.min(1, h * 1.15)) * 0.42) * (0.7 + 0.3 * Math.sin(s * 12 + cb)),
        scale: [w, w * 4.6, w],
        rot: quatFromYToTangent(tiltDir),
      });
    }
  }
  // 8K High-altitude crisp polar stars
  for (let i = 0; i < 8000; i++) {
    const a = rand() * Math.PI * 2, cz = rand() * 2 - 1, sr = Math.sqrt(1 - cz * cz);
    const r = 2.4 + rand() * 0.5;
    const sc = 0.006 + rand() * 0.007;
    splats.push({
      pos: [Math.cos(a) * sr * r, Math.abs(cz) * r * 0.85 - 0.3, Math.sin(a) * sr * r],
      rgb: rand() > 0.3 ? [0.95, 0.97, 1.0] : [1.0, 0.88, 0.68],
      alpha: 0.88,
      scale: [sc, sc, sc],
    });
  }
  return splats;
}

// ============================================================================
// 4. NEW: Lorenz Chaotic Butterfly Attractor (125K tangent-aligned RK4 ribbon splats)
// ============================================================================
function generateLorenzSplats() {
  const rand = mulberry32(104001);
  const splats = [];
  const sigma = 10, rho = 28, beta = 8 / 3;
  const rk4 = (x, y, z, h) => {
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
  };

  const numTraj = 25;
  const stepsPerTraj = 4800; // 120,000 trajectory splats
  for (let tr = 0; tr < numTraj; tr++) {
    let x = (rand() - 0.5) * 4.0 + 0.2;
    let y = (rand() - 0.5) * 4.0;
    let z = 15 + (rand() - 0.5) * 6.0;
    for (let w = 0; w < 800; w++) [x, y, z] = rk4(x, y, z, 0.005);
    const hueBase = (tr / numTraj) * 0.85;

    for (let s = 0; s < stepsPerTraj; s++) {
      const [nx, ny, nz] = rk4(x, y, z, 0.0038);
      const sc = 0.055;
      const p0 = [x * sc, (z - 25) * sc, y * sc];
      const p1 = [nx * sc, (nz - 25) * sc, ny * sc];
      const tang = [p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]];
      const speed = Math.min(1, Math.hypot(tang[0], tang[1], tang[2]) / 0.014);
      const rgb = hslToRgb((hueBase + speed * 0.22) % 1.0, 0.90, 0.48 + speed * 0.22);
      const jitter = 0.004;
      splats.push({
        pos: [
          p1[0] + (rand() - 0.5) * jitter,
          p1[1] + (rand() - 0.5) * jitter,
          p1[2] + (rand() - 0.5) * jitter,
        ],
        rgb,
        alpha: 0.52 + speed * 0.34,
        scale: [0.0055, 0.024, 0.0055],
        rot: quatFromYToTangent(tang),
      });
      x = nx; y = ny; z = nz;
    }
  }
  // 5K glowing fixed-point wing eye cores
  const foci = [
    [-Math.sqrt(beta * (rho - 1)), -Math.sqrt(beta * (rho - 1)), rho - 1],
    [Math.sqrt(beta * (rho - 1)), Math.sqrt(beta * (rho - 1)), rho - 1],
  ];
  for (let i = 0; i < 5000; i++) {
    const f = foci[i % 2];
    const a = rand() * Math.PI * 2, cz = rand() * 2 - 1, sr = Math.sqrt(1 - cz * cz);
    const r = Math.pow(rand(), 0.6) * 0.14;
    splats.push({
      pos: [f[0] * 0.055 + Math.cos(a) * sr * r, (f[2] - 25) * 0.055 + cz * r, f[1] * 0.055 + Math.sin(a) * sr * r],
      rgb: i % 2 === 0 ? [0.35, 0.95, 1.0] : [1.0, 0.84, 0.36],
      alpha: 0.36 * (1 - r / 0.14),
      scale: [0.016, 0.016, 0.016],
    });
  }
  return splats;
}

// ============================================================================
// 5. NEW: 4D Hopf Fibration Nested Clifford Tori (126K tangent-aligned fiber splats)
// ============================================================================
function generateHopfSplats() {
  const rand = mulberry32(105002);
  const splats = [];
  const shells = [
    { eta: 0.28, fibers: 16, hue: 0.10 },
    { eta: 0.46, fibers: 24, hue: 0.50 },
    { eta: 0.64, fibers: 32, hue: 0.58 },
    { eta: 0.82, fibers: 40, hue: 0.68 },
    { eta: 1.00, fibers: 44, hue: 0.82 },
    { eta: 1.18, fibers: 44, hue: 0.95 },
  ];
  const ptsPerFiber = 610; // 200 * 610 = 122,000 splats

  const projectHopf = (eta, phi, xi) => {
    const x1 = Math.cos(xi + phi) * Math.sin(eta);
    const x2 = Math.sin(xi + phi) * Math.sin(eta);
    const x3 = Math.cos(xi - phi) * Math.cos(eta);
    const x4 = Math.sin(xi - phi) * Math.cos(eta);
    const denom = 0.44 + (1.0 - x4) * 0.72;
    const sc = 0.72;
    return [(x1 / denom) * sc, (x3 / denom) * sc, (x2 / denom) * sc];
  };

  for (const sh of shells) {
    for (let f = 0; f < sh.fibers; f++) {
      // Sweep phi over [0, pi) because projectHopf(eta, phi + pi, xi) == projectHopf(eta, phi, xi + pi)
      const phi = (f / sh.fibers) * Math.PI;
      const hue = (sh.hue + (f / sh.fibers) * 0.12) % 1.0;
      for (let s = 0; s < ptsPerFiber; s++) {
        const xi = (s / ptsPerFiber) * Math.PI * 2 + (rand() - 0.5) * 0.008;
        const p0 = projectHopf(sh.eta, phi, xi);
        const p1 = projectHopf(sh.eta, phi, xi + 0.02);
        const tang = [p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]];
        const rgb = hslToRgb(hue, 0.88, 0.52 + 0.14 * Math.sin(xi * 2));
        splats.push({
          pos: p0,
          rgb,
          alpha: 0.72,
          scale: [0.006, 0.022, 0.006],
          rot: quatFromYToTangent(tang),
        });
      }
    }
  }
  // 4K Golden central Hopf S^1 pole axis
  for (let i = 0; i < 4000; i++) {
    const y = (rand() * 2 - 1) * 1.45;
    splats.push({
      pos: [(rand() - 0.5) * 0.008, y, (rand() - 0.5) * 0.008],
      rgb: [1.0, 0.88, 0.42],
      alpha: 0.85,
      scale: [0.008, 0.028, 0.008],
    });
  }
  return splats;
}

// ============================================================================
// 6. NEW: 3D Power-8 Mandelbulb Fractal (140K normal-aligned SuGaR surface disc splats)
// ============================================================================
function generateMandelbulbSplats() {
  const rand = mulberry32(106003);
  const splats = [];
  // Sphere-march random rays from bounding sphere + multi-angle interior probes to land directly on DE == 0!
  const targetSurface = 128000;
  let attempts = 0;
  while (splats.length < targetSurface && attempts < targetSurface * 8) {
    attempts++;
    const a = rand() * Math.PI * 2;
    const cz = rand() * 2 - 1;
    const sr = Math.sqrt(1 - cz * cz);
    const dir = [Math.cos(a) * sr, cz, Math.sin(a) * sr];
    // Slightly perturb ray target off-origin so crevices and side bulbs get full coverage!
    const tx = (rand() - 0.5) * 0.55;
    const ty = (rand() - 0.5) * 0.55;
    const tz = (rand() - 0.5) * 0.55;
    const ox = dir[0] * 1.45, oy = dir[1] * 1.45, oz = dir[2] * 1.45;
    const rd = vecNorm([tx - ox, ty - oy, tz - oz]);

    let t = 0.1;
    let hit = false;
    let px = 0, py = 0, pz = 0, f = null;
    for (let st = 0; st < 42; st++) {
      px = ox + rd[0] * t;
      py = oy + rd[1] * t;
      pz = oz + rd[2] * t;
      if (px * px + py * py + pz * pz > 2.3) break;
      f = mandelbulbField(px, py, pz, 8, 8);
      if (f.de < 0.0028) {
        hit = true;
        break;
      }
      t += Math.max(0.003, f.de * 0.88);
    }
    if (!hit) continue;

    const eps = 0.0025;
    const gx = mandelbulbField(px + eps, py, pz, 8, 8).de - mandelbulbField(px - eps, py, pz, 8, 8).de;
    const gy = mandelbulbField(px, py + eps, pz, 8, 8).de - mandelbulbField(px, py - eps, pz, 8, 8).de;
    const gz = mandelbulbField(px, py, pz + eps, 8, 8).de - mandelbulbField(px, py, pz - eps, 8, 8).de;
    const nrm = vecNorm([gx, gy, gz]);

    const rLen = Math.hypot(px, py, pz);
    const trap = Math.max(0, Math.min(1, Math.pow(f.trapMin, 0.42)));
    const hue = (0.72 - (1 - trap) * 0.46 + (rLen - 0.85) * 1.35 + 1.0) % 1.0;
    const light = Math.max(0.28, Math.min(0.76, 0.26 + (rLen - 0.55) * 0.58 + (1 - Math.min(1, f.trapPlane * 2.5)) * 0.12));
    const rgb = hslToRgb(hue, 0.88, light);
    const dSc = 0.0075 + rand() * 0.0045;
    splats.push({
      pos: [px * 0.95, py * 0.95, pz * 0.95],
      nrm,
      rgb,
      alpha: 0.88,
      scale: [dSc, dSc, dSc * 0.22], // flat SuGaR surface disc aligned with fractal normal!
      rot: quatFromZToNormal(nrm),
    });
  }
  // 12K Shimmering orbital gold dust halo
  for (let i = 0; i < 12000; i++) {
    const ring = i % 2;
    const a = rand() * Math.PI * 2;
    const r = (ring === 0 ? 1.24 : 1.34) + (rand() - 0.5) * 0.04;
    const tilt = ring === 0 ? 0.45 : -0.52;
    const x = Math.cos(a) * r;
    const z0 = Math.sin(a) * r;
    splats.push({
      pos: [x, z0 * Math.sin(tilt) + (rand() - 0.5) * 0.02, z0 * Math.cos(tilt)],
      rgb: ring === 0 ? [1.0, 0.82, 0.32] : [0.25, 0.92, 1.0],
      alpha: 0.62,
      scale: [0.007, 0.018, 0.007],
    });
  }
  return splats;
}

// ============================================================================
// 7. NEW: 4D Quaternion Julia Set Fractal (135K normal-aligned surface & filament splats)
// ============================================================================
function generateQuaternionJuliaSplats() {
  const rand = mulberry32(107004);
  const splats = [];
  const targetSurface = 125000;
  let attempts = 0;
  while (splats.length < targetSurface && attempts < targetSurface * 10) {
    attempts++;
    const a = rand() * Math.PI * 2;
    const cz = rand() * 2 - 1;
    const sr = Math.sqrt(1 - cz * cz);
    const ox = Math.cos(a) * sr * 1.55;
    const oy = cz * 1.55;
    const oz = Math.sin(a) * sr * 1.55;
    const tx = (rand() - 0.5) * 0.65;
    const ty = (rand() - 0.5) * 0.65;
    const tz = (rand() - 0.5) * 0.65;
    const rd = vecNorm([tx - ox, ty - oy, tz - oz]);

    let t = 0.12;
    let hit = false;
    let px = 0, py = 0, pz = 0, f = null;
    for (let st = 0; st < 46; st++) {
      px = ox + rd[0] * t;
      py = oy + rd[1] * t;
      pz = oz + rd[2] * t;
      if (px * px + py * py + pz * pz > 2.6) break;
      f = quaternionJuliaField(px, py, pz);
      if (f.de < 0.0032) {
        hit = true;
        break;
      }
      t += Math.max(0.003, f.de * 0.86);
    }
    if (!hit) continue;

    const eps = 0.0028;
    const gx = quaternionJuliaField(px + eps, py, pz).de - quaternionJuliaField(px - eps, py, pz).de;
    const gy = quaternionJuliaField(px, py + eps, pz).de - quaternionJuliaField(px, py - eps, pz).de;
    const gz = quaternionJuliaField(px, py, pz + eps).de - quaternionJuliaField(px, py, pz - eps).de;
    const nrm = vecNorm([gx, gy, gz]);

    const rLen = Math.hypot(px, py, pz);
    const trap = Math.max(0, Math.min(1, f.trapMin * 1.05));
    const hue = (0.82 - (1 - trap) * 0.45 + rLen * 0.24 + 1.0) % 1.0;
    const rgb = hslToRgb(hue, 0.88, Math.max(0.28, Math.min(0.74, 0.30 + rLen * 0.32)));
    const dSc = 0.0078 + rand() * 0.0045;
    splats.push({
      pos: [px * 0.90, py * 0.90, pz * 0.90],
      nrm,
      rgb,
      alpha: 0.88,
      scale: [dSc, dSc, dSc * 0.22],
      rot: quatFromZToNormal(nrm),
    });
  }
  // 10K Luminous volumetric quaternion phase aura
  for (let i = 0; i < 10000; i++) {
    const u = i / 10000;
    const a = u * Math.PI * 2 * 11;
    const r = 1.05 + 0.25 * Math.sin(u * Math.PI * 6);
    splats.push({
      pos: [Math.cos(a) * r + (rand() - 0.5) * 0.05, (u * 2 - 1) * 0.85, Math.sin(a) * r + (rand() - 0.5) * 0.05],
      rgb: hslToRgb((0.76 + u * 0.35) % 1, 0.92, 0.65),
      alpha: 0.38,
      scale: [0.012, 0.022, 0.012],
    });
  }
  return splats;
}

// ============================================================================
// 8. NEW: 3D Apollonian / Kleinian Fractal Cathedral Vault (130K surface splats)
// ============================================================================
function generateApollonianCathedralSplats() {
  const rand = mulberry32(108005);
  const splats = [];

  // Pseudo-Kleinian / Apollonian box-sphere inversion SDF
  function apollonianSdf(x, y, z) {
    let px = x, py = y, pz = z;
    let scale = 1.0;
    let trap = 1e6;
    for (let i = 0; i < 7; i++) {
      // Box fold [-1, 1]
      px = 2.0 * Math.max(-1.0, Math.min(1.0, px)) - px;
      py = 2.0 * Math.max(-1.0, Math.min(1.0, py)) - py;
      pz = 2.0 * Math.max(-1.0, Math.min(1.0, pz)) - pz;
      const r2 = px * px + py * py + pz * pz;
      if (r2 < trap) trap = r2;
      const k = Math.max(1.32 / Math.max(r2, 0.12), 1.0);
      px *= k;
      py *= k;
      pz *= k;
      scale *= k;
    }
    const de = (Math.hypot(px, pz) - 0.45) / scale;
    // Carve inside a spherical cathedral dome of radius 1.25
    const dome = Math.hypot(x, y, z) - 1.22;
    return { de: Math.max(de, dome), trap: Math.sqrt(trap) };
  }

  let attempts = 0;
  while (splats.length < 130000 && attempts < 2600000) {
    attempts++;
    let sx = (rand() * 2 - 1) * 1.18;
    let sy = (rand() * 2 - 1) * 1.18;
    let sz = (rand() * 2 - 1) * 1.18;
    if (sx * sx + sy * sy + sz * sz > 1.38) continue;

    // 3 Newton SDF projection steps pull nearby points straight onto the Kleinian cathedral arches!
    const eps = 0.0035;
    let f = apollonianSdf(sx, sy, sz);
    if (Math.abs(f.de) > 0.085) continue;
    let nrm = [0, 1, 0];
    for (let st = 0; st < 3; st++) {
      const gx = apollonianSdf(sx + eps, sy, sz).de - apollonianSdf(sx - eps, sy, sz).de;
      const gy = apollonianSdf(sx, sy + eps, sz).de - apollonianSdf(sx, sy - eps, sz).de;
      const gz = apollonianSdf(sx, sy, sz + eps).de - apollonianSdf(sx, sy, sz - eps).de;
      nrm = vecNorm([gx, gy, gz]);
      const stepD = Math.max(-0.04, Math.min(0.04, f.de));
      sx -= nrm[0] * stepD;
      sy -= nrm[1] * stepD;
      sz -= nrm[2] * stepD;
      f = apollonianSdf(sx, sy, sz);
    }
    if (Math.abs(f.de) > 0.0085 || sx * sx + sy * sy + sz * sz > 1.38) continue;

    const r = Math.hypot(sx, sy, sz);
    const hue = (0.11 + f.trap * 0.48 + r * 0.16) % 1.0; // Cathedral gold -> emerald -> royal sapphire
    const rgb = hslToRgb(hue, 0.86, Math.max(0.30, Math.min(0.76, 0.36 + (1 - r / 1.25) * 0.34)));
    const dSc = 0.0072 + rand() * 0.0045;
    splats.push({
      pos: [sx, sy, sz],
      nrm,
      rgb,
      alpha: 0.86,
      scale: [dSc, dSc, dSc * 0.24],
      rot: quatFromZToNormal(nrm),
    });
  }
  return splats;
}

// ============================================================================
// 9. NEW: 6D String-Theory Calabi-Yau Quintic Manifold (125K surface & Kähler grid splats)
// ============================================================================
function generateCalabiYauSplats() {
  const rand = mulberry32(109006);
  const splats = [];
  const n = 5;
  const alpha = Math.PI * 0.25;
  const cosA = Math.cos(alpha), sinA = Math.sin(alpha);
  const scale = 0.72;

  const cPowFrac = (re, im, p) => {
    const r = Math.pow(Math.hypot(re, im) + 1e-9, p);
    const th = Math.atan2(im, re) * p;
    return [r * Math.cos(th), r * Math.sin(th)];
  };

  const evalCY = (k1, k2, a, b) => {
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
    return [z1Re * scale, (z1Im * cosA + z2Im * sinA) * scale, z2Re * scale];
  };

  const perPatch = 5000; // 25 * 5000 = 125,000 splats
  for (let k1 = 0; k1 < n; k1++) {
    for (let k2 = 0; k2 < n; k2++) {
      for (let i = 0; i < perPatch; i++) {
        const u = rand();
        const v = rand();
        const a = u * (Math.PI * 0.5);
        const b = (v * 2 - 1) * 1.08;
        const p = evalCY(k1, k2, a, b);
        const pa = evalCY(k1, k2, a + 0.01, b);
        const pb = evalCY(k1, k2, a, b + 0.01);
        const da = [pa[0] - p[0], pa[1] - p[1], pa[2] - p[2]];
        const db = [pb[0] - p[0], pb[1] - p[1], pb[2] - p[2]];
        const nrm = vecNorm([
          da[1] * db[2] - da[2] * db[1],
          da[2] * db[0] - da[0] * db[2],
          da[0] * db[1] - da[1] * db[0],
        ]);

        // Highlight Kähler isoparametric grid lines in glowing 24K gold!
        const onGrid = Math.abs((u * 6) % 1 - 0.5) > 0.45 || Math.abs((v * 6) % 1 - 0.5) > 0.45;
        const hue = ((k1 * 0.14 + k2 * 0.19 + u * 0.25) % 1.0);
        const rgb = onGrid ? [1.0, 0.86, 0.36] : hslToRgb(hue, 0.86, 0.54);
        const dSc = onGrid ? 0.0065 : 0.011 + rand() * 0.005;
        splats.push({
          pos: p,
          nrm,
          rgb,
          alpha: onGrid ? 0.92 : 0.72,
          scale: [dSc, dSc, dSc * 0.22],
          rot: quatFromZToNormal(nrm),
        });
      }
    }
  }
  return splats;
}

// ============================================================================
// 10. NEW: 8D E8 Gosset Root System Crystal Lattice (115K anisotropic beam & jewel splats)
// ============================================================================
function generateE8GossetSplats() {
  const rand = mulberry32(110007);
  const splats = [];
  const roots8D = [];
  for (let i = 0; i < 8; i++) {
    for (let j = i + 1; j < 8; j++) {
      for (const si of [-1, 1]) {
        for (const sj of [-1, 1]) {
          const r = [0, 0, 0, 0, 0, 0, 0, 0];
          r[i] = si; r[j] = sj;
          roots8D.push(r);
        }
      }
    }
  }
  for (let mask = 0; mask < 256; mask++) {
    let negs = 0;
    const r = new Array(8);
    for (let b = 0; b < 8; b++) {
      if (mask & (1 << b)) { negs++; r[b] = -0.5; }
      else r[b] = 0.5;
    }
    if (negs % 2 === 0) roots8D.push(r);
  }

  const dot8 = (a, b) => a.reduce((s, v, k) => s + v * b[k], 0);
  const norm8 = (a) => { const l = Math.sqrt(dot8(a, a)) || 1; return a.map((v) => v / l); };
  const e1 = norm8(Array.from({ length: 8 }, (_, k) => Math.cos(((2 * Math.PI) / 15) * (k + 1))));
  const e2r = Array.from({ length: 8 }, (_, k) => Math.sin(((2 * Math.PI) / 15) * (k + 1)));
  const e2 = norm8(e2r.map((v, k) => v - dot8(e2r, e1) * e1[k]));
  const e3r = Array.from({ length: 8 }, (_, k) => Math.cos(((2 * Math.PI) / 15) * (k + 1) * 7 + 0.35));
  const e3 = norm8(e3r.map((v, k) => v - dot8(e3r, e1) * e1[k] - dot8(e3r, e2) * e2[k]));

  const sc = 1.15;
  const pts3 = roots8D.map((r) => [dot8(r, e1) * sc, dot8(r, e3) * sc, dot8(r, e2) * sc]);

  // 36K Glowing gemstone root spheres (150 splats per E8 root!)
  for (let i = 0; i < 240; i++) {
    const c = pts3[i];
    const rad3 = Math.hypot(c[0], c[1], c[2]);
    const hue = (rad3 * 0.65 + (i % 5) * 0.06) % 1.0;
    const baseRgb = hslToRgb(hue, 0.92, 0.62);
    for (let k = 0; k < 150; k++) {
      const a = rand() * Math.PI * 2, cz = rand() * 2 - 1, sr = Math.sqrt(1 - cz * cz);
      const rr = Math.pow(rand(), 0.5) * 0.032;
      splats.push({
        pos: [c[0] + Math.cos(a) * sr * rr, c[1] + cz * rr, c[2] + Math.sin(a) * sr * rr],
        rgb: rr < 0.014 ? [1.0, 0.96, 0.85] : baseRgb,
        alpha: 0.82,
        scale: [0.008, 0.008, 0.008],
      });
    }
  }

  // Collect E8 60-degree edges (r_i . r_j == 1) with compact 3D chord length
  const edges = [];
  for (let i = 0; i < 240; i++) {
    for (let j = i + 1; j < 240; j++) {
      if (Math.abs(dot8(roots8D[i], roots8D[j]) - 1.0) < 1e-4) {
        const d3 = Math.hypot(pts3[i][0] - pts3[j][0], pts3[i][1] - pts3[j][1], pts3[i][2] - pts3[j][2]);
        if (d3 < 0.72) edges.push([pts3[i], pts3[j]]);
      }
    }
  }
  const perEdge = Math.max(12, Math.floor(79000 / Math.max(1, edges.length)));
  for (const [a, b] of edges) {
    const tang = [b[0] - a[0], b[1] - a[1], b[2] - a[2]];
    const rot = quatFromYToTangent(tang);
    const midR = Math.hypot((a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5, (a[2] + b[2]) * 0.5);
    const rgb = hslToRgb((0.55 + midR * 0.38) % 1.0, 0.88, 0.56);
    for (let s = 0; s < perEdge; s++) {
      const t = rand();
      splats.push({
        pos: [a[0] + tang[0] * t, a[1] + tang[1] * t, a[2] + tang[2] * t],
        rgb,
        alpha: 0.42,
        scale: [0.0038, 0.022, 0.0038],
        rot,
      });
    }
  }
  return splats;
}

// ============================================================================
// 11. NEW: Bioluminescent Deep-Sea Jellyfish Bloom (125K translucent bell & tentacle splats)
// ============================================================================
function generateJellyfishSplats() {
  const rand = mulberry32(111008);
  const splats = [];

  function addJellyfish(cx, cy, cz, scale, hueBase, tiltX, sCount) {
    const cosT = Math.cos(tiltX), sinT = Math.sin(tiltX);
    const tiltRot = [Math.cos(tiltX * 0.5), Math.sin(tiltX * 0.5), 0, 0];
    const xform = (x, y, z) => [
      cx + x * scale,
      cy + (y * cosT - z * sinT) * scale,
      cz + (y * sinT + z * cosT) * scale,
    ];

    // Translucent ribbed bell dome (48% of splats)
    const bellN = Math.floor(sCount * 0.48);
    for (let i = 0; i < bellN; i++) {
      const u = Math.pow(rand(), 0.72); // 0 apex -> 1 rim
      const theta = rand() * Math.PI * 2;
      const rib = Math.pow(Math.abs(Math.cos(theta * 8)), 6.0); // 16 glowing radial meridian ribs!
      const scallop = 1.0 + 0.045 * Math.cos(theta * 16) * u * u;
      const r = Math.sin(u * Math.PI * 0.58) * 0.78 * scallop;
      const y = Math.cos(u * Math.PI * 0.58) * 0.56;
      const p = xform(Math.cos(theta) * r, y, Math.sin(theta) * r);
      const n0 = vecNorm([Math.cos(theta) * u, 1.0 - u * 0.6, Math.sin(theta) * u]);
      const nrm = [n0[0], n0[1] * cosT - n0[2] * sinT, n0[1] * sinT + n0[2] * cosT];
      const rgb = rib > 0.45
        ? hslToRgb((hueBase + 0.08) % 1, 0.96, 0.68)
        : hslToRgb((hueBase - u * 0.14 + 1) % 1, 0.88, 0.48 + u * 0.16);
      const sc = (0.010 + rand() * 0.008) * scale;
      splats.push({
        pos: p,
        nrm,
        rgb,
        alpha: rib > 0.45 ? 0.78 : 0.24 + u * 0.28,
        scale: [sc, sc, sc * 0.25],
        rot: quatFromZToNormal(nrm),
      });
    }

    // Frilly ruffled oral arms inside the bell (26% of splats)
    const armN = Math.floor(sCount * 0.26);
    for (let i = 0; i < armN; i++) {
      const armIdx = i % 4;
      const h = rand(); // 0 top -> 1 trailing tip
      const baseA = (armIdx / 4) * Math.PI * 2 + h * 3.6;
      const ruffle = 0.08 + 0.11 * Math.sin(h * 26 + armIdx) * (1 - h * 0.4);
      const x = Math.cos(baseA) * ruffle + (rand() - 0.5) * 0.04;
      const z = Math.sin(baseA) * ruffle + (rand() - 0.5) * 0.04;
      const y = 0.28 - h * 1.45;
      const sc = (0.011 + rand() * 0.010) * scale;
      splats.push({
        pos: xform(x, y, z),
        rgb: hslToRgb((hueBase + 0.16 - h * 0.12) % 1, 0.94, 0.60),
        alpha: 0.36 * (1 - h * 0.45),
        scale: [sc * 0.8, sc * 2.2, sc * 0.8],
        rot: tiltRot,
      });
    }

    // 24 outer bioluminescent trailing filaments (26% of splats)
    const tentN = sCount - bellN - armN;
    const numTents = 24;
    for (let i = 0; i < tentN; i++) {
      const tIdx = i % numTents;
      const h = rand();
      const a = (tIdx / numTents) * Math.PI * 2;
      const rRim = 0.74;
      const swayX = Math.sin(h * 5.2 + tIdx) * 0.14 * h;
      const swayZ = Math.cos(h * 4.6 - tIdx * 0.7) * 0.14 * h;
      const x = Math.cos(a) * (rRim * (1 - h * 0.15)) + swayX;
      const z = Math.sin(a) * (rRim * (1 - h * 0.15)) + swayZ;
      const y = 0.16 - h * 1.85;
      const bead = Math.sin(h * 60) > 0.75;
      const sc = (bead ? 0.009 : 0.005) * scale;
      splats.push({
        pos: xform(x, y, z),
        rgb: bead ? [1.0, 0.92, 0.65] : hslToRgb((hueBase + h * 0.18) % 1, 0.95, 0.62),
        alpha: bead ? 0.88 : 0.48 * (1 - h * 0.5),
        scale: [sc, sc * (bead ? 1.2 : 3.6), sc],
        rot: tiltRot,
      });
    }
  }

  // Hero central monarch jellyfish + 2 smaller companion jellyfish + 10K abyssal plankton sparks!
  addJellyfish(0.0, 0.55, 0.0, 1.0, 0.54, 0.12, 75000);   // Electric Cyan-Magenta Monarch
  addJellyfish(-0.95, 0.25, -0.45, 0.52, 0.84, -0.22, 20000); // Orchid Rose Companion
  addJellyfish(0.88, 0.72, -0.35, 0.46, 0.46, 0.18, 20000);  // Seafoam Emerald Companion

  for (let i = 0; i < 10000; i++) {
    const x = (rand() * 2 - 1) * 1.8;
    const y = (rand() * 2 - 1) * 1.6;
    const z = (rand() * 2 - 1) * 1.8;
    const sc = 0.005 + rand() * 0.008;
    splats.push({
      pos: [x, y, z],
      rgb: hslToRgb(0.45 + rand() * 0.45, 0.92, 0.72),
      alpha: 0.45 + rand() * 0.45,
      scale: [sc, sc, sc],
    });
  }
  return splats;
}

// ============================================================================
// 12. NEW: Luxury Spiral Christmas Plaza Tree (150K volumetric needles, fairy lights, gifts & snow)
// ============================================================================
function generateChristmasTreeSplats() {
  const rand = mulberry32(122509);
  const splats = [];
  const treeH = 2.25;
  const baseY = -1.05;

  // 1. 92K Volumetric Emerald Pine Needles across 14 sculpted branch whorls
  const whorls = 14;
  for (let i = 0; i < 92000; i++) {
    const wIdx = Math.floor(Math.pow(rand(), 0.78) * whorls);
    const frac = wIdx / (whorls - 1);
    const branches = Math.max(6, Math.round(20 - frac * 12));
    const bIdx = i % branches;
    const bAngle = (bIdx / branches) * Math.PI * 2 + wIdx * 0.42;
    const maxR = 0.92 * (1 - frac * 0.88) + 0.05;
    const along = Math.pow(rand(), 0.65); // 0 trunk -> 1 branch tip
    const r = along * maxR;
    const droop = -0.11 * along * along * (1 - frac * 0.5);
    const yWhorl = baseY + 0.14 + frac * (treeH - 0.22);
    const spreadAngle = bAngle + (rand() - 0.5) * (0.28 * (1 - along * 0.35));
    const y = yWhorl + droop + (rand() - 0.5) * 0.045;
    const x = Math.cos(spreadAngle) * r;
    const z = Math.sin(spreadAngle) * r;

    const snowTip = along > 0.86 && rand() > 0.62;
    const rgb = snowTip
      ? [0.85, 0.95, 1.0]
      : [0.04 + along * 0.08, 0.34 + along * 0.32, 0.15 + along * 0.14];
    const dir = [Math.cos(spreadAngle), -0.22, Math.sin(spreadAngle)];
    const sc = 0.007 + rand() * 0.007;
    splats.push({
      pos: [x, y, z],
      rgb,
      alpha: 0.76,
      scale: [sc * 0.55, sc * 2.4, sc * 0.55],
      rot: quatFromYToTangent(dir),
    });
  }

  // 2. 22K Spiraling 24K Gold Garland & Multi-Color Fairy Lights
  const turns = 7.5;
  for (let i = 0; i < 22000; i++) {
    const u = i / 22000;
    const y = baseY + 0.12 + u * (treeH - 0.18);
    const r = 0.94 * (1 - u * 0.89) + 0.04;
    const a = u * Math.PI * 2 * turns;
    const isBulb = i % 18 < 5;
    const jitter = isBulb ? 0.016 : 0.008;
    const x = Math.cos(a) * r + (rand() - 0.5) * jitter;
    const z = Math.sin(a) * r + (rand() - 0.5) * jitter;
    const bulbPalette = [
      [1.0, 0.88, 0.38], // Warm gold
      [1.0, 0.20, 0.28], // Ruby red
      [0.24, 0.94, 1.0], // Ice cyan
      [0.96, 0.38, 0.92], // Magenta
    ];
    const rgb = isBulb ? bulbPalette[Math.floor(i / 18) % 4] : [0.98, 0.78, 0.28];
    const sc = isBulb ? 0.014 : 0.007;
    splats.push({
      pos: [x, y + (rand() - 0.5) * jitter, z],
      rgb,
      alpha: isBulb ? 0.94 : 0.72,
      scale: [sc, sc, sc],
    });
  }

  // 3. 18K Hanging & Under-Tree Bow-Tied Holiday Gift Boxes + Golden Stars!
  const giftThemes = [
    [0.94, 0.14, 0.24], // Ruby
    [0.16, 0.54, 0.98], // Sapphire
    [0.72, 0.24, 0.96], // Amethyst
    [0.10, 0.82, 0.74], // Turquoise
  ];
  const giftSpecs = [];
  // 24 hanging gifts on tree
  for (let g = 0; g < 24; g++) {
    const u = 0.08 + (g / 24) * 0.76;
    const y = baseY + 0.14 + u * (treeH - 0.22);
    const r = 0.89 * (1 - u * 0.87) + 0.04;
    const a = g * 2.39996 + 0.5;
    giftSpecs.push({ c: [Math.cos(a) * r, y - 0.03, Math.sin(a) * r], hs: 0.036 * (1 - u * 0.3), col: giftThemes[g % 4] });
  }
  // 12 larger gifts under the tree
  for (let g = 0; g < 12; g++) {
    const a = (g / 12) * Math.PI * 2;
    const r = 0.42 + (g % 3) * 0.16;
    const hs = 0.062 + (g % 2) * 0.018;
    giftSpecs.push({ c: [Math.cos(a) * r, baseY + hs, Math.sin(a) * r], hs, col: giftThemes[g % 4] });
  }
  const perGift = Math.floor(18000 / giftSpecs.length);
  for (const gs of giftSpecs) {
    for (let k = 0; k < perGift; k++) {
      // Sample surface of cube [-hs, hs]^3
      const face = k % 6;
      let u = rand() * 2 - 1, v = rand() * 2 - 1;
      let lx = 0, ly = 0, lz = 0;
      if (face === 0) { lx = gs.hs; ly = u * gs.hs; lz = v * gs.hs; }
      else if (face === 1) { lx = -gs.hs; ly = u * gs.hs; lz = v * gs.hs; }
      else if (face === 2) { ly = gs.hs; lx = u * gs.hs; lz = v * gs.hs; }
      else if (face === 3) { ly = -gs.hs; lx = u * gs.hs; lz = v * gs.hs; }
      else if (face === 4) { lz = gs.hs; lx = u * gs.hs; ly = v * gs.hs; }
      else { lz = -gs.hs; lx = u * gs.hs; ly = v * gs.hs; }
      const onRibbon = Math.abs(lx) < gs.hs * 0.22 || Math.abs(lz) < gs.hs * 0.22;
      splats.push({
        pos: [gs.c[0] + lx, gs.c[1] + ly, gs.c[2] + lz],
        rgb: onRibbon ? [1.0, 0.84, 0.28] : gs.col,
        alpha: 0.90,
        scale: [0.0065, 0.0065, 0.0065],
      });
    }
  }

  // 4. 8K Blazing 3D 8-Ray Bethlehem Tree Topper Star!
  const topY = baseY + treeH + 0.08;
  for (let i = 0; i < 8000; i++) {
    const ray = i % 8;
    const rayA = (ray / 8) * Math.PI * 2;
    const t = Math.pow(rand(), 0.7) * 0.20;
    const spread = (1 - t / 0.20) * 0.032;
    const x = Math.cos(rayA) * t + (rand() - 0.5) * spread;
    const y = topY + Math.sin(rayA) * t + (rand() - 0.5) * spread;
    const z = (rand() - 0.5) * spread * 1.4;
    splats.push({
      pos: [x, y, z],
      rgb: t < 0.07 ? [1.0, 0.98, 0.86] : [1.0, 0.84, 0.30],
      alpha: 0.92,
      scale: [0.008, 0.008, 0.008],
    });
  }

  // 5. 10K Snow-Dusted Plaza Floor Ring & Gently Falling 3D Snowflakes
  for (let i = 0; i < 10000; i++) {
    if (i < 6500) {
      const a = rand() * Math.PI * 2;
      const r = Math.sqrt(rand()) * 1.15;
      splats.push({
        pos: [Math.cos(a) * r, baseY + (rand() - 0.5) * 0.01, Math.sin(a) * r],
        rgb: r > 1.08 ? [0.96, 0.78, 0.28] : [0.82, 0.90, 0.98],
        alpha: 0.55,
        scale: [0.020, 0.004, 0.020],
      });
    } else {
      const a = rand() * Math.PI * 2;
      const r = 0.25 + rand() * 1.15;
      const y = baseY + 0.1 + rand() * (treeH + 0.2);
      const sc = 0.006 + rand() * 0.006;
      splats.push({
        pos: [Math.cos(a) * r, y, Math.sin(a) * r],
        rgb: [0.92, 0.97, 1.0],
        alpha: 0.82,
        scale: [sc, sc, sc],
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
    lorenz: { file: "lorenz-attractor-3dgs.ply", fn: generateLorenzSplats },
    hopf: { file: "hopf-fibration-3dgs.ply", fn: generateHopfSplats },
    mandelbulb: { file: "mandelbulb-fractal-3dgs.ply", fn: generateMandelbulbSplats },
    quaternionjulia: { file: "quaternion-julia-3dgs.ply", fn: generateQuaternionJuliaSplats },
    apollonian: { file: "apollonian-cathedral-3dgs.ply", fn: generateApollonianCathedralSplats },
    calabiyau: { file: "calabi-yau-quintic-3dgs.ply", fn: generateCalabiYauSplats },
    e8gosset: { file: "e8-gosset-polytope-3dgs.ply", fn: generateE8GossetSplats },
    jellyfish: { file: "jellyfish-biolum-bloom-3dgs.ply", fn: generateJellyfishSplats },
    christmastree: { file: "christmas-plaza-tree-3dgs.ply", fn: generateChristmasTreeSplats },
  };
  const keys = demo === "all" ? Object.keys(catalog) : [demo];
  for (const k of keys) {
    const entry = catalog[k];
    if (!entry) {
      throw new Error(`Unknown Gaussian Splat demo "${k}". Valid: ${Object.keys(catalog).join(", ")}, all`);
    }
    const outPath = path.join(outDir, entry.file);
    const splats = entry.fn();
    writeGaussianPly(splats, outPath);
    const mb = (fs.statSync(outPath).size / (1024 * 1024)).toFixed(2);
    console.log(`✓ Exported Vision Pro 6DoF 3DGS PLY (${splats.length.toLocaleString()} splats, ${mb} MB): ${outPath}`);
  }
}

main();
