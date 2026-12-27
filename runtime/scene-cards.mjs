// Lagopus Cross-Backend Declarative 3D Info Card, Formula Token & Typography Engine
// Shared 1:1 in layout, UV geometry, and GPU bindings with `tools/native-renderer/src/cards.rs`
// and `#import optics::cards` (`shaders/optics-cards.wgsl`).
//
// Supports:
//   1. Declarative JSON / JS card decks (`assets/cards/<demo-id>.cards.json` or inline specs):
//      - Web-UI themes: `light-card`, `paper`, `glass-dark` (translucent frosted HUD), `blueprint`
//      - Color-coded formula / Rubik's move pills (`R`, `U`, `R'`, `U'`, `F2`, etc.) with deterministic UV slots
//      - CJK + Latin + Math headlines, formula boxes, numbered/badged rows, and footers
//   2. Lossless `LGPA` pixel-RLE 2D texture arrays (`sheets.lgpa`) + `LGTL` timeline buffers (`timeline.lgtl`)
//   3. Full sRGB-aware mipmap pyramid generation (`rgba8unorm` `2d-array`) for shimmer-free 8K VR viewing

import rubiksTutorFallbackDeck from "../assets/cards/rubiks-tutor-vr.cards.json" with { type: "json" };
import spatialCardsShowcaseDeck from "../assets/cards/spatial-cards-showcase-vr.cards.json" with { type: "json" };

export const LGPA_MAGIC = 0x4150474c; // "LGPA" little-endian u32

export const BUNDLED_CARD_DECKS = {
  "spatial-cards-showcase-vr": spatialCardsShowcaseDeck,
  "rubiks-tutor-vr": rubiksTutorFallbackDeck,
};

export const CARD_THEMES = {
  "light-card": {
    bgTop: [252, 253, 255, 255],
    bgBottom: [241, 245, 251, 255],
    border: [203, 213, 225, 255],
    headerBg: [37, 99, 235, 22],
    panelBg: [255, 255, 255, 255],
    panelBorder: [214, 222, 235, 255],
    rowBg: [246, 248, 252, 255],
    rowBorder: [220, 227, 238, 255],
    textPrimary: [15, 23, 42, 255],
    textSecondary: [71, 85, 105, 255],
    textMuted: [100, 116, 139, 255],
    accentDefault: [37, 99, 235, 255],
    rulingAlpha: 0,
  },
  paper: {
    bgTop: [250, 247, 239, 255],
    bgBottom: [244, 239, 228, 255],
    border: [198, 190, 173, 255],
    headerBg: [37, 99, 235, 22],
    panelBg: [255, 253, 248, 255],
    panelBorder: [188, 196, 209, 255],
    rowBg: [243, 239, 229, 255],
    rowBorder: [214, 208, 194, 255],
    textPrimary: [18, 24, 38, 255],
    textSecondary: [55, 65, 81, 255],
    textMuted: [107, 114, 128, 255],
    accentDefault: [37, 99, 235, 255],
    rulingAlpha: 18,
  },
  "glass-dark": {
    bgTop: [17, 25, 40, 214],
    bgBottom: [11, 17, 30, 226],
    border: [148, 163, 184, 115],
    headerBg: [56, 189, 248, 34],
    panelBg: [30, 41, 59, 196],
    panelBorder: [100, 116, 139, 120],
    rowBg: [23, 33, 50, 186],
    rowBorder: [71, 85, 105, 115],
    textPrimary: [241, 245, 249, 255],
    textSecondary: [203, 213, 225, 255],
    textMuted: [148, 163, 184, 255],
    accentDefault: [56, 189, 248, 255],
    rulingAlpha: 0,
  },
  blueprint: {
    bgTop: [12, 31, 58, 248],
    bgBottom: [9, 23, 44, 252],
    border: [56, 189, 248, 180],
    headerBg: [14, 165, 233, 42],
    panelBg: [15, 39, 71, 235],
    panelBorder: [56, 189, 248, 120],
    rowBg: [14, 35, 64, 228],
    rowBorder: [30, 64, 110, 190],
    textPrimary: [236, 254, 255, 255],
    textSecondary: [186, 230, 253, 255],
    textMuted: [125, 211, 252, 210],
    accentDefault: [56, 189, 248, 255],
    rulingAlpha: 22,
  },
};

/**
 * Deterministic UV layout metrics normalized to `[0, 1]` so WGSL shaders (`#import optics::cards`)
 * can highlight active tokens or active rows in real time at 60/90fps without texture re-upload!
 */
export const CARD_UV_LAYOUT = Object.freeze({
  padX: 36 / 1408,
  headerTopV: 28 / 896,
  headerBotV: 162 / 896,
  formulaTopV: 178 / 896,
  formulaBotV: 356 / 896,
  rowsTopV: 374 / 896,
  rowsBotV: 846 / 896,
  footerV: 874 / 896,
});

export function parseHexColorRgba(hexOrNull, fallback = [37, 99, 235, 255]) {
  if (!hexOrNull || typeof hexOrNull !== "string") return fallback;
  const s = hexOrNull.trim().replace(/^#/, "");
  if (s.length === 6) {
    const n = Number.parseInt(s, 16);
    if (Number.isFinite(n)) {
      return [(n >> 16) & 255, (n >> 8) & 255, n & 255, 255];
    }
  } else if (s.length === 8) {
    const n = Number.parseInt(s, 16);
    if (Number.isFinite(n)) {
      return [(n >>> 24) & 255, (n >> 16) & 255, (n >> 8) & 255, n & 255];
    }
  }
  return fallback;
}

function rgbaCss(rgba, alphaOverride = null) {
  const a = alphaOverride !== null ? alphaOverride : (rgba[3] ?? 255) / 255;
  return `rgba(${rgba[0]}, ${rgba[1]}, ${rgba[2]}, ${a.toFixed(4)})`;
}

/**
 * Automatic face-color coding for Rubik's / WCA move notation (`R`, `L`, `U`, `D`, `F`, `B`, `M`, `E`, `S`).
 */
export function inferTokenAccentRgba(tokenText, fallbackRgba) {
  const ch = String(tokenText || "").trim().charAt(0);
  switch (ch) {
    case "R":
    case "r":
      return [225, 29, 72, 255]; // Right = Red
    case "L":
    case "l":
      return [234, 88, 12, 255]; // Left = Orange
    case "U":
    case "u":
      return [202, 138, 4, 255]; // Up = Warm Gold/Yellow (legible on both light & dark)
    case "D":
    case "d":
      return [100, 116, 139, 255]; // Down = White/Slate
    case "F":
    case "f":
      return [22, 163, 74, 255]; // Front = Green
    case "B":
    case "b":
      return [37, 99, 235, 255]; // Back = Blue
    case "M":
    case "E":
    case "S":
      return [147, 51, 234, 255]; // Slice = Violet
    default:
      return fallbackRgba;
  }
}

/**
 * Computes normalized UV bounds `{ u0, u1, v0, v1 }` for token pill `index` out of `count`
 * inside the card formula band (`v in [178/896, 356/896]`), matching WGSL `card_token_uv_rect`.
 */
export function computeCardTokenUvRect(index, count, hasCaption = true) {
  const n = Math.max(1, count | 0);
  const padU = 60 / 1408;
  const gapU = Math.min(18 / 1408, 0.22 / n);
  const availU = 1.0 - 2.0 * padU - gapU * (n - 1);
  const pillW = Math.min(136 / 1408, availU / n);
  const totalW = pillW * n + gapU * (n - 1);
  const startU = 0.5 - totalW * 0.5;
  const u0 = startU + index * (pillW + gapU);
  const v0 = hasCaption ? 194 / 896 : 208 / 896;
  const v1 = hasCaption ? 302 / 896 : 326 / 896;
  return { u0, u1: u0 + pillW, v0, v1 };
}

/**
 * Computes normalized UV bounds `{ u0, u1, v0, v1 }` for content row `index` out of `count`,
 * matching WGSL `card_row_uv_rect`.
 */
export function computeCardRowUvRect(index, count) {
  const n = Math.max(1, count | 0);
  const topV = CARD_UV_LAYOUT.rowsTopV;
  const botV = CARD_UV_LAYOUT.rowsBotV;
  const gapV = 14 / 896;
  const rowH = (botV - topV - gapV * (n - 1)) / n;
  const v0 = topV + index * (rowH + gapV);
  return {
    u0: CARD_UV_LAYOUT.padX,
    u1: 1.0 - CARD_UV_LAYOUT.padX,
    v0,
    v1: v0 + rowH,
  };
}

/**
 * Encodes an array of RGBA8 layers (`width * height * 4` bytes each) into lossless `LGPA` pixel-RLE.
 */
export function encodeLgpaRle(width, height, layersRgba) {
  const layerCount = layersRgba.length;
  const pixelsPerLayer = width * height;
  if (width <= 0 || height <= 0 || layerCount <= 0) {
    throw new Error(`Invalid LGPA dimensions: ${width}x${height}x${layerCount}`);
  }
  const chunks = [];
  let totalPacketBytes = 0;

  for (let l = 0; l < layerCount; l++) {
    const src = layersRgba[l];
    if (src.byteLength !== pixelsPerLayer * 4) {
      throw new Error(`Layer ${l} byteLength ${src.byteLength} !== ${pixelsPerLayer * 4}`);
    }
    const packetBuf = new Uint8Array(pixelsPerLayer * 5);
    let outOff = 0;
    let runLen = 1;
    let r0 = src[0];
    let g0 = src[1];
    let b0 = src[2];
    let a0 = src[3];

    for (let p = 1; p < pixelsPerLayer; p++) {
      const i = p * 4;
      const r = src[i];
      const g = src[i + 1];
      const b = src[i + 2];
      const a = src[i + 3];
      if (r === r0 && g === g0 && b === b0 && a === a0 && runLen < 255) {
        runLen++;
      } else {
        packetBuf[outOff++] = runLen;
        packetBuf[outOff++] = r0;
        packetBuf[outOff++] = g0;
        packetBuf[outOff++] = b0;
        packetBuf[outOff++] = a0;
        r0 = r;
        g0 = g;
        b0 = b;
        a0 = a;
        runLen = 1;
      }
    }
    packetBuf[outOff++] = runLen;
    packetBuf[outOff++] = r0;
    packetBuf[outOff++] = g0;
    packetBuf[outOff++] = b0;
    packetBuf[outOff++] = a0;

    chunks.push(packetBuf.subarray(0, outOff));
    totalPacketBytes += outOff;
  }

  const out = new Uint8Array(16 + totalPacketBytes);
  const dv = new DataView(out.buffer);
  dv.setUint32(0, LGPA_MAGIC, true);
  dv.setUint32(4, width >>> 0, true);
  dv.setUint32(8, height >>> 0, true);
  dv.setUint32(12, layerCount >>> 0, true);

  let writePos = 16;
  for (const c of chunks) {
    out.set(c, writePos);
    writePos += c.byteLength;
  }
  return out;
}

/**
 * Decodes lossless `LGPA` pixel-RLE bytes into `{ width, height, layers, data }`.
 */
export function decodeLgpaRle(bufferOrBytes) {
  const bytes =
    bufferOrBytes instanceof Uint8Array
      ? bufferOrBytes
      : new Uint8Array(bufferOrBytes);
  if (bytes.byteLength < 16) {
    throw new Error(`LGPA buffer too small (${bytes.byteLength} bytes)`);
  }
  const dv = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const magic = dv.getUint32(0, true);
  if (magic !== LGPA_MAGIC) {
    throw new Error(`Invalid LGPA magic 0x${magic.toString(16)} (expected 0x4150474c 'LGPA')`);
  }
  const width = dv.getUint32(4, true);
  const height = dv.getUint32(8, true);
  const layers = dv.getUint32(12, true);
  if (width === 0 || height === 0 || layers === 0) {
    throw new Error(`Invalid LGPA dimensions ${width}x${height}x${layers}`);
  }
  const totalPixels = width * height * layers;
  const out = new Uint8Array(totalPixels * 4);
  const out32 = new Uint32Array(out.buffer);

  let srcOff = 16;
  let dstPix = 0;
  const endOff = bytes.byteLength;

  while (srcOff + 4 < endOff && dstPix < totalPixels) {
    const count = bytes[srcOff];
    if (count === 0) {
      throw new Error(`Invalid zero-length RLE run in LGPA at byte offset ${srcOff}`);
    }
    const rgba32 =
      bytes[srcOff + 1] |
      (bytes[srcOff + 2] << 8) |
      (bytes[srcOff + 3] << 16) |
      (bytes[srcOff + 4] << 24);
    srcOff += 5;
    const stop = Math.min(totalPixels, dstPix + count);
    out32.fill(rgba32 >>> 0, dstPix, stop);
    dstPix = stop;
  }

  if (dstPix !== totalPixels) {
    throw new Error(`LGPA RLE decoded ${dstPix} pixels, expected ${totalPixels}`);
  }
  return { width, height, layers, data: out };
}

/**
 * Computes sRGB-gamma-correct 2x2 box-filtered mipmap pyramid for an RGBA8 2D texture array
 * so oblique 3D text & formula borders stay crisp without moiré or dark halo fringes in VR!
 */
export function buildRgba8ArrayMipChain(baseData, baseWidth, baseHeight, layers) {
  const mips = [{ width: baseWidth, height: baseHeight, data: baseData }];
  let prevW = baseWidth;
  let prevH = baseHeight;
  let prevData = baseData;

  while (prevW > 1 || prevH > 1) {
    const nextW = Math.max(1, prevW >> 1);
    const nextH = Math.max(1, prevH >> 1);
    const nextData = new Uint8Array(nextW * nextH * layers * 4);
    const exactEven = prevW === nextW * 2 && prevH === nextH * 2;

    for (let l = 0; l < layers; l++) {
      const prevLayerOff = l * prevW * prevH * 4;
      const nextLayerOff = l * nextW * nextH * 4;

      if (exactEven) {
        for (let y = 0; y < nextH; y++) {
          const sy0 = y * 2;
          const sy1 = y * 2 + 1;
          for (let x = 0; x < nextW; x++) {
            const sx0 = x * 2;
            const sx1 = x * 2 + 1;
            const i00 = prevLayerOff + (sy0 * prevW + sx0) * 4;
            const i10 = prevLayerOff + (sy0 * prevW + sx1) * 4;
            const i01 = prevLayerOff + (sy1 * prevW + sx0) * 4;
            const i11 = prevLayerOff + (sy1 * prevW + sx1) * 4;

            let rLin = 0;
            let gLin = 0;
            let bLin = 0;
            let aSum = 0;
            for (const idx of [i00, i10, i01, i11]) {
              const a = prevData[idx + 3] / 255;
              const r = prevData[idx];
              const g = prevData[idx + 1];
              const b = prevData[idx + 2];
              rLin += r * r * a;
              gLin += g * g * a;
              bLin += b * b * a;
              aSum += a;
            }
            const dst = nextLayerOff + (y * nextW + x) * 4;
            if (aSum > 1e-5) {
              nextData[dst] = Math.min(255, Math.round(Math.sqrt(rLin / aSum)));
              nextData[dst + 1] = Math.min(255, Math.round(Math.sqrt(gLin / aSum)));
              nextData[dst + 2] = Math.min(255, Math.round(Math.sqrt(bLin / aSum)));
              nextData[dst + 3] = Math.min(255, Math.round((aSum * 0.25) * 255));
            }
          }
        }
      } else {
        // Polyphase exact-extent box footprint for odd dimensions so final edge texels are never dropped
        const scaleX = prevW / nextW;
        const scaleY = prevH / nextH;
        for (let y = 0; y < nextH; y++) {
          const fy0 = y * scaleY;
          const fy1 = (y + 1) * scaleY;
          const syStart = Math.floor(fy0);
          const syEnd = Math.min(prevH - 1, Math.ceil(fy1) - 1);
          for (let x = 0; x < nextW; x++) {
            const fx0 = x * scaleX;
            const fx1 = (x + 1) * scaleX;
            const sxStart = Math.floor(fx0);
            const sxEnd = Math.min(prevW - 1, Math.ceil(fx1) - 1);

            let rLin = 0;
            let gLin = 0;
            let bLin = 0;
            let aWeighted = 0;
            let wTotal = 0;
            for (let sy = syStart; sy <= syEnd; sy++) {
              const wy = Math.min(fy1, sy + 1) - Math.max(fy0, sy);
              if (wy <= 0) continue;
              for (let sx = sxStart; sx <= sxEnd; sx++) {
                const wx = Math.min(fx1, sx + 1) - Math.max(fx0, sx);
                if (wx <= 0) continue;
                const w = wx * wy;
                const idx = prevLayerOff + (sy * prevW + sx) * 4;
                const a = prevData[idx + 3] / 255;
                const r = prevData[idx];
                const g = prevData[idx + 1];
                const b = prevData[idx + 2];
                rLin += r * r * a * w;
                gLin += g * g * a * w;
                bLin += b * b * a * w;
                aWeighted += a * w;
                wTotal += w;
              }
            }
            const dst = nextLayerOff + (y * nextW + x) * 4;
            if (aWeighted > 1e-5 && wTotal > 1e-5) {
              nextData[dst] = Math.min(255, Math.round(Math.sqrt(rLin / aWeighted)));
              nextData[dst + 1] = Math.min(255, Math.round(Math.sqrt(gLin / aWeighted)));
              nextData[dst + 2] = Math.min(255, Math.round(Math.sqrt(bLin / aWeighted)));
              nextData[dst + 3] = Math.min(255, Math.round((aWeighted / wTotal) * 255));
            }
          }
        }
      }
    }

    mips.push({ width: nextW, height: nextH, data: nextData });
    prevW = nextW;
    prevH = nextH;
    prevData = nextData;
  }

  return mips;
}

function create2dCanvas(width, height) {
  if (typeof OffscreenCanvas !== "undefined") {
    return new OffscreenCanvas(width, height);
  }
  if (typeof document !== "undefined") {
    const c = document.createElement("canvas");
    c.width = width;
    c.height = height;
    return c;
  }
  throw new Error("renderSceneCardCanvas requires OffscreenCanvas or browser DOM <canvas>");
}

/**
 * Renders a single declarative card spec (`light-card` | `paper` | `glass-dark` | `blueprint`)
 * onto a 2D canvas using identical proportional coordinates to `tools/native-renderer/src/cards.rs`.
 */
export function renderSceneCardCanvas(spec, width = 1408, height = 896) {
  const canvas = create2dCanvas(width, height);
  const ctx = canvas.getContext("2d");
  const sx = width / 1408;
  const sy = height / 896;
  const s = Math.min(sx, sy);

  const themeName = spec.theme && CARD_THEMES[spec.theme] ? spec.theme : "light-card";
  const theme = CARD_THEMES[themeName];
  const accent = parseHexColorRgba(spec.accent, theme.accentDefault);

  const cjkSans = '"Hiragino Sans GB", "PingFang SC", "Noto Sans CJK SC", system-ui, sans-serif';
  const monoFont = '"SF Mono", "Menlo", "Consolas", monospace';
  const serifMath = '"Times New Roman", "Georgia", serif';

  ctx.clearRect(0, 0, width, height);

  // Background vertical gradient
  const grad = ctx.createLinearGradient(0, 0, 0, height);
  grad.addColorStop(0, rgbaCss(theme.bgTop));
  grad.addColorStop(1, rgbaCss(theme.bgBottom));
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, width, height);

  // Optional subtle ruling / blueprint grid
  if (theme.rulingAlpha > 0) {
    ctx.strokeStyle =
      themeName === "blueprint"
        ? `rgba(56, 189, 248, ${(theme.rulingAlpha / 255).toFixed(3)})`
        : `rgba(160, 150, 132, ${(theme.rulingAlpha / 255).toFixed(3)})`;
    ctx.lineWidth = 1.5 * s;
    const stepY = Math.max(1, Math.round(48 * sy));
    for (let y = Math.round(168 * sy); y < height - 36 * sy; y += stepY) {
      ctx.beginPath();
      ctx.moveTo(40 * sx, y);
      ctx.lineTo(width - 40 * sx, y);
      ctx.stroke();
    }
    if (themeName === "blueprint") {
      const stepX = Math.max(1, Math.round(64 * sx));
      for (let x = Math.round(48 * sx); x < width - 40 * sx; x += stepX) {
        ctx.beginPath();
        ctx.moveTo(x, 168 * sy);
        ctx.lineTo(x, height - 36 * sy);
        ctx.stroke();
      }
    }
  }

  // Outer card frame + top accent bar
  ctx.strokeStyle = rgbaCss(theme.border);
  ctx.lineWidth = 4 * s;
  ctx.beginPath();
  ctx.roundRect(12 * sx, 12 * sy, width - 24 * sx, height - 24 * sy, 28 * s);
  ctx.stroke();

  // Header panel
  ctx.fillStyle = rgbaCss(accent, (theme.headerBg[3] ?? 24) / 255);
  ctx.beginPath();
  ctx.roundRect(36 * sx, 28 * sy, width - 72 * sx, 134 * sy, 20 * s);
  ctx.fill();

  // Left accent pill inside header
  ctx.fillStyle = rgbaCss(accent);
  ctx.beginPath();
  ctx.roundRect(36 * sx, 28 * sy, 10 * sx, 134 * sy, 5 * s);
  ctx.fill();

  const eyebrow = spec.eyebrow || spec.act || "LAGOPUS SPATIAL CARD";
  ctx.fillStyle = rgbaCss(accent);
  ctx.font = `700 ${Math.round(24 * s)}px ${cjkSans}`;
  ctx.textAlign = "left";
  ctx.fillText(eyebrow, 64 * sx, 66 * sy);

  if (spec.tagRight) {
    ctx.fillStyle = rgbaCss(theme.textMuted);
    ctx.font = `700 ${Math.round(22 * s)}px ${monoFont}`;
    ctx.textAlign = "right";
    ctx.fillText(String(spec.tagRight), width - 62 * sx, 66 * sy);
    ctx.textAlign = "left";
  }

  ctx.fillStyle = rgbaCss(theme.textPrimary);
  ctx.font = `700 ${Math.round(42 * s)}px ${cjkSans}`;
  ctx.fillText(spec.title || "", 64 * sx, 124 * sy);

  if (spec.subtitle) {
    ctx.fillStyle = rgbaCss(theme.textSecondary);
    ctx.font = `500 ${Math.round(22 * s)}px ${cjkSans}`;
    ctx.fillText(spec.subtitle, 64 * sx, 152 * sy);
  }

  // Formula / Token Pill Band (`v in [178/896, 356/896]`)
  ctx.fillStyle = rgbaCss(theme.panelBg);
  ctx.strokeStyle = rgbaCss(theme.panelBorder);
  ctx.lineWidth = 2.5 * s;
  ctx.beginPath();
  ctx.roundRect(36 * sx, 178 * sy, width - 72 * sx, 178 * sy, 20 * s);
  ctx.fill();
  ctx.stroke();

  const tokens = Array.isArray(spec.tokens) ? spec.tokens : null;
  const caption = spec.formulaCaption || spec.eqCn || "";

  if (tokens && tokens.length > 0) {
    const hasCaption = Boolean(caption);
    tokens.forEach((rawTok, idx) => {
      const tokObj =
        typeof rawTok === "string" ? { text: rawTok } : rawTok || { text: "" };
      const tokAccent = tokObj.color
        ? parseHexColorRgba(tokObj.color, accent)
        : inferTokenAccentRgba(tokObj.text, accent);
      const rect = computeCardTokenUvRect(idx, tokens.length, hasCaption);
      const px = rect.u0 * width;
      const py = rect.v0 * height;
      const pw = (rect.u1 - rect.u0) * width;
      const ph = (rect.v1 - rect.v0) * height;

      ctx.fillStyle = rgbaCss(tokAccent, themeName === "glass-dark" || themeName === "blueprint" ? 0.22 : 0.12);
      ctx.strokeStyle = rgbaCss(tokAccent, 0.85);
      ctx.lineWidth = 3 * s;
      ctx.beginPath();
      ctx.roundRect(px, py, pw, ph, 16 * s);
      ctx.fill();
      ctx.stroke();

      // Top color indicator strip on each move keycap
      ctx.fillStyle = rgbaCss(tokAccent);
      ctx.beginPath();
      ctx.roundRect(px + 10 * sx, py + 8 * sy, pw - 20 * sx, 7 * sy, 3.5 * s);
      ctx.fill();

      ctx.fillStyle = rgbaCss(theme.textPrimary);
      ctx.font = `700 ${Math.round((tokObj.sub ? 38 : 44) * s)}px ${monoFont}`;
      ctx.textAlign = "center";
      ctx.fillText(
        String(tokObj.text || ""),
        px + pw * 0.5,
        py + ph * (tokObj.sub ? 0.57 : 0.65)
      );

      if (tokObj.sub) {
        ctx.fillStyle = rgbaCss(theme.textSecondary);
        ctx.font = `600 ${Math.round(18 * s)}px ${cjkSans}`;
        ctx.fillText(String(tokObj.sub), px + pw * 0.5, py + ph - 13 * sy);
      }
      ctx.textAlign = "left";
    });
  } else if (spec.formulaText) {
    ctx.fillStyle = rgbaCss(theme.textPrimary);
    ctx.font = `700 ${Math.round(40 * s)}px ${serifMath}`;
    ctx.textAlign = "center";
    ctx.fillText(spec.formulaText, width * 0.5, (caption ? 252 : 278) * sy);
    ctx.textAlign = "left";
  }

  if (caption) {
    ctx.fillStyle = rgbaCss(accent);
    ctx.font = `700 ${Math.round(24 * s)}px ${cjkSans}`;
    ctx.textAlign = "center";
    ctx.fillText(caption, width * 0.5, 338 * sy);
    ctx.textAlign = "left";
  }

  // Structured Content Rows (`v in [374/896, 846/896]`)
  const rows = Array.isArray(spec.rows) ? spec.rows : [];
  if (rows.length > 0) {
    rows.forEach((rawRow, idx) => {
      const row = Array.isArray(rawRow)
        ? { heading: rawRow[0], body: rawRow[1] }
        : rawRow || {};
      const rowAccent = row.accent ? parseHexColorRgba(row.accent, accent) : accent;
      const rect = computeCardRowUvRect(idx, rows.length);
      const rx = rect.u0 * width;
      const ry = rect.v0 * height;
      const rw = (rect.u1 - rect.u0) * width;
      const rh = (rect.v1 - rect.v0) * height;

      ctx.fillStyle = rgbaCss(theme.rowBg);
      ctx.strokeStyle = rgbaCss(theme.rowBorder);
      ctx.lineWidth = 2.5 * s;
      ctx.beginPath();
      ctx.roundRect(rx, ry, rw, rh, 18 * s);
      ctx.fill();
      ctx.stroke();

      // Index / custom badge circle
      const cx = rx + 48 * sx;
      const cy = ry + rh * 0.5;
      ctx.fillStyle = rgbaCss(rowAccent);
      ctx.beginPath();
      ctx.arc(cx, cy, 24 * s, 0, Math.PI * 2);
      ctx.fill();

      const badgeLabel = row.badge ? String(row.badge) : String(idx + 1);
      ctx.fillStyle = "#ffffff";
      ctx.font = `700 ${Math.round((badgeLabel.length > 2 ? 19 : 26) * s)}px ${monoFont}`;
      ctx.textAlign = "center";
      ctx.fillText(badgeLabel, cx, cy + (badgeLabel.length > 2 ? 6.5 : 9) * sy);
      ctx.textAlign = "left";

      const headingY = row.body ? ry + Math.min(rh * 0.42, 50 * sy) : cy + 11 * sy;
      ctx.fillStyle = rgbaCss(theme.textPrimary);
      ctx.font = `700 ${Math.round(31 * s)}px ${cjkSans}`;
      ctx.fillText(String(row.heading || ""), rx + 94 * sx, headingY);

      if (row.meta) {
        ctx.fillStyle = rgbaCss(rowAccent);
        ctx.font = `700 ${Math.round(23 * s)}px ${monoFont}`;
        ctx.textAlign = "right";
        ctx.fillText(String(row.meta), rx + rw - 28 * sx, headingY);
        ctx.textAlign = "left";
      }

      if (row.body) {
        ctx.fillStyle = rgbaCss(theme.textSecondary);
        ctx.font = `500 ${Math.round(25 * s)}px ${cjkSans}`;
        ctx.fillText(
          String(row.body),
          rx + 94 * sx,
          ry + Math.min(rh - 18 * sy, 98 * sy)
        );
      }
    });
  }

  // Optional footer (positioned cleanly above the v=0.976 progress hairline)
  if (spec.footerLeft || spec.footerRight) {
    ctx.fillStyle = rgbaCss(theme.textMuted);
    ctx.font = `600 ${Math.round(18 * s)}px ${cjkSans}`;
    if (spec.footerLeft) {
      ctx.textAlign = "left";
      ctx.fillText(String(spec.footerLeft), 44 * sx, 865 * sy);
    }
    if (spec.footerRight) {
      ctx.textAlign = "right";
      ctx.fillText(String(spec.footerRight), width - 44 * sx, 865 * sy);
      ctx.textAlign = "left";
    }
  }

  return canvas;
}

/**
 * Extracts raw `Uint8Array(width * height * layers * 4)` RGBA8 bytes from an array of 2D canvases.
 */
export function extractRgba8LayersFromCanvases(canvases) {
  if (!Array.isArray(canvases) || canvases.length === 0) {
    throw new Error("Expected non-empty array of 2D canvases");
  }
  const width = canvases[0].width;
  const height = canvases[0].height;
  const layers = canvases.length;
  const layerBytes = width * height * 4;
  const combined = new Uint8Array(layerBytes * layers);

  for (let i = 0; i < layers; i++) {
    if (canvases[i].width !== width || canvases[i].height !== height) {
      throw new Error(
        `Canvas layer ${i} dimensions ${canvases[i].width}x${canvases[i].height} !== ${width}x${height}`
      );
    }
    const ctx = canvases[i].getContext("2d");
    const img = ctx.getImageData(0, 0, width, height);
    combined.set(
      new Uint8Array(img.data.buffer, img.data.byteOffset, img.data.byteLength),
      i * layerBytes
    );
  }
  return { width, height, layers, data: combined };
}

/**
 * Uploads `{ width, height, layers, data }` into a mipmapped WebGPU `rgba8unorm` `2d-array` texture.
 */
export function uploadCardAtlasWithMips(device, decoded, label = "optics@card-atlas") {
  const { width, height, layers, data } = decoded;
  const mips = buildRgba8ArrayMipChain(data, width, height, layers);
  const tex = device.createTexture({
    label,
    size: [width, height, layers],
    mipLevelCount: mips.length,
    format: "rgba8unorm",
    usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST,
  });

  for (let level = 0; level < mips.length; level++) {
    const mip = mips[level];
    device.queue.writeTexture(
      { texture: tex, mipLevel: level },
      mip.data,
      { bytesPerRow: mip.width * 4, rowsPerImage: mip.height },
      [mip.width, mip.height, layers]
    );
  }
  return tex;
}

/**
 * Renders a declarative `{ width?, height?, cards: [...] }` deck directly into a mipmapped
 * WebGPU `rgba8unorm` `2d-array` texture in the browser.
 */
export function createCardAtlasFromDeckSpec(device, deckSpec, label = "optics@card-deck") {
  const width = Math.max(64, (deckSpec.width | 0) || 1408);
  const height = Math.max(64, (deckSpec.height | 0) || 896);
  const cards = Array.isArray(deckSpec.cards) ? deckSpec.cards : [];
  if (cards.length === 0) {
    throw new Error("Card deck spec must contain at least 1 card");
  }
  const canvases = cards.map((card) => renderSceneCardCanvas(card, width, height));
  const decoded = extractRgba8LayersFromCanvases(canvases);
  return {
    texture: uploadCardAtlasWithMips(device, decoded, label),
    meta: { width, height, layers: cards.length },
  };
}

/**
 * Synchronously builds a mipmapped WebGPU `2d-array` card texture if `rawDemoId` has a
 * bundled declarative JSON card deck (zero frame-0 flash in Browser & headless capture!).
 */
export function createBundledDemoCardAtlas(device, rawDemoId) {
  const cleanId = String(rawDemoId || "").trim().replace(/^:/, "");
  const preloaded =
    typeof globalThis !== "undefined" &&
    (globalThis.__LAGOPUS_PRELOADED_CARDS?.[cleanId] ||
      globalThis.__LAGOPUS_PRELOADED_COMPANIONS?.[cleanId]);
  const deckSpec = (preloaded && preloaded.deckSpec) || BUNDLED_CARD_DECKS[cleanId];
  if (!deckSpec) return null;
  return createCardAtlasFromDeckSpec(device, deckSpec, `${cleanId}@card-deck`);
}

/**
 * Registry mapping demo IDs to declarative `cardsUrl` (`assets/cards/<id>.cards.json`)
 * and/or companion `sheetsUrl` (`sheets.lgpa`) + `timelineUrl` (`timeline.lgtl`).
 */
export const DEMO_CARD_MANIFEST = {
  "spatial-cards-showcase-vr": {
    bundledDeck: true,
  },
  "rubiks-tutor-vr": {
    bundledDeck: true,
    sheetsUrl: "./assets/demos/rubiks-tutor-vr/sheets.lgpa",
    timelineUrl: "./assets/demos/rubiks-tutor-vr/timeline.lgtl",
    optionalCompanions: true,
  },
};

async function tryFetchJson(url) {
  const resp = await fetch(url);
  if (!resp.ok) {
    throw new Error(`Failed loading ${url}: HTTP ${resp.status}`);
  }
  return resp.json();
}

async function tryFetchArrayBuffer(url) {
  const resp = await fetch(url);
  if (!resp.ok) {
    throw new Error(`Failed loading ${url}: HTTP ${resp.status}`);
  }
  return resp.arrayBuffer();
}

/**
 * Loads declarative `.cards.json` (rendered live via `<canvas>` with full mipmaps)
 * or pre-baked `.lgpa` / `.lgtl` companion assets for a demo.
 */
export async function loadDemoCardAndCompanionAssets(
  device,
  rawDemoId,
  { skipCardDeck = false } = {}
) {
  const cleanId = String(rawDemoId || "").trim().replace(/^:/, "");
  const preloaded =
    typeof globalThis !== "undefined" &&
    (globalThis.__LAGOPUS_PRELOADED_CARDS?.[cleanId] ||
      globalThis.__LAGOPUS_PRELOADED_COMPANIONS?.[cleanId]);

  const entry = DEMO_CARD_MANIFEST[cleanId];
  if (!entry && !preloaded) return null;

  let cardTex = null;
  let cardMeta = null;
  let timelineBuf = null;
  let timelineBytes = 0;

  try {
    const isOptional = Boolean(entry && entry.optionalCompanions);
    // Note: even when `skipCardDeck` is true (bundled fallback deck already uploaded at frame 0),
    // if an explicit `sheetsUrl` (`sheets.lgpa`) or `preloaded.sheets` exists, upgrade to it!
    const hasSheetUpgrade = Boolean((preloaded && preloaded.sheets) || (entry && entry.sheetsUrl));
    let sheetUpgradeFailed = false;
    if (!skipCardDeck || hasSheetUpgrade) {
      if (preloaded && preloaded.deckSpec && !hasSheetUpgrade) {
        const built = createCardAtlasFromDeckSpec(device, preloaded.deckSpec, `${cleanId}@card-deck`);
        cardTex = built.texture;
        cardMeta = built.meta;
      } else if (entry && entry.cardsUrl && !hasSheetUpgrade) {
        const deckSpec = await tryFetchJson(entry.cardsUrl);
        const built = createCardAtlasFromDeckSpec(device, deckSpec, `${cleanId}@card-deck`);
        cardTex = built.texture;
        cardMeta = built.meta;
      } else if (hasSheetUpgrade) {
        try {
          const lgpaBuf =
            preloaded && preloaded.sheets
              ? preloaded.sheets
              : await tryFetchArrayBuffer(entry.sheetsUrl);
          const decoded = decodeLgpaRle(lgpaBuf);
          cardTex = uploadCardAtlasWithMips(device, decoded, `${cleanId}@sheet-atlas`);
          cardMeta = { width: decoded.width, height: decoded.height, layers: decoded.layers };
        } catch (sheetErr) {
          sheetUpgradeFailed = true;
          if (!isOptional) throw sheetErr;
        }
      }
    }

    // Keep the full timeline paired with its matching sheet atlas; if `sheets.lgpa` failed, retain fallback animation + cards!
    if (!sheetUpgradeFailed && ((preloaded && preloaded.timeline) || (entry && entry.timelineUrl))) {
      try {
        const lgtlBuf =
          preloaded && preloaded.timeline
            ? preloaded.timeline
            : await tryFetchArrayBuffer(entry.timelineUrl);
        const tlBytes = lgtlBuf instanceof Uint8Array ? lgtlBuf : new Uint8Array(lgtlBuf);
        const alignedSize = Math.max(64, (tlBytes.byteLength + 15) & ~15);
        timelineBuf = device.createBuffer({
          label: `${cleanId}@timeline-lgtl`,
          size: alignedSize,
          usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST,
          mappedAtCreation: true,
        });
        new Uint8Array(timelineBuf.getMappedRange()).set(tlBytes);
        timelineBuf.unmap();
        timelineBytes = tlBytes.byteLength;
      } catch (tlErr) {
        if (!isOptional) throw tlErr;
      }
    }

    return {
      cardTex,
      sheetTex: cardTex,
      cardMeta,
      sheetMeta: cardMeta,
      timelineBuf,
      timelineBytes,
    };
  } catch (err) {
    if (cardTex) {
      try {
        cardTex.destroy();
      } catch (_e) {}
    }
    if (timelineBuf) {
      try {
        timelineBuf.destroy();
      } catch (_e) {}
    }
    throw err;
  }
}

// Compatibility helpers for lecture paper-sheet callers (`runtime/paper-sheet.mjs`)
export function renderPaperSheetCanvas(spec, width = 1408, height = 896) {
  return renderSceneCardCanvas({ theme: "paper", ...spec }, width, height);
}

export function createPaperTextureArrayFromCanvases(device, canvases, label = "optics@canvas-sheets") {
  const decoded = extractRgba8LayersFromCanvases(canvases);
  return uploadCardAtlasWithMips(device, decoded, label);
}

export const uploadLgpaToTextureArray = uploadCardAtlasWithMips;
export const loadDemoCompanionAssets = loadDemoCardAndCompanionAssets;
