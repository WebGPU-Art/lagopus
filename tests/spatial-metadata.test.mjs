import test from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import {
  buildSpatialMediaBoxes,
  injectSpatialMetadataBuffer,
  injectSpatialMetadataFile,
  inspectSpatialMetadataBuffer,
  inspectSpatialMetadataFile,
} from "../scripts/spatial-metadata.mjs";
import {
  PLATFORM_PRESETS,
  buildHevcEncodeArgs,
  resolvePlatformPreset,
} from "../scripts/platform-presets.mjs";

test("resolvePlatformPreset & buildHevcEncodeArgs cover streaming platforms and 10-bit HLG HDR", () => {
  const ytvr = resolvePlatformPreset("ytvr");
  assert.equal(ytvr.id, "youtube-vr");
  assert.equal(ytvr.fps, 60);
  assert.equal(ytvr.bitDepth, 10);

  const shorts = resolvePlatformPreset("xiaohongshu");
  assert.equal(shorts.id, "shorts");
  assert.equal(shorts.width, 2160);
  assert.equal(shorts.height, 3840);
  assert.equal(shorts.ssaa, 4);

  const bili = resolvePlatformPreset("bilibili");
  assert.equal(bili.id, "bilibili-4k");
  assert.equal(bili.fps, 60);

  const hdrArgs = buildHevcEncodeArgs({ targetW: 3840, targetH: 2160, fps: 60, bitrateMbps: 55, hdr: true });
  assert.ok(hdrArgs.includes("main10"));
  assert.ok(hdrArgs.includes("bt2020"));
  assert.ok(hdrArgs.includes("arib-std-b67"));
  assert.ok(hdrArgs.includes("bt2020nc"));
  assert.ok(Object.keys(PLATFORM_PRESETS).length >= 7);

  // Verify captureFps override stamps frame indices at capture clock (1/30) while encoding CFR at preset fps (60)
  const overrideArgs = buildHevcEncodeArgs({
    targetW: 3840,
    targetH: 1920,
    fps: 60,
    captureFps: 30,
    exactFramePts: true,
  });
  const vfIdx = overrideArgs.indexOf("-vf");
  assert.ok(vfIdx >= 0 && overrideArgs[vfIdx + 1].startsWith("settb=1/30,setpts=N"));
  const rIdx = overrideArgs.indexOf("-r");
  assert.equal(overrideArgs[rIdx + 1], "60");
});

function buildSyntheticFaststartMp4({ codecTag = "hvc1", chunkOffsets = [512, 640] } = {}) {
  const box = (type, payload) => {
    const b = Buffer.alloc(8 + payload.length);
    b.writeUInt32BE(b.length, 0);
    b.write(type, 4, 4, "ascii");
    payload.copy(b, 8);
    return b;
  };
  const fullBox = (type, body) => {
    const b = Buffer.alloc(12 + body.length);
    b.writeUInt32BE(b.length, 0);
    b.write(type, 4, 4, "ascii");
    b.writeUInt32BE(0, 8);
    body.copy(b, 12);
    return b;
  };

  const ftyp = box("ftyp", Buffer.from("isom\x00\x00\x02\x00isommp41", "binary"));
  const hdlrBody = Buffer.alloc(20);
  hdlrBody.write("vide", 4, 4, "ascii");
  const hdlr = fullBox("hdlr", hdlrBody);

  // VisualSampleEntry: 78 fixed bytes + dummy hvcC child box
  const fixed78 = Buffer.alloc(78);
  fixed78.writeUInt16BE(1, 6); // data_reference_index
  fixed78.writeUInt16BE(4096, 24); // width
  fixed78.writeUInt16BE(2048, 26); // height
  const hvcc = box("hvcC", Buffer.from([1, 2, 3, 4]));
  const sampleEntry = box(codecTag, Buffer.concat([fixed78, hvcc]));

  const stsdHeader = Buffer.alloc(4);
  stsdHeader.writeUInt32BE(1, 0); // entry_count = 1
  const stsd = fullBox("stsd", Buffer.concat([stsdHeader, sampleEntry]));

  const stcoBody = Buffer.alloc(4 + chunkOffsets.length * 4);
  stcoBody.writeUInt32BE(chunkOffsets.length, 0);
  chunkOffsets.forEach((off, idx) => stcoBody.writeUInt32BE(off, 4 + idx * 4));
  const stco = fullBox("stco", stcoBody);

  const stbl = box("stbl", Buffer.concat([stsd, stco]));
  const minf = box("minf", stbl);
  const mdia = box("mdia", Buffer.concat([hdlr, minf]));
  const trak = box("trak", mdia);
  const moov = box("moov", trak);
  const mdat = box("mdat", Buffer.alloc(128, 0xaa));
  return Buffer.concat([ftyp, moov, mdat]);
}

test("injectSpatialMetadataBuffer injects VR180/VR360 boxes and shifts faststart stco offsets without external binaries", () => {
  const raw = buildSyntheticFaststartMp4({ chunkOffsets: [400, 480] });
  const injected180 = injectSpatialMetadataBuffer(raw, { mode: "vr180" });
  const delta = injected180.length - raw.length;
  assert.ok(delta > 80);

  const info180 = inspectSpatialMetadataBuffer(injected180);
  assert.equal(info180.hasSt3d, true);
  assert.equal(info180.stereoMode, "left-right");
  assert.equal(info180.hasSv3d, true);
  assert.equal(info180.projection, "vr180-half-equirectangular");

  // Idempotent re-injection adds 0 bytes
  const again = injectSpatialMetadataBuffer(injected180, { mode: "vr180" });
  assert.equal(again.length, injected180.length);

  // Verify stco chunk offsets were shifted forward by exact +delta
  const stcoPos = injected180.indexOf(Buffer.from("stco", "ascii")) - 4;
  assert.ok(stcoPos > 0);
  assert.equal(injected180.readUInt32BE(stcoPos + 16), 400 + delta);
  assert.equal(injected180.readUInt32BE(stcoPos + 20), 480 + delta);

  const injected360 = injectSpatialMetadataBuffer(injected180, { mode: "vr360" });
  const info360 = inspectSpatialMetadataBuffer(injected360);
  assert.equal(info360.stereoMode, "top-bottom");
  assert.equal(info360.projection, "vr360-equirectangular");

  // Also test streaming fd-based injectSpatialMetadataFile & inspectSpatialMetadataFile without external binaries
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "lagopus-fd-spatial-"));
  try {
    const filePath = path.join(tmpDir, "synthetic.mp4");
    fs.writeFileSync(filePath, raw);
    const fdRes = injectSpatialMetadataFile(filePath, filePath, { mode: "vr180" });
    assert.equal(fdRes.deltaBytes, delta);
    const fdInfo = inspectSpatialMetadataFile(filePath);
    assert.equal(fdInfo.hasSt3d, true);
    assert.equal(fdInfo.stereoMode, "left-right");
    assert.equal(fdInfo.projection, "vr180-half-equirectangular");
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});
test("buildSpatialMediaBoxes generates valid st3d + sv3d boxes for VR180 and VR360", () => {
  const vr180 = buildSpatialMediaBoxes({ mode: "vr180" });
  assert.equal(vr180.toString("ascii", 4, 8), "st3d");
  assert.equal(vr180.readUInt32BE(0), 13);
  assert.equal(vr180.readUInt8(12), 2); // left-right
  assert.equal(vr180.toString("ascii", 17, 21), "sv3d");

  const vr360 = buildSpatialMediaBoxes({ mode: "vr360" });
  assert.equal(vr360.readUInt8(12), 1); // top-bottom

  const spatialRect = buildSpatialMediaBoxes({ mode: "spatial" });
  assert.equal(spatialRect.length, 13);
  assert.equal(spatialRect.toString("ascii", 4, 8), "st3d");
  assert.equal(spatialRect.readUInt8(12), 2); // left-right, no sv3d!
});

const hasFfmpeg =
  spawnSync("ffmpeg", ["-version"], { encoding: "utf8" }).status === 0 &&
  spawnSync("ffprobe", ["-version"], { encoding: "utf8" }).status === 0;

test(
  "injectSpatialMetadataFile passes FFmpeg full stream decode + ffprobe Spherical/Stereo3D verification",
  { skip: !hasFfmpeg },
  () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "lagopus-spatial-test-"));
    try {
      const mp4Path = path.join(tmpDir, "sample.mp4");
      const vCodec = process.platform === "darwin" ? ["hevc_videotoolbox", "-tag:v", "hvc1"] : ["mpeg4"];
      const gen = spawnSync(
        "ffmpeg",
        [
          "-hide_banner",
          "-y",
          "-f",
          "lavfi",
          "-i",
          "testsrc=size=320x160:rate=30:duration=0.4",
          "-f",
          "lavfi",
          "-i",
          "sine=frequency=440:duration=0.4",
          "-c:v",
          ...vCodec,
          "-b:v",
          "2M",
          "-c:a",
          "aac",
          "-movflags",
          "+faststart",
          mp4Path,
        ],
        { encoding: "utf8" }
      );
      assert.equal(gen.status, 0, gen.stderr);

      // 1. Inject VR180 metadata
      const res1 = injectSpatialMetadataFile(mp4Path, mp4Path, { mode: "vr180" });
      assert.ok(res1.deltaBytes > 80);

      const info1 = inspectSpatialMetadataBuffer(fs.readFileSync(mp4Path));
      assert.equal(info1.hasSt3d, true);
      assert.equal(info1.stereoMode, "left-right");
      assert.equal(info1.hasSv3d, true);
      assert.equal(info1.projection, "vr180-half-equirectangular");

      // Verify idempotency
      const resIdem = injectSpatialMetadataFile(mp4Path, mp4Path, { mode: "vr180" });
      assert.equal(resIdem.deltaBytes, 0);

      // Verify FFmpeg decodes both video and audio streams with 0 errors
      const dec = spawnSync("ffmpeg", ["-v", "error", "-i", mp4Path, "-f", "null", "-"], { encoding: "utf8" });
      assert.equal(dec.status, 0, dec.stderr);
      assert.equal(dec.stderr.trim(), "");

      // Verify ffprobe recognizes Stereo 3D and Spherical Mapping side_data
      const probe = spawnSync("ffprobe", ["-hide_banner", "-show_streams", mp4Path], { encoding: "utf8" });
      assert.equal(probe.status, 0);
      assert.match(probe.stdout, /side_data_type=Stereo 3D/);
      assert.match(probe.stdout, /type=side by side/);
      assert.match(probe.stdout, /side_data_type=Spherical Mapping/);
      assert.match(probe.stdout, /projection=tiled equirectangular/);

      // 2. Replace with VR360 Over-Under metadata
      injectSpatialMetadataFile(mp4Path, mp4Path, { mode: "vr360" });
      const info2 = inspectSpatialMetadataBuffer(fs.readFileSync(mp4Path));
      assert.equal(info2.stereoMode, "top-bottom");
      assert.equal(info2.projection, "vr360-equirectangular");

      const probe360 = spawnSync("ffprobe", ["-hide_banner", "-show_streams", mp4Path], { encoding: "utf8" });
      assert.match(probe360.stdout, /type=top and bottom/);
      assert.match(probe360.stdout, /projection=equirectangular/);
    } finally {
      fs.rmSync(tmpDir, { recursive: true, force: true });
    }
  }
);
