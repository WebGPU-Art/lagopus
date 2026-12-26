import assert from "node:assert/strict";
import test from "node:test";
import {
  BUNDLED_CARD_DECKS,
  buildRgba8ArrayMipChain,
  computeCardRowUvRect,
  computeCardTokenUvRect,
  decodeLgpaRle,
  encodeLgpaRle,
  inferTokenAccentRgba,
  parseHexColorRgba,
} from "../runtime/scene-cards.mjs";

test("bundled spatial-cards-showcase-vr deck defines 4 themed multi-modal cards with Rubik's tokens", () => {
  const deck = BUNDLED_CARD_DECKS["spatial-cards-showcase-vr"];
  assert.ok(deck, "expected spatial-cards-showcase-vr bundled deck");
  assert.equal(deck.width, 1408);
  assert.equal(deck.height, 896);
  assert.equal(deck.cards.length, 4);
  assert.deepEqual(
    deck.cards.map((c) => c.theme),
    ["light-card", "paper", "glass-dark", "blueprint"]
  );
  assert.equal(deck.cards[0].tokens.length, 4);
  assert.equal(deck.cards[1].tokens.length, 7);
});

test("deterministic token & row UV slots stay disjoint and centered within [0, 1]", () => {
  for (let i = 0; i < 4; i++) {
    const r = computeCardTokenUvRect(i, 4, true);
    assert.ok(r.u0 > 0.04 && r.u1 < 0.96 && r.u1 > r.u0);
    assert.ok(r.v0 > 0.19 && r.v1 < 0.36 && r.v1 > r.v0);
    if (i > 0) {
      const prev = computeCardTokenUvRect(i - 1, 4, true);
      assert.ok(r.u0 > prev.u1, "expected positive horizontal gap between token pills");
    }
  }
  // Symmetry check around u = 0.5
  const first = computeCardTokenUvRect(0, 4, true);
  const last = computeCardTokenUvRect(3, 4, true);
  assert.ok(Math.abs(first.u0 + last.u1 - 1.0) < 1e-6, "expected token strip centered at u = 0.5");

  for (let i = 0; i < 3; i++) {
    const row = computeCardRowUvRect(i, 3);
    assert.ok(row.v0 >= 0.41 && row.v1 <= 0.95 && row.v1 > row.v0);
  }
});

test("WCA Rubik's notation color inference and hex RGBA parser match expected face accents", () => {
  assert.deepEqual(inferTokenAccentRgba("R'", [0, 0, 0, 255]), [225, 29, 72, 255]);
  assert.deepEqual(inferTokenAccentRgba("U2", [0, 0, 0, 255]), [202, 138, 4, 255]);
  assert.deepEqual(inferTokenAccentRgba("F", [0, 0, 0, 255]), [22, 163, 74, 255]);
  assert.deepEqual(parseHexColorRgba("#38bdf8"), [56, 189, 248, 255]);
});

test("encodeLgpaRle / decodeLgpaRle roundtrips multi-layer RGBA8 buffers and builds full mip chains", () => {
  const w = 16;
  const h = 8;
  const layer0 = new Uint8Array(w * h * 4);
  const layer1 = new Uint8Array(w * h * 4);
  for (let p = 0; p < w * h; p++) {
    layer0.set([240, 245, 252, 255], p * 4);
    layer1.set([18, 28, 44, 210], p * 4);
  }
  layer0.set([15, 23, 42, 255], 20);

  const encoded = encodeLgpaRle(w, h, [layer0, layer1]);
  const decoded = decodeLgpaRle(encoded);
  assert.equal(decoded.width, w);
  assert.equal(decoded.height, h);
  assert.equal(decoded.layers, 2);
  assert.deepEqual(decoded.data.subarray(0, layer0.byteLength), layer0);
  assert.deepEqual(decoded.data.subarray(layer0.byteLength), layer1);

  const mips = buildRgba8ArrayMipChain(decoded.data, w, h, 2);
  assert.equal(mips.length, 5); // 16x8 -> 8x4 -> 4x2 -> 2x1 -> 1x1
  assert.equal(mips[4].width, 1);
  assert.equal(mips[4].height, 1);
  assert.equal(mips[4].data.byteLength, 1 * 1 * 2 * 4);
  // Layer 1 translucent alpha (~210) should be preserved at 1x1 mip!
  assert.equal(mips[4].data[7], 210);

  // Odd-sized 3x1 [black, black, white] strip must include the white edge texel in 1x1 mip!
  const oddStrip = new Uint8Array([0, 0, 0, 255, 0, 0, 0, 255, 255, 255, 255, 255]);
  const oddMips = buildRgba8ArrayMipChain(oddStrip, 3, 1, 1);
  assert.equal(oddMips.length, 2);
  assert.ok(oddMips[1].data[0] > 140 && oddMips[1].data[3] === 255);
});
