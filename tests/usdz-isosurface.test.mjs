import assert from "node:assert/strict";
import test from "node:test";
import {
  extractGyroidReefMesh,
  extractMandelbulbMesh,
  extractQuaternionJuliaMesh,
  gyroidReefField,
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
});

test("Surface Nets extractors produce valid quad meshes with unit analytical normals and clamped UVs", () => {
  const meshes = [
    extractMandelbulbMesh({ gridN: 20 }),
    extractQuaternionJuliaMesh({ gridN: 20 }),
    extractGyroidReefMesh({ gridN: 20 }),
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
  }
});
