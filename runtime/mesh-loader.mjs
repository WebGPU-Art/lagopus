// Zero-Dependency Mesh Loader for Lagopus Optics
// Supports: glTF 2.0 (.glb), Wavefront (.obj), Binary/ASCII (.stl), (.ply),
// plus procedural sculptural generators (TorusKnot) & GPU-ready normalization + Area CDF!

// ============================================================================
// Matrix & Math Helpers (Column-major mat4 for glTF node hierarchy baking)
// ============================================================================
function mat4Identity() {
  return new Float32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
}

function mat4Mul(a, b) {
  const out = new Float32Array(16);
  for (let col = 0; col < 4; col++) {
    for (let row = 0; row < 4; row++) {
      out[col * 4 + row] =
        a[0 * 4 + row] * b[col * 4 + 0] +
        a[1 * 4 + row] * b[col * 4 + 1] +
        a[2 * 4 + row] * b[col * 4 + 2] +
        a[3 * 4 + row] * b[col * 4 + 3];
    }
  }
  return out;
}

function mat4FromTRS(t, q, s) {
  const tx = t ? t[0] : 0, ty = t ? t[1] : 0, tz = t ? t[2] : 0;
  const x = q ? q[0] : 0, y = q ? q[1] : 0, z = q ? q[2] : 0, w = q ? q[3] : 1;
  const sx = s ? s[0] : 1, sy = s ? s[1] : 1, sz = s ? s[2] : 1;

  const x2 = x + x, y2 = y + y, z2 = z + z;
  const xx = x * x2, xy = x * y2, xz = x * z2;
  const yy = y * y2, yz = y * z2, zz = z * z2;
  const wx = w * x2, wy = w * y2, wz = w * z2;

  return new Float32Array([
    (1 - (yy + zz)) * sx, (xy + wz) * sx, (xz - wy) * sx, 0,
    (xy - wz) * sy, (1 - (xx + zz)) * sy, (yz + wx) * sy, 0,
    (xz + wy) * sz, (yz - wx) * sz, (1 - (xx + yy)) * sz, 0,
    tx, ty, tz, 1,
  ]);
}

function transformPoint(m, x, y, z) {
  return [
    m[0] * x + m[4] * y + m[8] * z + m[12],
    m[1] * x + m[5] * y + m[9] * z + m[13],
    m[2] * x + m[6] * y + m[10] * z + m[14],
  ];
}

function transformNormal(m, nx, ny, nz) {
  // Upper-left 3x3 cofactor / inverse-transpose for non-uniform scale safety
  const a00 = m[0], a01 = m[4], a02 = m[8];
  const a10 = m[1], a11 = m[5], a12 = m[9];
  const a20 = m[2], a21 = m[6], a22 = m[10];

  const c00 = a11 * a22 - a12 * a21;
  const c01 = a12 * a20 - a10 * a22;
  const c02 = a10 * a21 - a11 * a20;
  const c10 = a02 * a21 - a01 * a22;
  const c11 = a00 * a22 - a02 * a20;
  const c12 = a01 * a20 - a00 * a21;
  const c20 = a01 * a12 - a02 * a11;
  const c21 = a02 * a10 - a00 * a12;
  const c22 = a00 * a11 - a01 * a10;

  let ox = c00 * nx + c01 * ny + c02 * nz;
  let oy = c10 * nx + c11 * ny + c12 * nz;
  let oz = c20 * nx + c21 * ny + c22 * nz;
  const len = Math.hypot(ox, oy, oz) || 1.0;
  return [ox / len, oy / len, oz / len];
}

// ============================================================================
// Normalization, Missing Normal Generation & GPU Area-CDF Builder
// ============================================================================
export function finalizeMeshAsset(raw, targetRadius = 135.0, name = "mesh") {
  const { positions, normals, indices, matIds, roughnesses } = raw;
  const vertCount = Math.floor(positions.length / 3);
  if (vertCount === 0) {
    throw new Error(`Mesh "${name}" has 0 vertices`);
  }

  let idxArr = indices;
  if (!idxArr || idxArr.length === 0) {
    idxArr = new Uint32Array(vertCount);
    for (let i = 0; i < vertCount; i++) idxArr[i] = i;
  } else if (!(idxArr instanceof Uint32Array)) {
    idxArr = new Uint32Array(idxArr);
  }

  // 1) AABB center & normalize scale
  let minX = Infinity, minY = Infinity, minZ = Infinity;
  let maxX = -Infinity, maxY = -Infinity, maxZ = -Infinity;
  for (let i = 0; i < vertCount; i++) {
    const x = positions[i * 3 + 0];
    const y = positions[i * 3 + 1];
    const z = positions[i * 3 + 2];
    if (x < minX) minX = x; if (x > maxX) maxX = x;
    if (y < minY) minY = y; if (y > maxY) maxY = y;
    if (z < minZ) minZ = z; if (z > maxZ) maxZ = z;
  }
  const cx = (minX + maxX) * 0.5;
  const cy = (minY + maxY) * 0.5;
  const cz = (minZ + maxZ) * 0.5;
  const extent = Math.max(maxX - minX, maxY - minY, maxZ - minZ, 1e-5);
  const scale = (targetRadius * 2.0) / extent;

  const normPos = new Float32Array(vertCount * 3);
  for (let i = 0; i < vertCount; i++) {
    normPos[i * 3 + 0] = (positions[i * 3 + 0] - cx) * scale;
    normPos[i * 3 + 1] = (positions[i * 3 + 1] - cy) * scale;
    normPos[i * 3 + 2] = (positions[i * 3 + 2] - cz) * scale;
  }

  // 2) Compute area-weighted smooth normals if missing
  let normNormals = normals;
  if (!normNormals || normNormals.length !== vertCount * 3) {
    normNormals = new Float32Array(vertCount * 3);
    for (let t = 0; t + 2 < idxArr.length; t += 3) {
      const i0 = idxArr[t], i1 = idxArr[t + 1], i2 = idxArr[t + 2];
      const ax = normPos[i0 * 3], ay = normPos[i0 * 3 + 1], az = normPos[i0 * 3 + 2];
      const bx = normPos[i1 * 3], by = normPos[i1 * 3 + 1], bz = normPos[i1 * 3 + 2];
      const cx0 = normPos[i2 * 3], cy0 = normPos[i2 * 3 + 1], cz0 = normPos[i2 * 3 + 2];
      const e1x = bx - ax, e1y = by - ay, e1z = bz - az;
      const e2x = cx0 - ax, e2y = cy0 - ay, e2z = cz0 - az;
      const fx = e1y * e2z - e1z * e2y;
      const fy = e1z * e2x - e1x * e2z;
      const fz = e1x * e2y - e1y * e2x;
      for (const idx of [i0, i1, i2]) {
        normNormals[idx * 3 + 0] += fx;
        normNormals[idx * 3 + 1] += fy;
        normNormals[idx * 3 + 2] += fz;
      }
    }
    for (let i = 0; i < vertCount; i++) {
      const nx = normNormals[i * 3], ny = normNormals[i * 3 + 1], nz = normNormals[i * 3 + 2];
      const len = Math.hypot(nx, ny, nz) || 1.0;
      normNormals[i * 3 + 0] = nx / len;
      normNormals[i * 3 + 1] = ny / len;
      normNormals[i * 3 + 2] = nz / len;
    }
  }

  // 3) Pack interleaved vertex buffer: [pos.xyz, mat_id, normal.xyz, roughness] (8 floats = 32 bytes)
  const vertexData = new Float32Array(vertCount * 8);
  for (let i = 0; i < vertCount; i++) {
    const o = i * 8;
    vertexData[o + 0] = normPos[i * 3 + 0];
    vertexData[o + 1] = normPos[i * 3 + 1];
    vertexData[o + 2] = normPos[i * 3 + 2];
    vertexData[o + 3] = matIds ? matIds[i] : 0.0;
    vertexData[o + 4] = normNormals[i * 3 + 0];
    vertexData[o + 5] = normNormals[i * 3 + 1];
    vertexData[o + 6] = normNormals[i * 3 + 2];
    vertexData[o + 7] = roughnesses ? roughnesses[i] : 0.15;
  }

  // 4) Build MeshTri Storage Buffer with Area CDF (downsample to <= 32768 tris if huge)
  const totalTris = Math.floor(idxArr.length / 3);
  const maxCdfTris = 32768;
  const stride = totalTris > maxCdfTris ? Math.ceil(totalTris / maxCdfTris) : 1;
  const sampledTris = Math.max(1, Math.floor(totalTris / stride));
  const triData = new Float32Array(sampledTris * 16); // 16 floats = 64 bytes per MeshTri
  let totalArea = 0.0;

  for (let s = 0; s < sampledTris; s++) {
    const t = Math.min(s * stride, totalTris - 1);
    const i0 = idxArr[t * 3 + 0];
    const i1 = idxArr[t * 3 + 1];
    const i2 = idxArr[t * 3 + 2];
    const ax = normPos[i0 * 3], ay = normPos[i0 * 3 + 1], az = normPos[i0 * 3 + 2];
    const bx = normPos[i1 * 3], by = normPos[i1 * 3 + 1], bz = normPos[i1 * 3 + 2];
    const cx0 = normPos[i2 * 3], cy0 = normPos[i2 * 3 + 1], cz0 = normPos[i2 * 3 + 2];

    const e1x = bx - ax, e1y = by - ay, e1z = bz - az;
    const e2x = cx0 - ax, e2y = cy0 - ay, e2z = cz0 - az;
    const nx = e1y * e2z - e1z * e2y;
    const ny = e1z * e2x - e1x * e2z;
    const nz = e1x * e2y - e1y * e2x;
    const crossLen = Math.hypot(nx, ny, nz);
    const area = Math.max(crossLen * 0.5, 1e-6);
    const invLen = crossLen > 1e-6 ? 1.0 / crossLen : 1.0;
    totalArea += area;

    const o = s * 16;
    triData[o + 0] = ax; triData[o + 1] = ay; triData[o + 2] = az; triData[o + 3] = matIds ? matIds[i0] : 0.0;
    triData[o + 4] = bx; triData[o + 5] = by; triData[o + 6] = bz; triData[o + 7] = area;
    triData[o + 8] = cx0; triData[o + 9] = cy0; triData[o + 10] = cz0; triData[o + 11] = roughnesses ? roughnesses[i0] : 0.15;
    triData[o + 12] = nx * invLen;
    triData[o + 13] = ny * invLen;
    triData[o + 14] = nz * invLen;
    triData[o + 15] = totalArea; // normalized below
  }

  const invTotal = totalArea > 1e-6 ? 1.0 / totalArea : 1.0;
  for (let s = 0; s < sampledTris; s++) {
    triData[s * 16 + 15] = s === sampledTris - 1 ? 1.0 : triData[s * 16 + 15] * invTotal;
  }

  return {
    name,
    vertexCount: vertCount,
    indexCount: idxArr.length,
    triCount: totalTris,
    sampledTriCount: sampledTris,
    vertexData,
    indexData: idxArr,
    triData,
  };
}

// ============================================================================
// Procedural Sculptural TorusKnot (Built-in default mesh for zero-asset demos!)
// ============================================================================
export function buildProceduralTorusKnot(p = 3, q = 5, tubularSegments = 180, radialSegments = 28, targetRadius = 135.0) {
  const positions = [];
  const normals = [];
  const indices = [];
  const matIds = [];
  const roughnesses = [];

  const radius = 85.0;
  const tube = 26.0;

  const evalKnot = (u) => {
    const cu = Math.cos(u), su = Math.sin(u);
    const quOverP = (q / p) * u;
    const cs = Math.cos(quOverP);
    const x = radius * (2.0 + cs) * 0.5 * cu;
    const y = radius * (2.0 + cs) * 0.5 * su;
    const z = radius * Math.sin(quOverP) * 0.55;
    return [x, y, z];
  };

  for (let i = 0; i <= tubularSegments; i++) {
    const u = (i / tubularSegments) * p * Math.PI * 2.0;
    const p0 = evalKnot(u);
    const p1 = evalKnot(u + 0.005);
    const tx = p1[0] - p0[0], ty = p1[1] - p0[1], tz = p1[2] - p0[2];
    const tLen = Math.hypot(tx, ty, tz) || 1;
    const T = [tx / tLen, ty / tLen, tz / tLen];

    // Frenet-like frame
    const nx0 = p0[0] + p1[0], ny0 = p0[1] + p1[1], nz0 = p0[2] + p1[2];
    let bx = T[1] * nz0 - T[2] * ny0;
    let by = T[2] * nx0 - T[0] * nz0;
    let bz = T[0] * ny0 - T[1] * nx0;
    const bLen = Math.hypot(bx, by, bz) || 1;
    const B = [bx / bLen, by / bLen, bz / bLen];
    const N = [
      B[1] * T[2] - B[2] * T[1],
      B[2] * T[0] - B[0] * T[2],
      B[0] * T[1] - B[1] * T[0],
    ];

    // Subtle sculpted fluting along the tube
    for (let j = 0; j <= radialSegments; j++) {
      const v = (j / radialSegments) * Math.PI * 2.0;
      const flute = 1.0 + 0.14 * Math.cos(v * 5.0 + u * 2.0);
      const cv = Math.cos(v), sv = Math.sin(v);
      const cx = (N[0] * cv + B[0] * sv);
      const cy = (N[1] * cv + B[1] * sv);
      const cz = (N[2] * cv + B[2] * sv);
      positions.push(p0[0] + cx * tube * flute, p0[1] + cy * tube * flute, p0[2] + cz * tube * flute);
      normals.push(cx, cy, cz);
      matIds.push((i % 3));
      roughnesses.push(0.12);
    }
  }

  const ring = radialSegments + 1;
  for (let i = 0; i < tubularSegments; i++) {
    for (let j = 0; j < radialSegments; j++) {
      const a = i * ring + j;
      const b = (i + 1) * ring + j;
      const c = (i + 1) * ring + (j + 1);
      const d = i * ring + (j + 1);
      indices.push(a, b, d, b, c, d);
    }
  }

  return finalizeMeshAsset(
    {
      positions: new Float32Array(positions),
      normals: new Float32Array(normals),
      indices: new Uint32Array(indices),
      matIds: new Float32Array(matIds),
      roughnesses: new Float32Array(roughnesses),
    },
    targetRadius,
    "procedural-torus-knot"
  );
}

// ============================================================================
// glTF 2.0 (.glb) Zero-Dependency Binary Parser
// ============================================================================
export function parseGlbBuffer(arrayBuffer, targetRadius = 135.0, name = "model.glb") {
  const view = new DataView(arrayBuffer);
  if (arrayBuffer.byteLength < 20) {
    throw new Error("Invalid GLB: file too small");
  }
  const magic = view.getUint32(0, true);
  if (magic !== 0x46546c67) {
    throw new Error("Invalid GLB: bad magic header");
  }
  const version = view.getUint32(4, true);
  if (version !== 2) {
    throw new Error(`Unsupported glTF version: ${version}`);
  }

  let offset = 12;
  let gltf = null;
  let binChunk = null;

  while (offset + 8 <= arrayBuffer.byteLength) {
    const chunkLen = view.getUint32(offset, true);
    const chunkType = view.getUint32(offset + 4, true);
    offset += 8;
    if (chunkType === 0x4e4f534a) {
      const text = new TextDecoder("utf-8").decode(new Uint8Array(arrayBuffer, offset, chunkLen));
      gltf = JSON.parse(text);
    } else if (chunkType === 0x004e4942) {
      binChunk = new DataView(arrayBuffer, offset, chunkLen);
    }
    offset += chunkLen;
  }

  if (!gltf || !binChunk) {
    throw new Error("GLB missing JSON or BIN chunk");
  }

  return extractGltfScene(gltf, binChunk, targetRadius, name);
}

// ============================================================================
// Embedded glTF 2.0 (.gltf JSON with base64 data URI buffer) Parser
// ============================================================================
export function parseGltfJson(text, targetRadius = 135.0, name = "model.gltf") {
  const gltf = JSON.parse(text);
  if (!gltf.buffers || gltf.buffers.length === 0) {
    throw new Error("glTF has no buffers");
  }
  const uri = gltf.buffers[0].uri || "";
  const match = uri.match(/^data:[^;]*;base64,(.+)$/);
  if (!match) {
    throw new Error("Only embedded base64 .gltf or binary .glb is supported in single-file mode");
  }
  const b64 = match[1];
  let bytes;
  if (typeof Buffer !== "undefined") {
    bytes = new Uint8Array(Buffer.from(b64, "base64"));
  } else {
    const binStr = atob(b64);
    bytes = new Uint8Array(binStr.length);
    for (let i = 0; i < binStr.length; i++) bytes[i] = binStr.charCodeAt(i);
  }
  const binChunk = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  return extractGltfScene(gltf, binChunk, targetRadius, name);
}

function extractGltfScene(gltf, binChunk, targetRadius, name) {

  const readAccessorFloats = (accIdx, numComps) => {
    const acc = gltf.accessors[accIdx];
    const bv = gltf.bufferViews[acc.bufferView];
    const byteOffset = (bv.byteOffset || 0) + (acc.byteOffset || 0);
    const stride = bv.byteStride || numComps * 4;
    const out = new Float32Array(acc.count * numComps);
    for (let i = 0; i < acc.count; i++) {
      const base = byteOffset + i * stride;
      for (let c = 0; c < numComps; c++) {
        out[i * numComps + c] = binChunk.getFloat32(base + c * 4, true);
      }
    }
    return out;
  };

  const readAccessorIndices = (accIdx) => {
    const acc = gltf.accessors[accIdx];
    const bv = gltf.bufferViews[acc.bufferView];
    const byteOffset = (bv.byteOffset || 0) + (acc.byteOffset || 0);
    const compSize = acc.componentType === 5121 ? 1 : acc.componentType === 5123 ? 2 : 4;
    const stride = bv.byteStride || compSize;
    const out = new Uint32Array(acc.count);
    for (let i = 0; i < acc.count; i++) {
      const base = byteOffset + i * stride;
      if (acc.componentType === 5121) out[i] = binChunk.getUint8(base);
      else if (acc.componentType === 5123) out[i] = binChunk.getUint16(base, true);
      else out[i] = binChunk.getUint32(base, true);
    }
    return out;
  };

  const allPos = [];
  const allNorm = [];
  const allIdx = [];
  const allMat = [];
  const allRough = [];
  let hasAnyNormals = true;

  const visitNode = (nodeIdx, parentMat) => {
    const node = gltf.nodes[nodeIdx];
    let localMat = mat4Identity();
    if (node.matrix) {
      localMat = new Float32Array(node.matrix);
    } else if (node.translation || node.rotation || node.scale) {
      localMat = mat4FromTRS(node.translation, node.rotation, node.scale);
    }
    const worldMat = mat4Mul(parentMat, localMat);

    if (node.mesh !== undefined && gltf.meshes && gltf.meshes[node.mesh]) {
      const mesh = gltf.meshes[node.mesh];
      for (const prim of mesh.primitives) {
        if (prim.mode !== undefined && prim.mode !== 4) continue; // TRIANGLES only
        if (prim.attributes.POSITION === undefined) continue;

        const baseVertex = allPos.length / 3;
        const pos = readAccessorFloats(prim.attributes.POSITION, 3);
        const norm =
          prim.attributes.NORMAL !== undefined
            ? readAccessorFloats(prim.attributes.NORMAL, 3)
            : null;
        if (!norm) hasAnyNormals = false;

        const matId = prim.material !== undefined ? prim.material : 0;
        const matDef = gltf.materials && gltf.materials[matId];
        const rough =
          matDef && matDef.pbrMetallicRoughness && matDef.pbrMetallicRoughness.roughnessFactor !== undefined
            ? matDef.pbrMetallicRoughness.roughnessFactor
            : 0.15;

        const vCount = pos.length / 3;
        for (let i = 0; i < vCount; i++) {
          const tp = transformPoint(worldMat, pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2]);
          allPos.push(tp[0], tp[1], tp[2]);
          if (norm) {
            const tn = transformNormal(worldMat, norm[i * 3], norm[i * 3 + 1], norm[i * 3 + 2]);
            allNorm.push(tn[0], tn[1], tn[2]);
          }
          allMat.push(matId);
          allRough.push(rough);
        }

        if (prim.indices !== undefined) {
          const idx = readAccessorIndices(prim.indices);
          for (let i = 0; i < idx.length; i++) {
            allIdx.push(baseVertex + idx[i]);
          }
        } else {
          for (let i = 0; i < vCount; i++) {
            allIdx.push(baseVertex + i);
          }
        }
      }
    }

    if (node.children) {
      for (const childIdx of node.children) {
        visitNode(childIdx, worldMat);
      }
    }
  };

  const sceneIdx = gltf.scene !== undefined ? gltf.scene : 0;
  const scene = gltf.scenes && gltf.scenes[sceneIdx];
  const rootNodes = scene && scene.nodes ? scene.nodes : gltf.nodes ? [0] : [];
  for (const rootIdx of rootNodes) {
    visitNode(rootIdx, mat4Identity());
  }

  return finalizeMeshAsset(
    {
      positions: new Float32Array(allPos),
      normals: hasAnyNormals && allNorm.length === allPos.length ? new Float32Array(allNorm) : null,
      indices: new Uint32Array(allIdx),
      matIds: new Float32Array(allMat),
      roughnesses: new Float32Array(allRough),
    },
    targetRadius,
    name
  );
}

// ============================================================================
// Wavefront (.obj) Parser
// ============================================================================
export function parseObjText(text, targetRadius = 135.0, name = "model.obj") {
  const rawPos = [];
  const rawNorm = [];
  const outPos = [];
  const outNorm = [];
  const outIdx = [];
  const outMat = [];
  let currentMat = 0;
  let hasNormals = true;

  const lines = text.split(/\r?\n/);
  for (const rawLine of lines) {
    const line = rawLine.trim();
    if (!line || line.startsWith("#")) continue;
    const parts = line.split(/\s+/);
    const cmd = parts[0];
    if (cmd === "v" && parts.length >= 4) {
      rawPos.push(parseFloat(parts[1]), parseFloat(parts[2]), parseFloat(parts[3]));
    } else if (cmd === "vn" && parts.length >= 4) {
      rawNorm.push(parseFloat(parts[1]), parseFloat(parts[2]), parseFloat(parts[3]));
    } else if (cmd === "usemtl") {
      currentMat += 1;
    } else if (cmd === "f" && parts.length >= 4) {
      const faceVerts = [];
      for (let i = 1; i < parts.length; i++) {
        const segs = parts[i].split("/");
        let vi = parseInt(segs[0], 10);
        if (vi < 0) vi = rawPos.length / 3 + vi;
        else vi = vi - 1;
        let ni = -1;
        if (segs.length >= 3 && segs[2]) {
          ni = parseInt(segs[2], 10);
          if (ni < 0) ni = rawNorm.length / 3 + ni;
          else ni = ni - 1;
        }
        const idx = outPos.length / 3;
        outPos.push(rawPos[vi * 3] || 0, rawPos[vi * 3 + 1] || 0, rawPos[vi * 3 + 2] || 0);
        if (ni >= 0 && ni * 3 + 2 < rawNorm.length) {
          outNorm.push(rawNorm[ni * 3], rawNorm[ni * 3 + 1], rawNorm[ni * 3 + 2]);
        } else {
          hasNormals = false;
        }
        outMat.push(currentMat);
        faceVerts.push(idx);
      }
      // Fan triangulation for n-gons
      for (let i = 1; i + 1 < faceVerts.length; i++) {
        outIdx.push(faceVerts[0], faceVerts[i], faceVerts[i + 1]);
      }
    }
  }

  return finalizeMeshAsset(
    {
      positions: new Float32Array(outPos),
      normals: hasNormals && outNorm.length === outPos.length ? new Float32Array(outNorm) : null,
      indices: new Uint32Array(outIdx),
      matIds: new Float32Array(outMat),
      roughnesses: null,
    },
    targetRadius,
    name
  );
}

// ============================================================================
// Binary & ASCII (.stl) Parser
// ============================================================================
export function parseStlBuffer(arrayBuffer, targetRadius = 135.0, name = "model.stl") {
  const view = new DataView(arrayBuffer);
  let isBinary = false;
  if (arrayBuffer.byteLength >= 84) {
    const triCount = view.getUint32(80, true);
    if (84 + triCount * 50 === arrayBuffer.byteLength) {
      isBinary = true;
    }
  }

  const positions = [];
  const normals = [];
  if (isBinary) {
    const triCount = view.getUint32(80, true);
    for (let i = 0; i < triCount; i++) {
      const o = 84 + i * 50;
      const nx = view.getFloat32(o + 0, true);
      const ny = view.getFloat32(o + 4, true);
      const nz = view.getFloat32(o + 8, true);
      for (let v = 0; v < 3; v++) {
        const vo = o + 12 + v * 12;
        positions.push(
          view.getFloat32(vo + 0, true),
          view.getFloat32(vo + 4, true),
          view.getFloat32(vo + 8, true)
        );
        normals.push(nx, ny, nz);
      }
    }
  } else {
    const text = new TextDecoder("utf-8").decode(arrayBuffer);
    const matches = text.matchAll(/vertex\s+([-+eE0-9.]+)\s+([-+eE0-9.]+)\s+([-+eE0-9.]+)/g);
    for (const m of matches) {
      positions.push(parseFloat(m[1]), parseFloat(m[2]), parseFloat(m[3]));
    }
  }

  return finalizeMeshAsset(
    {
      positions: new Float32Array(positions),
      normals: normals.length === positions.length ? new Float32Array(normals) : null,
      indices: null,
      matIds: null,
      roughnesses: null,
    },
    targetRadius,
    name
  );
}

// ============================================================================
// Stanford (.ply) Parser (ASCII & Binary Little-Endian, Mesh or Point Cloud)
// ============================================================================
export function parsePlyBuffer(arrayBuffer, targetRadius = 135.0, name = "model.ply") {
  const bytes = new Uint8Array(arrayBuffer);
  // Find end_header line
  const headerProbe = new TextDecoder("ascii").decode(bytes.subarray(0, Math.min(bytes.length, 8192)));
  const endMarker = "end_header";
  const endIdx = headerProbe.indexOf(endMarker);
  if (endIdx < 0) {
    throw new Error("Invalid PLY: missing end_header");
  }
  let bodyStart = endIdx + endMarker.length;
  if (bytes[bodyStart] === 13 && bytes[bodyStart + 1] === 10) bodyStart += 2;
  else if (bytes[bodyStart] === 10 || bytes[bodyStart] === 13) bodyStart += 1;

  const headerLines = headerProbe.slice(0, endIdx).split(/\r?\n/).map((l) => l.trim());
  let format = "ascii";
  let vertexCount = 0;
  let faceCount = 0;
  let currentElement = "";
  const vertexProps = [];

  for (const line of headerLines) {
    const parts = line.split(/\s+/);
    if (parts[0] === "format") {
      format = parts[1];
    } else if (parts[0] === "element") {
      currentElement = parts[1];
      if (currentElement === "vertex") vertexCount = parseInt(parts[2], 10);
      else if (currentElement === "face") faceCount = parseInt(parts[2], 10);
    } else if (parts[0] === "property" && currentElement === "vertex") {
      vertexProps.push({ type: parts[1], name: parts[2] });
    }
  }

  const positions = new Float32Array(vertexCount * 3);
  const hasNormals =
    vertexProps.some((p) => p.name === "nx") &&
    vertexProps.some((p) => p.name === "ny") &&
    vertexProps.some((p) => p.name === "nz");
  const normals = hasNormals ? new Float32Array(vertexCount * 3) : null;
  const indices = [];

  if (format === "ascii") {
    const bodyText = new TextDecoder("utf-8").decode(bytes.subarray(bodyStart));
    const lines = bodyText.split(/\r?\n/).map((l) => l.trim()).filter(Boolean);
    const ix = vertexProps.findIndex((p) => p.name === "x");
    const iy = vertexProps.findIndex((p) => p.name === "y");
    const iz = vertexProps.findIndex((p) => p.name === "z");
    const inx = vertexProps.findIndex((p) => p.name === "nx");
    const iny = vertexProps.findIndex((p) => p.name === "ny");
    const inz = vertexProps.findIndex((p) => p.name === "nz");

    for (let i = 0; i < vertexCount && i < lines.length; i++) {
      const cols = lines[i].split(/\s+/);
      positions[i * 3 + 0] = parseFloat(cols[ix] || "0");
      positions[i * 3 + 1] = parseFloat(cols[iy] || "0");
      positions[i * 3 + 2] = parseFloat(cols[iz] || "0");
      if (normals) {
        normals[i * 3 + 0] = parseFloat(cols[inx] || "0");
        normals[i * 3 + 1] = parseFloat(cols[iny] || "1");
        normals[i * 3 + 2] = parseFloat(cols[inz] || "0");
      }
    }
    for (let f = 0; f < faceCount && vertexCount + f < lines.length; f++) {
      const cols = lines[vertexCount + f].split(/\s+/);
      const n = parseInt(cols[0], 10);
      if (n >= 3) {
        const v0 = parseInt(cols[1], 10);
        for (let k = 1; k + 1 < n; k++) {
          indices.push(v0, parseInt(cols[1 + k], 10), parseInt(cols[2 + k], 10));
        }
      }
    }
  } else if (format === "binary_little_endian") {
    const view = new DataView(arrayBuffer, bodyStart);
    const typeSize = (t) => {
      if (t === "char" || t === "uchar" || t === "int8" || t === "uint8") return 1;
      if (t === "short" || t === "ushort" || t === "int16" || t === "uint16") return 2;
      if (t === "double" || t === "float64") return 8;
      return 4;
    };
    const readVal = (off, t) => {
      if (t === "float" || t === "float32") return view.getFloat32(off, true);
      if (t === "double" || t === "float64") return view.getFloat64(off, true);
      if (t === "uchar" || t === "uint8") return view.getUint8(off);
      if (t === "char" || t === "int8") return view.getInt8(off);
      if (t === "ushort" || t === "uint16") return view.getUint16(off, true);
      if (t === "short" || t === "int16") return view.getInt16(off, true);
      if (t === "uint" || t === "uint32") return view.getUint32(off, true);
      return view.getInt32(off, true);
    };

    let off = 0;
    for (let i = 0; i < vertexCount; i++) {
      for (const prop of vertexProps) {
        const val = readVal(off, prop.type);
        off += typeSize(prop.type);
        if (prop.name === "x") positions[i * 3 + 0] = val;
        else if (prop.name === "y") positions[i * 3 + 1] = val;
        else if (prop.name === "z") positions[i * 3 + 2] = val;
        else if (normals && prop.name === "nx") normals[i * 3 + 0] = val;
        else if (normals && prop.name === "ny") normals[i * 3 + 1] = val;
        else if (normals && prop.name === "nz") normals[i * 3 + 2] = val;
      }
    }
    for (let f = 0; f < faceCount && off < view.byteLength; f++) {
      const n = view.getUint8(off);
      off += 1;
      const fv = [];
      for (let k = 0; k < n; k++) {
        fv.push(view.getInt32(off, true));
        off += 4;
      }
      for (let k = 1; k + 1 < fv.length; k++) {
        indices.push(fv[0], fv[k], fv[k + 1]);
      }
    }
  } else {
    throw new Error(`Unsupported PLY format: ${format}`);
  }

  return finalizeMeshAsset(
    {
      positions,
      normals,
      indices: indices.length > 0 ? new Uint32Array(indices) : null,
      matIds: null,
      roughnesses: null,
    },
    targetRadius,
    name
  );
}

// ============================================================================
// Unified File / Blob Dispatcher (.glb / .gltf / .obj / .stl / .ply)
// ============================================================================
export async function loadMeshFromFile(file, targetRadius = 135.0) {
  const name = file.name || "dropped-mesh";
  const lower = name.toLowerCase();
  if (lower.endsWith(".glb")) {
    const buf = await file.arrayBuffer();
    return parseGlbBuffer(buf, targetRadius, name);
  } else if (lower.endsWith(".gltf")) {
    const text = await file.text();
    return parseGltfJson(text, targetRadius, name);
  } else if (lower.endsWith(".obj")) {
    const text = await file.text();
    return parseObjText(text, targetRadius, name);
  } else if (lower.endsWith(".stl")) {
    const buf = await file.arrayBuffer();
    return parseStlBuffer(buf, targetRadius, name);
  } else if (lower.endsWith(".ply")) {
    const buf = await file.arrayBuffer();
    return parsePlyBuffer(buf, targetRadius, name);
  } else {
    throw new Error(`Unsupported mesh format "${name}". Supported: .glb, .gltf, .obj, .stl, .ply`);
  }
}
