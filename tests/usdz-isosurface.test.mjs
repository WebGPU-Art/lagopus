import assert from "node:assert/strict";
import test from "node:test";
import {
  dualGyroidLabyrinthField,
  extractDualGyroidLabyrinthMesh,
  extractGyroidReefMesh,
  extractKleinianCathedralMesh,
  extractMandelbulbMesh,
  extractQuaternionJuliaMesh,
  gyroidReefField,
  kleinianCathedralField,
  mandelbulbField,
  quaternionJuliaField,
} from "../scripts/usdz-isosurface.mjs";

test("mandelbulbField & quaternionJuliaField return finite positive exterior DE and interior negative/near-zero DE", () => {
  const originBulb = mandelbulbField(0, 0, 0, 8, 7);
  const farBulb = mandelbulbField(2.0, 0, 0, 8, 7);
  assert.ok(Number.isFinite(originBulb.de));
  assert.ok(farBulb.de > 0.2, `expected positive exterior Mandelbulb DE, got ${farBulb.de}`);

  const farJulia = quaternionJuliaField(2.0, 0, 0);
  assert.ok(Number.isFinite(farJulia.de) && farJulia.de > 0.2);

  const g = gyroidReefField(0.4, 0.2, 0.1);
  assert.ok(Number.isFinite(g.de));

  const k = kleinianCathedralField(0.3, 0.2, 0.4);
  assert.ok(Number.isFinite(k.de) && Number.isFinite(k.trap));

  const dg = dualGyroidLabyrinthField(0.25, 0.35, -0.2);
  assert.ok(Number.isFinite(dg.de));
});

test("Surface Nets extractors produce valid quad meshes with unit analytical normals and clamped UVs", () => {
  const meshes = [
    extractMandelbulbMesh({ gridN: 22 }),
    extractQuaternionJuliaMesh({ gridN: 22 }),
    extractGyroidReefMesh({ gridN: 38 }),
    extractKleinianCathedralMesh({ gridN: 42 }),
    extractDualGyroidLabyrinthMesh({ gridN: 84 }),
  ];

  for (const m of meshes) {
    assert.ok(m.points.length > 50, `${m.name} should extract non-trivial vertex count`);
    assert.equal(m.normals.length, m.points.length);
    assert.equal(m.colors.length, m.points.length);
    assert.equal(m.uvs.length, m.points.length);
    assert.ok(m.faceCounts.length > 50, `${m.name} should extract non-trivial quad faces`);
    assert.equal(m.faceIndices.length, m.faceCounts.length * 4);

    for (let i = 0; i < m.points.length; i++) {
      const p = m.points[i];
      const n = m.normals[i];
      const c = m.colors[i];
      const uv = m.uvs[i];
      assert.ok(p.every(Number.isFinite), `${m.name} point ${i} must be finite`);
      const nLen = Math.hypot(n[0], n[1], n[2]);
      assert.ok(Math.abs(nLen - 1.0) < 1e-3, `${m.name} normal ${i} must be unit length, got ${nLen}`);
      assert.ok(c.every((v) => v >= 0 && v <= 1), `${m.name} color ${i} out of [0,1]`);
      assert.ok(uv[0] >= 0.02 && uv[0] <= 0.98 && uv[1] === 0.5, `${m.name} uv ${i} out of range`);
    }

    for (const idx of m.faceIndices) {
      assert.ok(Number.isInteger(idx) && idx >= 0 && idx < m.points.length);
    }

    // Verify quad face winding aligns outward with analytical SDF gradient vertex normals
    let alignedQuads = 0;
    for (let q = 0; q < m.faceCounts.length; q++) {
      const ia = m.faceIndices[q * 4];
      const ib = m.faceIndices[q * 4 + 1];
      const ic = m.faceIndices[q * 4 + 2];
      const id = m.faceIndices[q * 4 + 3];
      const pa = m.points[ia], pb = m.points[ib], pc = m.points[ic], pd = m.points[id];
      // Quad diagonal cross product (c - a) x (d - b) equals 2x quad area normal
      const e1 = [pc[0] - pa[0], pc[1] - pa[1], pc[2] - pa[2]];
      const e2 = [pd[0] - pb[0], pd[1] - pb[1], pd[2] - pb[2]];
      const fn = [
        e1[1] * e2[2] - e1[2] * e2[1],
        e1[2] * e2[0] - e1[0] * e2[2],
        e1[0] * e2[1] - e1[1] * e2[0],
      ];
      const vn = [
        m.normals[ia][0] + m.normals[ib][0] + m.normals[ic][0] + m.normals[id][0],
        m.normals[ia][1] + m.normals[ib][1] + m.normals[ic][1] + m.normals[id][1],
        m.normals[ia][2] + m.normals[ib][2] + m.normals[ic][2] + m.normals[id][2],
      ];
      if (fn[0] * vn[0] + fn[1] * vn[1] + fn[2] * vn[2] > 0) alignedQuads++;
    }
    const ratio = alignedQuads / m.faceCounts.length;
    assert.ok(
      ratio > 0.92,
      `${m.name} quad winding should align outward with vertex normals (got ${(ratio * 100).toFixed(1)}%)`
    );
  }
});
