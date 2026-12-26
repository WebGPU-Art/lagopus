import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { ensureRustNativeBinary, resolveStaticServerTarget } from "../scripts/render-vr.mjs";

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

test("resolveStaticServerTarget rejects malformed percent-encoding, sibling-prefix traversals, and escaping symlinks", () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "lagopus-static-test-"));
  try {
    const distDir = path.join(tmp, "dist");
    const distPrivate = path.join(tmp, "dist-private");
    const assetsDir = path.join(tmp, "assets");
    const assetsPrivate = path.join(tmp, "assets-private");
    fs.mkdirSync(distDir);
    fs.mkdirSync(distPrivate);
    fs.mkdirSync(path.join(assetsDir, "cards"), { recursive: true });
    fs.mkdirSync(assetsPrivate);

    fs.writeFileSync(path.join(distDir, "index.html"), "<html></html>");
    fs.writeFileSync(path.join(distPrivate, "secret.txt"), "secret");
    fs.writeFileSync(path.join(assetsDir, "cards", "demo.json"), "{}");
    fs.writeFileSync(path.join(assetsPrivate, "secret.txt"), "secret");
    fs.symlinkSync(
      path.join(assetsPrivate, "secret.txt"),
      path.join(assetsDir, "escape-link.txt")
    );

    assert.equal(resolveStaticServerTarget(distDir, assetsDir, "/%").status, 400);
    assert.equal(
      resolveStaticServerTarget(distDir, assetsDir, "/..%2fdist-private/secret.txt").status,
      403
    );
    assert.equal(
      resolveStaticServerTarget(distDir, assetsDir, "/assets/..%2fassets-private/secret.txt").status,
      403
    );
    assert.equal(
      resolveStaticServerTarget(distDir, assetsDir, "/assets/escape-link.txt").status,
      403
    );
    assert.equal(resolveStaticServerTarget(distDir, assetsDir, "/index.html").status, 200);
    assert.equal(
      resolveStaticServerTarget(distDir, assetsDir, "/assets/cards/demo.json").status,
      200
    );
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});
