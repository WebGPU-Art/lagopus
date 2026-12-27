#!/usr/bin/env node
// Zero-Dependency ISO-BMFF (MP4 / MOV) Google Spatial Media v2 (st3d + sv3d) Metadata Injector & Inspector
// Injects official YouTube VR / Meta Quest / DeoVR / VLC / FFmpeg spatial video boxes:
//   - st3d (Stereoscopic 3D Video Box): left-right (2) for VR180 SBS, top-bottom (1) for VR360 OU, mono (0)
//   - sv3d (Spherical Video V2 Box): svhd + proj (prhd + equi with 0.25/0.25 180° bounds for VR180, 0/0 360° for VR360)
// Safely updates ancestor box sizes and shifts all stco / co64 chunk offsets when moov precedes mdat (+faststart).
//
// CLI Usage:
//   node scripts/spatial-metadata.mjs --mode vr180 <input.mp4> [output.mp4]
//   node scripts/spatial-metadata.mjs --mode vr360 <input.mp4> [output.mp4]
//   node scripts/spatial-metadata.mjs --inspect <file.mp4>
//   node scripts/spatial-metadata.mjs --batch-exports [exportsDir]

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const VISUAL_SAMPLE_ENTRIES = new Set([
  "avc1",
  "avc3",
  "hvc1",
  "hev1",
  "vp09",
  "vp08",
  "av01",
  "mp4v",
  "encv",
]);

export const STEREO_MODES = {
  mono: 0,
  "top-bottom": 1,
  "left-right": 2,
};

function makeBox(type, payload) {
  const out = Buffer.allocUnsafe(8 + payload.length);
  out.writeUInt32BE(out.length, 0);
  out.write(type, 4, 4, "ascii");
  payload.copy(out, 8);
  return out;
}

function makeFullBox(type, version, flags, body) {
  const out = Buffer.allocUnsafe(12 + body.length);
  out.writeUInt32BE(out.length, 0);
  out.write(type, 4, 4, "ascii");
  out.writeUInt32BE(((version & 0xff) << 24) | (flags & 0xffffff), 8);
  body.copy(out, 12);
  return out;
}

/**
 * Build `st3d` + `sv3d` boxes conforming to Google Spatial Media RFC v2.1.
 * @param {object} opts
 * @param {"vr180"|"vr360"|"360-mono"} [opts.mode="vr180"]
 * @param {"left-right"|"top-bottom"|"mono"} [opts.stereo]
 * @param {number} [opts.yawDeg=0]
 * @param {number} [opts.pitchDeg=0]
 * @param {number} [opts.rollDeg=0]
 * @returns {Buffer}
 */
export function buildSpatialMediaBoxes({
  mode = "vr180",
  stereo = mode === "vr180" || mode === "spatial" || mode === "sbs-rectilinear"
    ? "left-right"
    : mode === "vr360"
      ? "top-bottom"
      : "mono",
  yawDeg = 0,
  pitchDeg = 0,
  rollDeg = 0,
  metadataSource = "Lagopus WebGPU Spatial Media v2",
} = {}) {
  const stereoCode = STEREO_MODES[stereo];
  if (stereoCode === undefined) {
    throw new Error(`Unsupported stereo mode "${stereo}"`);
  }

  // 1. st3d FullBox (13 bytes)
  const st3dBody = Buffer.from([stereoCode]);
  const st3d = makeFullBox("st3d", 0, 0, st3dBody);

  // Rectilinear Side-by-Side 3D (`spatial`): emit ONLY `st3d` without spherical `sv3d` projection!
  if (mode === "spatial" || mode === "sbs-rectilinear") {
    return st3d;
  }

  // 2. sv3d Container Box -> svhd + proj(prhd + equi)
  const srcBytes = Buffer.from(`${metadataSource}\0`, "utf8");
  const svhd = makeFullBox("svhd", 0, 0, srcBytes);

  const prhdBody = Buffer.allocUnsafe(12);
  prhdBody.writeInt32BE(Math.round(yawDeg * 65536), 0);
  prhdBody.writeInt32BE(Math.round(pitchDeg * 65536), 4);
  prhdBody.writeInt32BE(Math.round(rollDeg * 65536), 8);
  const prhd = makeFullBox("prhd", 0, 0, prhdBody);

  // 0.32 unsigned fixed-point crop bounds on full 360°x180° equirectangular sphere:
  // VR180 crops 25% (90°) from left and 25% (90°) from right => 0x40000000 each, leaving central 180°x180°.
  const isHalf180 = mode === "vr180";
  const cropLR = isHalf180 ? 0x40000000 : 0;
  const equiBody = Buffer.allocUnsafe(16);
  equiBody.writeUInt32BE(0, 0); // top
  equiBody.writeUInt32BE(0, 4); // bottom
  equiBody.writeUInt32BE(cropLR, 8); // left
  equiBody.writeUInt32BE(cropLR, 12); // right
  const equi = makeFullBox("equi", 0, 0, equiBody);

  const proj = makeBox("proj", Buffer.concat([prhd, equi]));
  const sv3d = makeBox("sv3d", Buffer.concat([svhd, proj]));

  return Buffer.concat([st3d, sv3d]);
}

function parseBoxes(buf, start = 0, end = buf.length) {
  const boxes = [];
  let pos = start;
  while (pos + 8 <= end) {
    const size32 = buf.readUInt32BE(pos);
    const type = buf.toString("ascii", pos + 4, pos + 8);
    let headerLen = 8;
    let boxSize = size32;
    if (size32 === 1) {
      if (pos + 16 > end) break;
      headerLen = 16;
      boxSize = Number(buf.readBigUInt64BE(pos + 8));
    } else if (size32 === 0) {
      boxSize = end - pos;
    }
    if (boxSize < headerLen || pos + boxSize > end) {
      throw new Error(`Malformed ISO-BMFF box "${type}" at offset ${pos} (size=${boxSize}, end=${end})`);
    }
    boxes.push({
      type,
      start: pos,
      end: pos + boxSize,
      headerLen,
      bodyStart: pos + headerLen,
      size: boxSize,
    });
    pos += boxSize;
  }
  return boxes;
}

function getTrackHandlerType(buf, trakBox) {
  for (const child of parseBoxes(buf, trakBox.bodyStart, trakBox.end)) {
    if (child.type === "mdia") {
      for (const mchild of parseBoxes(buf, child.bodyStart, child.end)) {
        if (mchild.type === "hdlr" && mchild.size >= mchild.headerLen + 12) {
          return buf.toString("ascii", mchild.bodyStart + 8, mchild.bodyStart + 12);
        }
      }
    }
  }
  return "";
}

function injectIntoSampleEntry(buf, entryBox, spatialBoxes) {
  // VisualSampleEntry fixed fields = 78 bytes after box header
  const childStart = entryBox.bodyStart + 78;
  if (childStart > entryBox.end) {
    throw new Error(`VisualSampleEntry "${entryBox.type}" is too short (${entryBox.size} bytes)`);
  }
  const fixedPrefix = buf.subarray(entryBox.bodyStart, childStart);
  const keptChildren = [];
  for (const child of parseBoxes(buf, childStart, entryBox.end)) {
    if (child.type !== "st3d" && child.type !== "sv3d") {
      keptChildren.push(buf.subarray(child.start, child.end));
    }
  }
  return makeBox(entryBox.type, Buffer.concat([fixedPrefix, ...keptChildren, spatialBoxes]));
}

function shiftStblOffsets(buf, stblBox, moovEndThreshold, delta, forceCo64 = false) {
  let overflowed = false;
  const parts = [];
  for (const child of parseBoxes(buf, stblBox.bodyStart, stblBox.end)) {
    if (child.type === "stco") {
      const verFlags = buf.readUInt32BE(child.bodyStart);
      const count = buf.readUInt32BE(child.bodyStart + 4);
      if (!forceCo64) {
        const body = Buffer.allocUnsafe(8 + count * 4);
        body.writeUInt32BE(verFlags, 0);
        body.writeUInt32BE(count, 4);
        for (let i = 0; i < count; i++) {
          const oldOff = buf.readUInt32BE(child.bodyStart + 8 + i * 4);
          const nextOff = oldOff >= moovEndThreshold ? oldOff + delta : oldOff;
          if (nextOff > 0xffffffff || nextOff < 0) {
            overflowed = true;
            break;
          }
          body.writeUInt32BE(nextOff >>> 0, 8 + i * 4);
        }
        if (!overflowed) {
          parts.push(makeBox("stco", body));
          continue;
        }
      }
      // Upgrade stco -> co64 for >4GB files
      const body64 = Buffer.allocUnsafe(8 + count * 8);
      body64.writeUInt32BE(verFlags, 0);
      body64.writeUInt32BE(count, 4);
      for (let i = 0; i < count; i++) {
        const oldOff = buf.readUInt32BE(child.bodyStart + 8 + i * 4);
        const nextOff = oldOff >= moovEndThreshold ? BigInt(oldOff) + BigInt(delta) : BigInt(oldOff);
        body64.writeBigUInt64BE(nextOff, 8 + i * 8);
      }
      parts.push(makeBox("co64", body64));
    } else if (child.type === "co64") {
      const verFlags = buf.readUInt32BE(child.bodyStart);
      const count = buf.readUInt32BE(child.bodyStart + 4);
      const body64 = Buffer.allocUnsafe(8 + count * 8);
      body64.writeUInt32BE(verFlags, 0);
      body64.writeUInt32BE(count, 4);
      for (let i = 0; i < count; i++) {
        const oldOff = buf.readBigUInt64BE(child.bodyStart + 8 + i * 8);
        const nextOff = oldOff >= BigInt(moovEndThreshold) ? oldOff + BigInt(delta) : oldOff;
        body64.writeBigUInt64BE(nextOff, 8 + i * 8);
      }
      parts.push(makeBox("co64", body64));
    } else {
      parts.push(buf.subarray(child.start, child.end));
    }
  }
  return { box: makeBox("stbl", Buffer.concat(parts)), upgradedToCo64: overflowed };
}

function rebuildMoovWithSpatialAndOffsets(
  origBuf,
  moovBox,
  spatialBoxes,
  delta,
  forceCo64 = false,
  moovEndThreshold = moovBox.end
) {
  let videoInjected = false;
  let upgradedAny = false;
  const moovChildren = [];

  for (const trak of parseBoxes(origBuf, moovBox.bodyStart, moovBox.end)) {
    if (trak.type !== "trak") {
      moovChildren.push(origBuf.subarray(trak.start, trak.end));
      continue;
    }
    const isVideo = !videoInjected && getTrackHandlerType(origBuf, trak) === "vide";
    const trakChildren = [];

    for (const tchild of parseBoxes(origBuf, trak.bodyStart, trak.end)) {
      if (tchild.type !== "mdia") {
        trakChildren.push(origBuf.subarray(tchild.start, tchild.end));
        continue;
      }
      const mdiaChildren = [];
      for (const mchild of parseBoxes(origBuf, tchild.bodyStart, tchild.end)) {
        if (mchild.type !== "minf") {
          mdiaChildren.push(origBuf.subarray(mchild.start, mchild.end));
          continue;
        }
        const minfChildren = [];
        for (const nchild of parseBoxes(origBuf, mchild.bodyStart, mchild.end)) {
          if (nchild.type !== "stbl") {
            minfChildren.push(origBuf.subarray(nchild.start, nchild.end));
            continue;
          }

          // First rebuild stsd if this is the primary video track
          let workingStblBuf = origBuf;
          let workingStblBox = nchild;
          if (isVideo) {
            const stblParts = [];
            for (const schild of parseBoxes(origBuf, nchild.bodyStart, nchild.end)) {
              if (schild.type === "stsd") {
                const verFlagsEntryCount = origBuf.subarray(schild.bodyStart, schild.bodyStart + 8);
                const entries = parseBoxes(origBuf, schild.bodyStart + 8, schild.end);
                const rebuiltEntries = entries.map((ent, idx) => {
                  if (idx === 0 && VISUAL_SAMPLE_ENTRIES.has(ent.type)) {
                    videoInjected = true;
                    return injectIntoSampleEntry(origBuf, ent, spatialBoxes);
                  }
                  return origBuf.subarray(ent.start, ent.end);
                });
                stblParts.push(makeBox("stsd", Buffer.concat([verFlagsEntryCount, ...rebuiltEntries])));
              } else {
                stblParts.push(origBuf.subarray(schild.start, schild.end));
              }
            }
            workingStblBuf = makeBox("stbl", Buffer.concat(stblParts));
            workingStblBox = {
              type: "stbl",
              start: 0,
              end: workingStblBuf.length,
              headerLen: 8,
              bodyStart: 8,
              size: workingStblBuf.length,
            };
          }

          if (delta !== 0 || forceCo64) {
            const shifted = shiftStblOffsets(workingStblBuf, workingStblBox, moovEndThreshold, delta, forceCo64);
            if (shifted.upgradedToCo64) upgradedAny = true;
            minfChildren.push(shifted.box);
          } else {
            minfChildren.push(workingStblBuf.subarray(workingStblBox.start, workingStblBox.end));
          }
        }
        mdiaChildren.push(makeBox("minf", Buffer.concat(minfChildren)));
      }
      trakChildren.push(makeBox("mdia", Buffer.concat(mdiaChildren)));
    }
    moovChildren.push(makeBox("trak", Buffer.concat(trakChildren)));
  }

  if (!videoInjected) {
    throw new Error("No supported visual sample entry (hvc1/hev1/avc1/vp09/av01) found in MP4/MOV video track.");
  }
  return { moov: makeBox("moov", Buffer.concat(moovChildren)), upgradedAny };
}

function buildUpdatedMoov(moovSliceBuf, moovHeaderLen, origMoovSize, origMoovFileEnd, hasMdatAfterMoov, options) {
  const spatialBoxes = buildSpatialMediaBoxes(options);
  const localMoovBox = {
    type: "moov",
    start: 0,
    end: moovSliceBuf.length,
    headerLen: moovHeaderLen,
    bodyStart: moovHeaderLen,
    size: moovSliceBuf.length,
  };
  const pass1 = rebuildMoovWithSpatialAndOffsets(
    moovSliceBuf,
    localMoovBox,
    spatialBoxes,
    0,
    false,
    origMoovFileEnd
  );
  let finalMoov = pass1.moov;

  if (hasMdatAfterMoov) {
    const delta1 = pass1.moov.length - origMoovSize;
    if (delta1 !== 0) {
      const pass2 = rebuildMoovWithSpatialAndOffsets(
        moovSliceBuf,
        localMoovBox,
        spatialBoxes,
        delta1,
        false,
        origMoovFileEnd
      );
      finalMoov = pass2.moov;
      if (pass2.upgradedAny) {
        const delta2 = pass2.moov.length - origMoovSize;
        const pass3 = rebuildMoovWithSpatialAndOffsets(
          moovSliceBuf,
          localMoovBox,
          spatialBoxes,
          delta2,
          true,
          origMoovFileEnd
        );
        finalMoov = pass3.moov;
      }
    }
  }
  return finalMoov;
}

function scanTopLevelBoxesFd(fd, fileSize) {
  const boxes = [];
  const hdr = Buffer.allocUnsafe(16);
  let pos = 0;
  while (pos + 8 <= fileSize) {
    const got = fs.readSync(fd, hdr, 0, Math.min(16, fileSize - pos), pos);
    if (got < 8) break;
    const size32 = hdr.readUInt32BE(0);
    const type = hdr.toString("ascii", 4, 8);
    let headerLen = 8;
    let boxSize = size32;
    if (size32 === 1) {
      if (got < 16) throw new Error(`Truncated 64-bit box header "${type}" at offset ${pos}`);
      headerLen = 16;
      boxSize = Number(hdr.readBigUInt64BE(8));
    } else if (size32 === 0) {
      boxSize = fileSize - pos;
    }
    if (boxSize < headerLen || pos + boxSize > fileSize) {
      throw new Error(`Malformed ISO-BMFF box "${type}" at offset ${pos} (size=${boxSize}, fileSize=${fileSize})`);
    }
    boxes.push({
      type,
      start: pos,
      end: pos + boxSize,
      headerLen,
      bodyStart: pos + headerLen,
      size: boxSize,
    });
    pos += boxSize;
  }
  return boxes;
}

/**
 * Inject `st3d` and `sv3d` spatial metadata into an MP4/MOV Buffer in memory.
 */
export function injectSpatialMetadataBuffer(inputBuf, options = {}) {
  const topBoxes = parseBoxes(inputBuf, 0, inputBuf.length);
  const moovBox = topBoxes.find((b) => b.type === "moov");
  if (!moovBox) {
    throw new Error("Invalid MP4/MOV file: top-level 'moov' atom not found.");
  }
  const hasMdatAfterMoov = topBoxes.some((b) => b.type === "mdat" && b.start >= moovBox.end);
  const moovSlice = inputBuf.subarray(moovBox.start, moovBox.end);
  const finalMoov = buildUpdatedMoov(
    moovSlice,
    moovBox.headerLen,
    moovBox.size,
    moovBox.end,
    hasMdatAfterMoov,
    options
  );
  const outChunks = topBoxes.map((b) => (b.type === "moov" ? finalMoov : inputBuf.subarray(b.start, b.end)));
  return Buffer.concat(outChunks);
}

/**
 * Inject VR180 / VR360 spatial metadata into an MP4 file on disk via streaming chunked I/O.
 * Reads only the `moov` atom into memory so multi-gigabyte (>2 GiB) 8K VR masters never hit Node Buffer limits.
 */
export function injectSpatialMetadataFile(inputPath, outputPath = inputPath, options = {}) {
  const absIn = path.resolve(inputPath);
  const absOut = path.resolve(outputPath);
  const tmpOut = `${absOut}.spatial-tmp-${process.pid}-${Date.now()}`;
  let inFd = null;
  let outFd = null;

  try {
    inFd = fs.openSync(absIn, "r");
    const inSize = fs.fstatSync(inFd).size;
    const topBoxes = scanTopLevelBoxesFd(inFd, inSize);
    const moovBox = topBoxes.find((b) => b.type === "moov");
    if (!moovBox) {
      throw new Error(`Invalid MP4/MOV file (${inputPath}): top-level 'moov' atom not found.`);
    }
    if (moovBox.size > 0x7fffffff) {
      throw new Error(`MP4 'moov' atom exceeds 2 GiB (${moovBox.size} bytes)`);
    }

    const moovBuf = Buffer.allocUnsafe(moovBox.size);
    const readMoov = fs.readSync(inFd, moovBuf, 0, moovBox.size, moovBox.start);
    if (readMoov !== moovBox.size) {
      throw new Error(`Short read on 'moov' atom (${readMoov} / ${moovBox.size})`);
    }

    const hasMdatAfterMoov = topBoxes.some((b) => b.type === "mdat" && b.start >= moovBox.end);
    const finalMoov = buildUpdatedMoov(
      moovBuf,
      moovBox.headerLen,
      moovBox.size,
      moovBox.end,
      hasMdatAfterMoov,
      options
    );

    outFd = fs.openSync(tmpOut, "w");
    const copyBuf = Buffer.allocUnsafe(4 * 1024 * 1024); // 4 MiB streaming buffer
    let totalWritten = 0;

    for (const b of topBoxes) {
      if (b.type === "moov") {
        fs.writeSync(outFd, finalMoov, 0, finalMoov.length);
        totalWritten += finalMoov.length;
      } else {
        let pos = b.start;
        while (pos < b.end) {
          const toRead = Math.min(copyBuf.length, b.end - pos);
          const n = fs.readSync(inFd, copyBuf, 0, toRead, pos);
          if (n <= 0) throw new Error(`Unexpected EOF copying "${b.type}" at offset ${pos}`);
          fs.writeSync(outFd, copyBuf, 0, n);
          pos += n;
          totalWritten += n;
        }
      }
    }

    fs.closeSync(outFd);
    outFd = null;
    fs.closeSync(inFd);
    inFd = null;

    fs.renameSync(tmpOut, absOut);
    return { bytes: totalWritten, deltaBytes: totalWritten - inSize };
  } catch (err) {
    if (outFd !== null) {
      try { fs.closeSync(outFd); } catch (_e) {}
    }
    if (inFd !== null) {
      try { fs.closeSync(inFd); } catch (_e) {}
    }
    try {
      if (fs.existsSync(tmpOut)) fs.unlinkSync(tmpOut);
    } catch (_e) {}
    throw err;
  }
}

/**
 * Inspect `st3d` and `sv3d` metadata on disk by reading only the `moov` atom (supports >2 GiB MP4 files).
 */
export function inspectSpatialMetadataFile(filePath) {
  const fd = fs.openSync(filePath, "r");
  try {
    const fileSize = fs.fstatSync(fd).size;
    const topBoxes = scanTopLevelBoxesFd(fd, fileSize);
    const moovBox = topBoxes.find((b) => b.type === "moov");
    if (!moovBox || moovBox.size > 0x7fffffff) {
      return { hasSt3d: false, hasSv3d: false };
    }
    const moovBuf = Buffer.allocUnsafe(moovBox.size);
    fs.readSync(fd, moovBuf, 0, moovBox.size, moovBox.start);
    return inspectSpatialMetadataBuffer(moovBuf);
  } finally {
    fs.closeSync(fd);
  }
}

/**
 * Inspect `st3d` and `sv3d` metadata inside an MP4/MOV Buffer.
 */
export function inspectSpatialMetadataBuffer(buf) {
  const topBoxes = parseBoxes(buf, 0, buf.length);
  const moov = topBoxes.find((b) => b.type === "moov");
  if (!moov) return { hasSt3d: false, hasSv3d: false };

  for (const trak of parseBoxes(buf, moov.bodyStart, moov.end)) {
    if (trak.type !== "trak" || getTrackHandlerType(buf, trak) !== "vide") continue;
    for (const tchild of parseBoxes(buf, trak.bodyStart, trak.end)) {
      if (tchild.type !== "mdia") continue;
      for (const mchild of parseBoxes(buf, tchild.bodyStart, tchild.end)) {
        if (mchild.type !== "minf") continue;
        for (const nchild of parseBoxes(buf, mchild.bodyStart, mchild.end)) {
          if (nchild.type !== "stbl") continue;
          for (const schild of parseBoxes(buf, nchild.bodyStart, nchild.end)) {
            if (schild.type !== "stsd") continue;
            const entries = parseBoxes(buf, schild.bodyStart + 8, schild.end);
            if (entries.length === 0) continue;
            const ent = entries[0];
            if (!VISUAL_SAMPLE_ENTRIES.has(ent.type) || ent.bodyStart + 78 > ent.end) continue;
            const result = { codecTag: ent.type, hasSt3d: false, stereoMode: null, hasSv3d: false, projection: null };
            for (const c of parseBoxes(buf, ent.bodyStart + 78, ent.end)) {
              if (c.type === "st3d" && c.size >= 13) {
                result.hasSt3d = true;
                const code = buf.readUInt8(c.bodyStart + 4);
                result.stereoMode = code === 2 ? "left-right" : code === 1 ? "top-bottom" : "mono";
              } else if (c.type === "sv3d") {
                result.hasSv3d = true;
                for (const sc of parseBoxes(buf, c.bodyStart, c.end)) {
                  if (sc.type === "proj") {
                    for (const pc of parseBoxes(buf, sc.bodyStart, sc.end)) {
                      if (pc.type === "equi" && pc.size >= 28) {
                        const left = buf.readUInt32BE(pc.bodyStart + 12);
                        const right = buf.readUInt32BE(pc.bodyStart + 16);
                        result.projection =
                          left === 0x40000000 && right === 0x40000000
                            ? "vr180-half-equirectangular"
                            : "vr360-equirectangular";
                        result.bounds = {
                          top: buf.readUInt32BE(pc.bodyStart + 4),
                          bottom: buf.readUInt32BE(pc.bodyStart + 8),
                          left,
                          right,
                        };
                      }
                    }
                  }
                }
              }
            }
            return result;
          }
        }
      }
    }
  }
  return { hasSt3d: false, hasSv3d: false };
}

function collectVrMp4Files(dir) {
  const results = [];
  if (!fs.existsSync(dir)) return results;
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      results.push(...collectVrMp4Files(full));
    } else if (entry.isFile() && entry.name.toLowerCase().endsWith(".mp4")) {
      if (entry.name.includes("_180_LR") || entry.name.includes("vr180")) {
        results.push({ path: full, mode: "vr180" });
      } else if (entry.name.includes("_360_TB") || entry.name.includes("vr360")) {
        results.push({ path: full, mode: "vr360" });
      }
    }
  }
  return results;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  if (args.length === 0 || args.includes("-h") || args.includes("--help")) {
    console.log(`Lagopus ISO-BMFF Spatial Media Metadata Injector (YouTube VR / Quest / DeoVR / Spatial 3D)
Usage:
  node scripts/spatial-metadata.mjs --mode <vr180|vr360|spatial|360-mono> <input.mp4> [output.mp4]
  node scripts/spatial-metadata.mjs --inspect <file.mp4>
  node scripts/spatial-metadata.mjs --batch-exports [exportsDir]`);
    process.exit(0);
  }

  if (args[0] === "--inspect" && args[1]) {
    const info = inspectSpatialMetadataFile(args[1]);
    console.log(JSON.stringify(info, null, 2));
    process.exit(0);
  }

  if (args[0] === "--batch-exports") {
    const targetDir = path.resolve(args[1] || "exports");
    const items = collectVrMp4Files(targetDir);
    console.log(`Injecting st3d + sv3d Spatial Media metadata into ${items.length} VR MP4 files in ${targetDir}...`);
    for (const item of items) {
      const res = injectSpatialMetadataFile(item.path, item.path, { mode: item.mode });
      console.log(`  ✓ [${item.mode.toUpperCase()}] ${path.relative(targetDir, item.path)} (+${res.deltaBytes}B)`);
    }
    process.exit(0);
  }

  let mode = "vr180";
  const positional = [];
  for (let i = 0; i < args.length; i++) {
    if (args[i] === "--mode" && args[i + 1]) {
      mode = args[++i].toLowerCase();
    } else if (!args[i].startsWith("-")) {
      positional.push(args[i]);
    }
  }
  const input = positional[0];
  if (!input || !fs.existsSync(input)) {
    console.error(`Input file not found: ${input || "(missing)"}`);
    process.exit(1);
  }
  const output = positional[1] || input;
  const res = injectSpatialMetadataFile(input, output, { mode });
  const boxDesc = mode === "spatial" || mode === "sbs-rectilinear" ? "st3d rectilinear SBS" : "st3d + sv3d";
  console.log(`✓ Injected ${mode.toUpperCase()} Spatial Media metadata (${boxDesc}, +${res.deltaBytes}B): ${output}`);
}
