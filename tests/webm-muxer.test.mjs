import test from "node:test";
import assert from "node:assert/strict";
import { MiniWebmMuxer } from "../webm-muxer.mjs";

test("MiniWebmMuxer generates valid EBML WebM header and VP9 clusters", () => {
  const muxer = new MiniWebmMuxer({ width: 1280, height: 720, fps: 60, codecId: "V_VP9" });
  muxer.addVideoChunk(new Uint8Array([0x82, 0x49, 0x83, 0x42]), 0, true);
  muxer.addVideoChunk(new Uint8Array([0x86, 0x01, 0x02, 0x03]), 16667, false);
  muxer.addVideoChunk(new Uint8Array([0x82, 0x49, 0x83, 0x42]), 1_000_000, true);

  const bytes = muxer.finalize();
  assert.ok(bytes instanceof Uint8Array);
  assert.ok(bytes.byteLength > 100);
  // EBML Magic Header: 0x1A 0x45 0xDF 0xA3
  assert.equal(bytes[0], 0x1a);
  assert.equal(bytes[1], 0x45);
  assert.equal(bytes[2], 0xdf);
  assert.equal(bytes[3], 0xa3);

  const ascii = new TextDecoder("latin1").decode(bytes);
  assert.ok(ascii.includes("webm"), "contains webm DocType");
  assert.ok(ascii.includes("V_VP9"), "contains V_VP9 CodecID");
});
