import test from "node:test";
import assert from "node:assert/strict";
import {
  FPS_TIMECODES,
  LOOP_END,
  LOOP_PERIOD,
  generateExtremeHalvorsenSymphonyUsdz,
  generateLorenzUsdz,
  generateMengerFractalUsdz,
  generateRiemannHelicoidUsdz,
  generateSierpinskiBloomUsdz,
  samplePolylineSmooth,
  spinSamples,
  waveScaleSamples,
  waveVec3Samples,
} from "../scripts/export-usdz.mjs";

function dist3(a, b) {
  return Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]);
}

// Parse all scalar and vec3 `.timeSamples = { ... }` blocks from generated ASCII USDA
function extractUsdaTimeSampleBlocks(usda) {
  const blocks = [];
  const re = /(float3|double3|float)\s+(xformOp:[A-Za-z0-9_:]+)\.timeSamples\s*=\s*\{([^}]+)\}/g;
  let m;
  while ((m = re.exec(usda)) !== null) {
    const [, type, opName, body] = m;
    const isVec = type === "float3" || type === "double3";
    const entries = [];
    for (const rawLine of body.split("\n")) {
      const line = rawLine.trim();
      if (!line) continue;
      if (isVec) {
        const vm = line.match(/^(\d+):\s*\(([-\d.]+),\s*([-\d.]+),\s*([-\d.]+)\),?$/);
        assert.ok(vm, `Malformed vec3 timeSample line: ${line}`);
        entries.push([Number(vm[1]), [Number(vm[2]), Number(vm[3]), Number(vm[4])]]);
      } else {
        const sm = line.match(/^(\d+):\s*([-\d.]+),?$/);
        assert.ok(sm, `Malformed scalar timeSample line: ${line}`);
        entries.push([Number(sm[1]), Number(sm[2])]);
      }
    }
    blocks.push({ type, opName, isVec, entries });
  }
  return blocks;
}

test("USDZ 90Hz timeline & spinSamples prevent quaternion slerp hemisphere flips and loop-wrap duplicate frames", () => {
  assert.equal(FPS_TIMECODES, 90, "must target Vision Pro native 90Hz refresh");
  assert.ok(LOOP_PERIOD >= 2160, "loop cycle must be >= 24s (2160 frames @ 90Hz) for calm museum motion");
  assert.equal(LOOP_END, LOOP_PERIOD - 1, "endTimeCode must omit duplicate period-end frame");

  for (const reqDeg of [360, -360, 720, -720, 1080]) {
    const samples = spinSamples(reqDeg);
    assert.ok(samples.length >= 360, `spinSamples(${reqDeg}) must emit >= 360 dense keys`);
    assert.equal(samples[0][0], 0);
    assert.equal(samples[samples.length - 1][0], LOOP_END);

    for (let i = 1; i < samples.length; i++) {
      const dt = samples[i][0] - samples[i - 1][0];
      const dDeg = Math.abs(samples[i][1] - samples[i - 1][1]);
      assert.ok(dt > 0, "timestamps must be strictly increasing");
      // Must stay well under 180 deg so Euler -> Quaternion slerp never flips hemisphere!
      assert.ok(dDeg <= 3.0, `adjacent rotation delta ${dDeg.toFixed(3)}° exceeds 3° safety limit`);
    }

    // Verify loop-wrap angular velocity matches interior angular velocity (zero wrap stall/jump)
    const totalTurns = Math.round(samples[samples.length - 1][1] / 360);
    const fullDeg = totalTurns * 360;
    const wrapStepPerFrame = Math.abs(fullDeg - samples[samples.length - 1][1]) / (LOOP_PERIOD - LOOP_END);
    const interiorStepPerFrame = Math.abs(samples[1][1] - samples[0][1]) / (samples[1][0] - samples[0][0]);
    assert.ok(
      Math.abs(wrapStepPerFrame - interiorStepPerFrame) < 1e-4,
      `loop-wrap angular speed (${wrapStepPerFrame}) must match interior speed (${interiorStepPerFrame})`
    );
  }
});

test("samplePolylineSmooth C^1 Catmull-Rom & wave samplers produce continuous velocity without plateaus or V-snaps", () => {
  // Curved 3D helix polyline
  const curve = Array.from({ length: 200 }, (_, i) => {
    const a = (i / 200) * Math.PI * 4;
    return [Math.cos(a) * 0.3, (i / 200) * 0.5, Math.sin(a) * 0.3];
  });

  // Evaluate 500 sub-vertex samples across [10 .. 60] and verify C^1 smoothness (bounded 2nd difference)
  const pts = Array.from({ length: 500 }, (_, k) => samplePolylineSmooth(curve, 10 + (k / 499) * 50));
  let maxStep = 0;
  let maxAccel = 0;
  for (let i = 1; i < pts.length; i++) {
    const step = dist3(pts[i], pts[i - 1]);
    assert.ok(step > 1e-5, "Catmull-Rom trajectory must not freeze at integer vertices");
    if (step > maxStep) maxStep = step;
    if (i >= 2) {
      const ax = pts[i][0] - 2 * pts[i - 1][0] + pts[i - 2][0];
      const ay = pts[i][1] - 2 * pts[i - 1][1] + pts[i - 2][1];
      const az = pts[i][2] - 2 * pts[i - 1][2] + pts[i - 2][2];
      const acc = Math.hypot(ax, ay, az);
      if (acc > maxAccel) maxAccel = acc;
    }
  }
  assert.ok(maxStep < 0.004, `sub-vertex step too large: ${maxStep}`);
  assert.ok(maxAccel < maxStep * 0.15, `C^1 curvature discontinuity detected: accel=${maxAccel}, step=${maxStep}`);

  const vecWave = waveVec3Samples([0, 0, 0], [0.2, 0.1, -0.15]);
  const scaleWave = waveScaleSamples(0.92, 1.12);
  assert.ok(vecWave.length >= 360);
  assert.ok(scaleWave.length >= 360);
  // Loop wrap from t = LOOP_END -> t = 0 must not jump
  assert.ok(dist3(vecWave[vecWave.length - 1][1], vecWave[0][1]) < 0.0005);
});

test("Generated USDZ documents enforce 90Hz continuous trajectories and low-glare textured PBR materials", () => {
  const docs = [
    { name: "lorenz", doc: generateLorenzUsdz(), maxTranslateStep: 0.0025 },
    { name: "halvorsen", doc: generateExtremeHalvorsenSymphonyUsdz(), maxTranslateStep: 0.0025 },
    { name: "helicoid", doc: generateRiemannHelicoidUsdz(), maxTranslateStep: 0.0025 },
    { name: "menger", doc: generateMengerFractalUsdz(), maxTranslateStep: 0.0015 },
    { name: "sierpinski", doc: generateSierpinskiBloomUsdz(), maxTranslateStep: 0.0015 },
  ];

  for (const { name, doc, maxTranslateStep } of docs) {
    const { usda, extraTextures, paletteStops } = doc;
    assert.ok(usda.includes("timeCodesPerSecond = 90"), `${name}: must declare 90Hz timeCodesPerSecond`);
    assert.ok(usda.includes(`endTimeCode = ${LOOP_END}`), `${name}: must declare endTimeCode = ${LOOP_END}`);
    assert.ok(
      (extraTextures && extraTextures.size > 0) || Boolean(paletteStops),
      `${name}: must embed 2D surface micro-grain textures`
    );

    // Check every UsdPreviewSurface material enforces comfortable low-glare satin bounds
    const metallicMatches = [...usda.matchAll(/float inputs:metallic = ([-\d.]+)/g)].map((m) => Number(m[1]));
    const roughnessMatches = [...usda.matchAll(/float inputs:roughness = ([-\d.]+)/g)].map((m) => Number(m[1]));
    const clearcoatMatches = [...usda.matchAll(/float inputs:clearcoat = ([-\d.]+)/g)].map((m) => Number(m[1]));
    assert.ok(metallicMatches.length > 0 && roughnessMatches.length > 0);
    for (const met of metallicMatches) {
      assert.ok(met <= 0.28, `${name}: metallic ${met} exceeds low-glare ceiling 0.28`);
    }
    for (const rgh of roughnessMatches) {
      assert.ok(rgh >= 0.44, `${name}: roughness ${rgh} is below satin-matte floor 0.44`);
    }
    for (const cc of clearcoatMatches) {
      assert.ok(cc <= 0.10, `${name}: clearcoat ${cc} exceeds low-glare ceiling 0.10`);
    }

    // Check every animated timeSamples block for continuity and seamless wrap
    const blocks = extractUsdaTimeSampleBlocks(usda);
    assert.ok(blocks.length > 0, `${name}: expected animated Xform timeSamples`);
    for (const blk of blocks) {
      assert.ok(
        blk.entries.length >= 360,
        `${name} ${blk.opName}: insufficient keyframe density (${blk.entries.length} < 360)`
      );
      if (!blk.isVec && blk.opName.startsWith("xformOp:rotate")) {
        for (let i = 1; i < blk.entries.length; i++) {
          const d = Math.abs(blk.entries[i][1] - blk.entries[i - 1][1]);
          assert.ok(d <= 3.0, `${name} ${blk.opName}: rotation step ${d}° risks quaternion slerp flip`);
        }
      }
      if (blk.isVec && blk.opName === "xformOp:translate") {
        let maxStep = 0;
        let movingSegments = 0;
        for (let i = 1; i < blk.entries.length; i++) {
          const step = dist3(blk.entries[i][1], blk.entries[i - 1][1]);
          if (step > maxStep) maxStep = step;
          if (step > 1e-7) movingSegments++;
        }
        const wrapStep = dist3(blk.entries[blk.entries.length - 1][1], blk.entries[0][1]);
        assert.ok(
          maxStep <= maxTranslateStep,
          `${name}: disconnected trajectory jump (${maxStep.toFixed(5)}m > ${maxTranslateStep}m)`
        );
        assert.ok(
          wrapStep <= maxTranslateStep,
          `${name}: loop-wrap teleport (${wrapStep.toFixed(5)}m > ${maxTranslateStep}m)`
        );
        assert.ok(
          movingSegments > blk.entries.length * 0.96,
          `${name}: translation froze in stationary plateau (${movingSegments}/${blk.entries.length} moving)`
        );
      }
    }
  }
});
