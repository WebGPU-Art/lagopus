import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

import { decodeLgpaRle, encodeLgpaRle } from "../runtime/paper-sheet.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "..");

test("encodeLgpaRle & decodeLgpaRle lossless round-trip across multi-layer RGBA8 sheets", () => {
  const w = 16;
  const h = 8;
  const layer0 = new Uint8Array(w * h * 4);
  const layer1 = new Uint8Array(w * h * 4);

  for (let i = 0; i < w * h; i++) {
    layer0[i * 4 + 0] = i < 40 ? 248 : 37;
    layer0[i * 4 + 1] = i < 40 ? 245 : 99;
    layer0[i * 4 + 2] = i < 40 ? 236 : 235;
    layer0[i * 4 + 3] = 255;

    layer1[i * 4 + 0] = (i * 17) & 255;
    layer1[i * 4 + 1] = (i * 31) & 255;
    layer1[i * 4 + 2] = (i * 47) & 255;
    layer1[i * 4 + 3] = 255;
  }

  const encoded = encodeLgpaRle(w, h, [layer0, layer1]);
  const decoded = decodeLgpaRle(encoded);

  assert.equal(decoded.width, w);
  assert.equal(decoded.height, h);
  assert.equal(decoded.layers, 2);
  assert.equal(decoded.data.byteLength, w * h * 2 * 4);
  assert.deepEqual(decoded.data.subarray(0, w * h * 4), layer0);
  assert.deepEqual(decoded.data.subarray(w * h * 4), layer1);
});

test("decodes generated rubiks-tutor-vr sheets.lgpa & timeline.lgtl companion assets if present", () => {
  const lgpaPath = path.join(REPO_ROOT, "assets", "demos", "rubiks-tutor-vr", "sheets.lgpa");
  const lgtlPath = path.join(REPO_ROOT, "assets", "demos", "rubiks-tutor-vr", "timeline.lgtl");
  if (!fs.existsSync(lgpaPath) || !fs.existsSync(lgtlPath)) {
    return;
  }

  const rawLgpa = fs.readFileSync(lgpaPath);
  const dec = decodeLgpaRle(rawLgpa);
  assert.ok(dec.width === 1408 || dec.width === 2816, `unexpected sheet width ${dec.width}`);
  assert.equal(dec.height, (dec.width * 896) / 1408);
  assert.equal(dec.layers, 24);
  assert.equal(dec.data.byteLength, dec.width * dec.height * 24 * 4);

  const rawLgtl = fs.readFileSync(lgtlPath);
  assert.equal(rawLgtl.byteLength % 16, 0);
  const f32 = new Float32Array(rawLgtl.buffer, rawLgtl.byteOffset, rawLgtl.byteLength / 4);
  const nSegs = Math.round(f32[0]);
  const segVec4Stride = Math.round(f32[1]);
  assert.ok(nSegs >= 200, `expected >= 200 timeline segments, got ${nSegs}`);
  assert.equal(segVec4Stride, 244);
  assert.equal(f32.length, (1 + nSegs * segVec4Stride) * 4);
});
