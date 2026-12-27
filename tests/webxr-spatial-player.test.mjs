import assert from "node:assert/strict";
import test from "node:test";
import { computeCardTokenUvRect } from "../runtime/scene-cards.mjs";
import {
  Cube3x3Model,
  computeSpatialStageLayout,
  evaluateLgtlTimelineFrame,
  hitTestCardInteractive,
  intersectRayPlaneRect,
  parseMovesList,
  projectRayDeltaToStageAxes,
} from "../runtime/webxr-spatial-player.mjs";

test("Cube3x3Model satisfies (R U R' U')^6 = Identity and [R' D' R, U] corner 3-cycle order 3", () => {
  const cube = new Cube3x3Model();
  assert.equal(cube.isSolved(), true);

  const sexy = parseMovesList("R U R' U'");
  assert.equal(sexy.length, 4);

  cube.applySequenceInstant("R U R' U'");
  assert.equal(cube.isSolved(), false);

  for (let k = 1; k < 6; k++) {
    cube.applySequenceInstant("R U R' U'");
  }
  assert.equal(cube.isSolved(), true, "(R U R' U')^6 must return every cubie & orientation to identity");

  // Pure corner 3-cycle commutator [R' D' R, U] = R' D' R U R' D R U' has exact order 3
  const niklas = "R' D' R U R' D R U'";
  cube.applySequenceInstant(niklas);
  assert.equal(cube.isSolved(), false);
  // All 12 edges (radSum == 2) must remain undisturbed after a single corner 3-cycle!
  for (const c of cube.cubies) {
    if (c.radSum === 2) {
      assert.deepEqual(c.pos.map((v) => Math.round(v)), c.home);
      assert.ok(Math.abs(c.quat[3]) > 0.999);
    }
  }
  cube.applySequenceInstant(niklas);
  cube.applySequenceInstant(niklas);
  assert.equal(cube.isSolved(), true, "Corner 3-cycle repeated 3 times must return to identity");
});

test("Cube3x3Model buildRenderPieces emits 6-axis brass/steel spider core when exploded or X-ray active", () => {
  const cube = new Cube3x3Model();
  const closedPieces = cube.buildRenderPieces({
    globalQuat: [0, 0, 0, 1],
    explode: 0,
    xray: 0,
  });
  assert.equal(closedPieces.length, 26);

  const explodedPieces = cube.buildRenderPieces({
    globalQuat: [0, 0, 0, 1],
    explode: 0.72,
    xray: 0.65,
    spotlightMode: "top-right-slot",
  });
  // 26 outer cubies + 1 brass core hub + 3 steel shafts = 30 pieces
  assert.equal(explodedPieces.length, 30);
  const corePieces = explodedPieces.filter((p) => p.shapeKind === 2);
  assert.equal(corePieces.length, 4);
  const ghostPieces = explodedPieces.filter((p) => p.alpha < 0.5);
  assert.ok(ghostPieces.length >= 15, "non-spotlight cubies become frosted X-ray glass");
});

test("intersectRayPlaneRect accurately maps 3D Vision Pro gaze/pinch ray to Spatial Dock UV coordinates", () => {
  const hitCenter = intersectRayPlaneRect(
    [0, 1.32, 0],
    [0, 0, -1],
    [0, 1.32, -1.25],
    [1, 0, 0],
    [0, 1, 0],
    0.5,
    0.2
  );
  assert.ok(hitCenter);
  assert.ok(Math.abs(hitCenter.t - 1.25) < 1e-6);
  assert.ok(Math.abs(hitCenter.u - 0.5) < 1e-6);
  assert.ok(Math.abs(hitCenter.v - 0.5) < 1e-6);

  const miss = intersectRayPlaneRect(
    [0, 1.32, 0],
    [0.8, 0, -0.6],
    [0, 1.32, -1.25],
    [1, 0, 0],
    [0, 1, 0],
    0.5,
    0.2
  );
  assert.equal(miss, null);
});

test("evaluateLgtlTimelineFrame binary-searches and interpolates packed 244-vec4f LGTL segments", () => {
  const strideF32 = 244 * 4;
  const buf = new Float32Array(4 + 2 * strideF32);
  buf[0] = 2; // 2 segments
  buf[1] = 244; // stride in vec4f
  buf[2] = 20.0; // total duration

  // Segment 1: t in [10, 20], sheetLayer = 3, nPcs = 1, explode 0.0 -> 0.8
  const b1 = 4 + strideF32;
  buf[b1 + 0] = 10.0;
  buf[b1 + 1] = 20.0;
  buf[b1 + 2] = 3.0;
  buf[b1 + 3] = 1; // nPcs = 1
  buf[b1 + 10] = 0.42;
  buf[b1 + 11] = 0.58;
  buf[b1 + 12] = 0.0;
  buf[b1 + 13] = 0.8;
  buf[b1 + 14] = 0.9;

  // Piece 0 at (1, 1, 1), shapeKind = 1, radMag = 3.0
  const p0 = b1 + 16;
  buf[p0 + 0] = 1.0;
  buf[p0 + 1] = 1.0;
  buf[p0 + 2] = 1.0;
  buf[p0 + 3] = 0.95;
  buf[p0 + 4] = 0.47;
  buf[p0 + 5] = 0.47;
  buf[p0 + 6] = 0.47;
  buf[p0 + 7] = 1; // shapeKind = 1
  buf[p0 + 11] = 1.0; // quat.w = 1
  buf[p0 + 12] = 5;
  buf[p0 + 14] = 3.0;

  const res = evaluateLgtlTimelineFrame(buf, 15.0);
  assert.ok(res);
  assert.equal(res.segmentIndex, 1);
  assert.equal(res.sheetLayer, 3);
  assert.equal(res.pieces.length, 1);
  assert.ok(res.pieces[0].pos[0] > 1.2, "radial explosion expands corner outward at midpoint t=15s");
});

test("computeSpatialStageLayout tilts right-side card inward toward viewer across all room headings", () => {
  for (const yaw of [0, 0.85, -1.57, Math.PI]) {
    const viewer = [0.4, 1.35, -0.2];
    const stage = computeSpatialStageLayout(viewer, yaw, 1.02);
    // Card front normal = cardRight × cardUp
    const nx = stage.cardRight[1] * stage.cardUp[2] - stage.cardRight[2] * stage.cardUp[1];
    const ny = stage.cardRight[2] * stage.cardUp[0] - stage.cardRight[0] * stage.cardUp[2];
    const nz = stage.cardRight[0] * stage.cardUp[1] - stage.cardRight[1] * stage.cardUp[0];
    const toViewer = [
      viewer[0] - stage.cardCtr[0],
      viewer[1] - stage.cardCtr[1],
      viewer[2] - stage.cardCtr[2],
    ];
    const dotViewer = nx * toViewer[0] + ny * toViewer[1] + nz * toViewer[2];
    assert.ok(dotViewer > 0.9, `card normal must face viewer at yaw=${yaw}, got dot=${dotViewer}`);
    // Specifically at yaw=0 (viewer facing -Z, card at +X), inward tilt requires nx < 0!
    if (yaw === 0) {
      assert.ok(nx < -0.1, `right-side card at yaw=0 must tilt leftward (nx < 0), got nx=${nx}`);
    }

    // Moving hand toward stage.right always yields positive dRight regardless of room yaw!
    const prevRay = stage.fwd;
    const nextRay = [
      stage.fwd[0] + stage.right[0] * 0.1,
      stage.fwd[1] + stage.right[1] * 0.1,
      stage.fwd[2] + stage.right[2] * 0.1,
    ];
    const delta = projectRayDeltaToStageAxes(nextRay, prevRay, stage);
    assert.ok(Math.abs(delta.dRight - 0.1) < 1e-6);
  }
});

test("hitTestCardInteractive maps Vision Pro gaze/pinch ray onto individual 3D card WCA formula tokens", () => {
  const viewer = [0, 1.32, 0];
  const stage = computeSpatialStageLayout(viewer, 0, 1.02);
  const chapter = {
    formulaTokens: ["R", "U", "R'", "U'"],
    formulaCaption: "",
  };
  // Aim rays directly at token #0 ("R") and token #2 ("R'") on the tilted 3D card plane
  for (const [idx, expectedTok] of [[0, "R"], [2, "R'"]]) {
    const rect = computeCardTokenUvRect(idx, 4, false);
    const uMid = (rect.u0 + rect.u1) * 0.5;
    const vMid = (rect.v0 + rect.v1) * 0.5;
    const targetLocalX = (uMid - 0.5) * 2 * stage.cardHalf[0];
    const targetLocalY = (0.5 - vMid) * 2 * stage.cardHalf[1];
    const targetWorld = [
      stage.cardCtr[0] + stage.cardRight[0] * targetLocalX + stage.cardUp[0] * targetLocalY,
      stage.cardCtr[1] + stage.cardRight[1] * targetLocalX + stage.cardUp[1] * targetLocalY,
      stage.cardCtr[2] + stage.cardRight[2] * targetLocalX + stage.cardUp[2] * targetLocalY,
    ];
    const dx = targetWorld[0] - viewer[0];
    const dy = targetWorld[1] - viewer[1];
    const dz = targetWorld[2] - viewer[2];
    const len = Math.hypot(dx, dy, dz);
    const hit = hitTestCardInteractive(viewer, [dx / len, dy / len, dz / len], stage, chapter);
    assert.ok(hit);
    assert.equal(hit.kind, "card-token");
    assert.equal(hit.moveToken, expectedTok);
  }
});
