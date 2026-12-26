import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { ensureRustNativeBinary } from "../scripts/render-vr.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "..");

test("single-source Rust native renderer discovers all calcit.cirru demos when cargo is available", (t) => {
  const cargoCheck = spawnSync("cargo", ["--version"], { stdio: "ignore" });
  if (cargoCheck.status !== 0) {
    t.skip("cargo toolchain not installed on this runner");
    return;
  }

  const binPath = ensureRustNativeBinary({ allowBuild: true });
  assert.ok(binPath && fs.existsSync(binPath), "expected compiled lagopus-native-render binary");

  const listRes = spawnSync(binPath, ["--repo", repoRoot, "--list-demos"], {
    encoding: "utf8",
  });
  assert.equal(listRes.status, 0, listRes.stderr || "expected --list-demos to exit 0");

  for (const requiredId of [
    "water-scatter",
    "crystal-sculpture",
    "dsl-kaleido-prism",
    "lorenz-attractor",
    "dyson-orb-360",
    "christmas-plaza-vr",
    "xianxia-sword-array-vr",
    "celestial-star-palace-vr",
    "oneill-ringworld-dock-vr",
    "spatial-cards-showcase-vr",
    "hyper-knot-geodesics-vr",
    "calabi-yau-quintic",
  ]) {
    assert.ok(
      listRes.stdout.includes(requiredId),
      `expected single-source catalog output to contain "${requiredId}"`
    );
  }
});

test("render-vr.mjs validates --format and --cam-pos upfront before dispatching renders", () => {
  const renderVrScript = path.join(repoRoot, "scripts", "render-vr.mjs");

  const badFmt = spawnSync(
    process.execPath,
    [renderVrScript, "--mode", "vr180", "--format", "invalid_fmt", "--duration", "1"],
    { encoding: "utf8" }
  );
  assert.notEqual(badFmt.status, 0, "expected invalid --format to fail fast");
  assert.match(badFmt.stderr, /Unsupported --format/i);

  const badCam = spawnSync(
    process.execPath,
    [renderVrScript, "--mode", "vr180", "--cam-pos", "0,NaN", "--duration", "1"],
    { encoding: "utf8" }
  );
  assert.notEqual(badCam.status, 0, "expected invalid --cam-pos triplet to fail fast");
  assert.match(badCam.stderr, /Invalid --cam-pos/i);
});
