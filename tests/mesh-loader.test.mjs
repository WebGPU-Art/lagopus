import test from "node:test";
import assert from "node:assert/strict";
import {
  buildProceduralTorusKnot,
  parseGlbBuffer,
  parseGltfJson,
  parseObjText,
  parseStlBuffer,
  parsePlyBuffer,
} from "../runtime/mesh-loader.mjs";

test("procedural TorusKnot builds normalized vertices and monotonic area CDF", () => {
  const asset = buildProceduralTorusKnot(3, 5, 48, 12, 100.0);
  assert.ok(asset.vertexCount > 500);
  assert.ok(asset.triCount > 500);
  assert.equal(asset.vertexData.length, asset.vertexCount * 8);
  assert.equal(asset.triData.length, asset.sampledTriCount * 16);

  let prevCdf = 0;
  for (let i = 0; i < asset.sampledTriCount; i++) {
    const cdf = asset.triData[i * 16 + 15];
    assert.ok(cdf >= prevCdf, `CDF must be monotonic at ${i}`);
    prevCdf = cdf;
  }
  assert.equal(prevCdf, 1.0);
});

test("parseGlbBuffer handles interleaved byteStride and node TRS transform", () => {
  // 3 vertices interleaved with 24-byte stride (12 bytes pos + 12 bytes normal) + 3 uint16 indices
  const binBuf = new ArrayBuffer(3 * 24 + 8);
  const dv = new DataView(binBuf);
  const verts = [
    [0, 0, 0, 0, 0, 1],
    [2, 0, 0, 0, 0, 1],
    [0, 2, 0, 0, 0, 1],
  ];
  verts.forEach((v, i) => {
    const o = i * 24;
    for (let k = 0; k < 6; k++) dv.setFloat32(o + k * 4, v[k], true);
  });
  // uint16 indices at offset 72
  dv.setUint16(72, 0, true);
  dv.setUint16(74, 1, true);
  dv.setUint16(76, 2, true);

  const gltf = {
    asset: { version: "2.0" },
    scene: 0,
    scenes: [{ nodes: [0] }],
    nodes: [{ mesh: 0, translation: [10, 20, 30], scale: [2, 2, 2] }],
    meshes: [
      {
        primitives: [
          {
            attributes: { POSITION: 0, NORMAL: 1 },
            indices: 2,
            material: 0,
          },
        ],
      },
    ],
    materials: [{ pbrMetallicRoughness: { roughnessFactor: 0.35 } }],
    bufferViews: [
      { buffer: 0, byteOffset: 0, byteLength: 72, byteStride: 24 },
      { buffer: 0, byteOffset: 72, byteLength: 6 },
    ],
    accessors: [
      { bufferView: 0, byteOffset: 0, componentType: 5126, count: 3, type: "VEC3" },
      { bufferView: 0, byteOffset: 12, componentType: 5126, count: 3, type: "VEC3" },
      { bufferView: 1, byteOffset: 0, componentType: 5123, count: 3, type: "SCALAR" },
    ],
  };

  const jsonBytes = new TextEncoder().encode(JSON.stringify(gltf));
  const jsonPad = (4 - (jsonBytes.length % 4)) % 4;
  const jsonChunkLen = jsonBytes.length + jsonPad;
  const binChunkLen = binBuf.byteLength;
  const totalLen = 12 + 8 + jsonChunkLen + 8 + binChunkLen;

  const glb = new ArrayBuffer(totalLen);
  const gdv = new DataView(glb);
  gdv.setUint32(0, 0x46546c67, true);
  gdv.setUint32(4, 2, true);
  gdv.setUint32(8, totalLen, true);
  gdv.setUint32(12, jsonChunkLen, true);
  gdv.setUint32(16, 0x4e4f534a, true);
  new Uint8Array(glb, 20, jsonBytes.length).set(jsonBytes);
  for (let i = 0; i < jsonPad; i++) gdv.setUint8(20 + jsonBytes.length + i, 0x20);
  const binHeaderOff = 20 + jsonChunkLen;
  gdv.setUint32(binHeaderOff, binChunkLen, true);
  gdv.setUint32(binHeaderOff + 4, 0x004e4942, true);
  new Uint8Array(glb, binHeaderOff + 8, binChunkLen).set(new Uint8Array(binBuf));

  const asset = parseGlbBuffer(glb, 50.0, "interleaved.glb");
  assert.equal(asset.vertexCount, 3);
  assert.equal(asset.triCount, 1);
  assert.ok(Math.abs(asset.vertexData[7] - 0.35) < 1e-5, "roughnessFactor preserved");
  assert.equal(asset.triData[15], 1.0);
});

test("parseGltfJson decodes embedded base64 buffer", () => {
  const pos = new Float32Array([0, 0, 0, 1, 0, 0, 0, 1, 0]);
  const b64 = Buffer.from(pos.buffer).toString("base64");
  const gltf = {
    asset: { version: "2.0" },
    scene: 0,
    scenes: [{ nodes: [0] }],
    nodes: [{ mesh: 0 }],
    meshes: [{ primitives: [{ attributes: { POSITION: 0 } }] }],
    buffers: [{ uri: `data:application/octet-stream;base64,${b64}`, byteLength: pos.byteLength }],
    bufferViews: [{ buffer: 0, byteOffset: 0, byteLength: pos.byteLength }],
    accessors: [{ bufferView: 0, componentType: 5126, count: 3, type: "VEC3" }],
  };
  const asset = parseGltfJson(JSON.stringify(gltf), 60.0, "embedded.gltf");
  assert.equal(asset.vertexCount, 3);
  assert.equal(asset.triCount, 1);
});

test("parseObjText handles quads, negative indices, and auto normals", () => {
  const obj = `
    v 0 0 0
    v 1 0 0
    v 1 1 0
    v 0 1 0
    f -4 -3 -2 -1
  `;
  const asset = parseObjText(obj, 100.0, "quad.obj");
  assert.equal(asset.triCount, 2);
  // Auto-computed normal should point along +Z
  assert.ok(Math.abs(asset.vertexData[6] - 1.0) < 1e-4);
});

test("parseStlBuffer parses binary STL", () => {
  const buf = new ArrayBuffer(84 + 50);
  const dv = new DataView(buf);
  dv.setUint32(80, 1, true);
  // normal (0,0,1)
  dv.setFloat32(84, 0, true);
  dv.setFloat32(88, 0, true);
  dv.setFloat32(92, 1, true);
  // 3 vertices
  dv.setFloat32(96, 0, true); dv.setFloat32(100, 0, true); dv.setFloat32(104, 0, true);
  dv.setFloat32(108, 1, true); dv.setFloat32(112, 0, true); dv.setFloat32(116, 0, true);
  dv.setFloat32(120, 0, true); dv.setFloat32(124, 1, true); dv.setFloat32(128, 0, true);

  const asset = parseStlBuffer(buf, 80.0, "tri.stl");
  assert.equal(asset.triCount, 1);
  assert.equal(asset.vertexCount, 3);
});

test("parsePlyBuffer parses ASCII PLY mesh", () => {
  const ply = [
    "ply",
    "format ascii 1.0",
    "element vertex 4",
    "property float x",
    "property float y",
    "property float z",
    "element face 1",
    "property list uchar int vertex_indices",
    "end_header",
    "0 0 0",
    "1 0 0",
    "1 1 0",
    "0 1 0",
    "4 0 1 2 3",
  ].join("\n");
  const buf = new TextEncoder().encode(ply).buffer;
  const asset = parsePlyBuffer(buf, 80.0, "quad.ply");
  assert.equal(asset.vertexCount, 4);
  assert.equal(asset.triCount, 2);
});
