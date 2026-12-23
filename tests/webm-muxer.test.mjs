import test from "node:test";
import assert from "node:assert/strict";
import { MiniWebmMuxer, buildOpusHead } from "../runtime/webm-muxer.mjs";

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
  assert.ok(!ascii.includes("A_OPUS"), "omits audio track when video-only");
});

test("MiniWebmMuxer interleaves V_VP9 video and A_OPUS audio tracks with RFC 7845 OpusHead", () => {
  const head = buildOpusHead(2, 48000, 312);
  assert.equal(head.byteLength, 19);
  assert.equal(new TextDecoder("latin1").decode(head.subarray(0, 8)), "OpusHead");

  const muxer = new MiniWebmMuxer({ width: 3840, height: 2160, fps: 60 });
  muxer.addAudioChunk(new Uint8Array([0xf8, 0xff, 0xfe]), 0);
  muxer.addVideoChunk(new Uint8Array([0x82, 0x49, 0x83, 0x42]), 0, true);
  muxer.addVideoChunk(new Uint8Array([0x86, 0x01, 0x02]), 16667, false);
  muxer.addAudioChunk(new Uint8Array([0xf8, 0x11, 0x22]), 20000);

  const bytes = muxer.finalize();
  const ascii = new TextDecoder("latin1").decode(bytes);
  assert.ok(ascii.includes("V_VP9"), "contains V_VP9 video track");
  assert.ok(ascii.includes("A_OPUS"), "contains A_OPUS audio track");
  assert.ok(ascii.includes("OpusHead"), "embeds OpusHead CodecPrivate");
});

test("MiniWebmMuxer embeds Matroska Colour element (0x55B0: BT.2020 + HLG) when hdr is enabled", () => {
  const muxer = new MiniWebmMuxer({ width: 3840, height: 2160, fps: 60, hdr: true });
  muxer.addVideoChunk(new Uint8Array([0x82, 0x49, 0x83, 0x42]), 0, true);
  const bytes = Buffer.from(muxer.finalize());
  // Colour master element ID: 0x55 0xB0
  assert.ok(bytes.includes(Buffer.from([0x55, 0xb0])), "contains Colour master element");
  // TransferCharacteristics 0x55BA = 18 (0x12, ARIB STD-B67 HLG)
  assert.ok(bytes.includes(Buffer.from([0x55, 0xba, 0x81, 0x12])), "declares HLG transfer 18");
  // Primaries 0x55BB = 9 (0x09, ITU-R BT.2020)
  assert.ok(bytes.includes(Buffer.from([0x55, 0xbb, 0x81, 0x09])), "declares BT.2020 primaries 9");
});
