#!/usr/bin/env node
// Lagopus Headless Node.js CLI Video Renderer (Zero external npm dependencies)
// Drives local Chrome Metal WebGPU via CDP to render deterministic frame-exact
// VR180 / VR360 / 2D videos + slow generative ambient BGM, then encodes into:
//   - Moon Player / Skybox HEVC hvc1 .mp4 (*_180_LR.mp4 / *_360_TB.mp4)
//   - Apple Vision Pro native MV-HEVC .mov (HalfEquirectangular 180° / Equirectangular 360°)
//
// Usage:
//   node scripts/render-vr.mjs --demo dyson-orb-360 --mode vr360 --duration 8 --format moonplayer
//   node scripts/render-vr.mjs --demo apollonian-cathedral --mode vr180 --preset 90fps-4k --duration 8 --format both

import { spawn, spawnSync } from "node:child_process";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { VR180_PRESETS } from "./encode-vr180.mjs";
import { VR360_PRESETS } from "./encode-vr360.mjs";
import { SPATIAL_PRESETS } from "./encode-spatial.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "..");
const distDir = path.join(repoRoot, "dist");

const MIME_TYPES = {
  ".html": "text/html; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".mjs": "application/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".wasm": "application/wasm",
};

function printHelp() {
  console.log(`Lagopus Headless Node.js WebGPU VR Renderer
Usage:
  node scripts/render-vr.mjs [options]

Options:
  --demo <id>           Demo ID (e.g. dyson-orb-360, biolum-abyss-360, mirror-lattice-360,
                        apollonian-cathedral, kaliset-sanctuary, mandelbox-vault, lorenz-attractor)
                        [default: dyson-orb-360]
  --mode <mode>         vr180 | vr360 | 2d [default: vr360]
  --preset <name>       VR180: 60fps-8k (default, 3840x3840/eye), 90fps-6k (2880x2880/eye), 90fps-4k
                        VR360: 60fps-6k (default, 5760x2880/eye), 90fps-4k, 60fps-4k
                        Spatial: 4k-60 (default, 3840x2160/eye), 2k-60, 1080p-60
  --format <fmt>        moonplayer (*_180_LR.mp4 / *_360_TB.mp4) [default], mvhevc (.mov), or both
  --duration <sec>      Video duration in seconds [default: 8]
  --fps <N>             Override capture FPS
  --eye <N>             Override WebGPU capture eyeSize (VR180) or eyeWidth (VR360)
  --ipd <N>             Stereo IPD in world units [default: 18.0]
  --bgm <mood>          auto | cosmic | crystal | deep-sea | quantum | cathedral | mute [default: auto]
  --out <dir>           Output directory [default: ./exports]
  --open                Open output folder in Finder when finished`);
}

function findChromeBinary() {
  if (process.env.CHROME_PATH && fs.existsSync(process.env.CHROME_PATH)) {
    return process.env.CHROME_PATH;
  }
  const candidates = [
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    "/Applications/Chromium.app/Contents/MacOS/Chromium",
    "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge",
    "/usr/bin/google-chrome",
    "/usr/bin/chromium",
    "/usr/bin/chromium-browser",
  ];
  for (const c of candidates) {
    if (fs.existsSync(c)) return c;
  }
  throw new Error("Chrome/Chromium binary not found. Set CHROME_PATH=/path/to/chrome.");
}

function startStaticServer(rootDir) {
  return new Promise((resolve, reject) => {
    const server = http.createServer((req, res) => {
      const urlPath = new URL(req.url, "http://127.0.0.1").pathname;
      let filePath = path.join(rootDir, urlPath === "/" ? "index.html" : urlPath);
      if (!filePath.startsWith(rootDir)) {
        res.writeHead(403);
        res.end("Forbidden");
        return;
      }
      if (!fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
        filePath = path.join(rootDir, "index.html");
      }
      const ext = path.extname(filePath).toLowerCase();
      res.writeHead(200, { "Content-Type": MIME_TYPES[ext] || "application/octet-stream" });
      fs.createReadStream(filePath).pipe(res);
    });
    server.on("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const addr = server.address();
      resolve({ server, port: addr.port });
    });
  });
}

class CdpClient {
  constructor(wsUrl) {
    this.wsUrl = wsUrl;
    this.nextId = 1;
    this.pending = new Map();
    this.ws = null;
  }

  connect() {
    return new Promise((resolve, reject) => {
      const ws = new WebSocket(this.wsUrl);
      this.ws = ws;
      ws.addEventListener("open", () => resolve());
      ws.addEventListener("error", (ev) => reject(new Error(`CDP WebSocket error: ${ev.message || "failed"}`)));
      ws.addEventListener("message", (ev) => {
        const msg = JSON.parse(String(ev.data));
        if (msg.method === "Runtime.consoleAPICalled" && msg.params) {
          const lvl = msg.params.type;
          if (lvl === "error" || lvl === "warning") {
            const txt = (msg.params.args || []).map((a) => a.value ?? a.description ?? "").join(" ");
            if (txt) console.error(`[chrome ${lvl}] ${txt}`);
          }
        }
        if (msg.id && this.pending.has(msg.id)) {
          const { resolve: res, reject: rej } = this.pending.get(msg.id);
          this.pending.delete(msg.id);
          if (msg.error) {
            rej(new Error(`CDP error (${msg.error.code}): ${msg.error.message}`));
          } else {
            res(msg.result);
          }
        }
      });
    });
  }

  send(method, params = {}, sessionId = undefined) {
    return new Promise((resolve, reject) => {
      const id = this.nextId++;
      this.pending.set(id, { resolve, reject });
      const payload = { id, method, params };
      if (sessionId) payload.sessionId = sessionId;
      this.ws.send(JSON.stringify(payload));
    });
  }

  close() {
    if (this.ws && this.ws.readyState <= 1) {
      this.ws.close();
    }
  }
}

function launchHeadlessChrome(chromeBin, profileDir) {
  return new Promise((resolve, reject) => {
    const chromeArgs = [
      "--headless=new",
      "--remote-debugging-port=0",
      `--user-data-dir=${profileDir}`,
      "--enable-unsafe-webgpu",
      "--use-angle=metal",
      "--autoplay-policy=no-user-gesture-required",
      "--disable-background-timer-throttling",
      "--disable-renderer-backgrounding",
      "--disable-backgrounding-occluded-windows",
      "--no-first-run",
      "--no-default-browser-check",
      "--window-size=1280,720",
      "about:blank",
    ];
    const proc = spawn(chromeBin, chromeArgs, { stdio: ["ignore", "pipe", "pipe"] });
    let stderrBuf = "";
    let resolved = false;
    const timeout = setTimeout(() => {
      if (!resolved) {
        proc.kill("SIGKILL");
        reject(new Error(`Timed out waiting for Chrome DevTools WS.\n${stderrBuf}`));
      }
    }, 15000);

    proc.stderr.on("data", (chunk) => {
      const text = chunk.toString("utf8");
      stderrBuf += text;
      const match = stderrBuf.match(/DevTools listening on (ws:\/\/[^\s]+)/);
      if (match && !resolved) {
        resolved = true;
        clearTimeout(timeout);
        resolve({ proc, wsUrl: match[1] });
      }
    });
    proc.on("exit", (code) => {
      if (!resolved) {
        clearTimeout(timeout);
        reject(new Error(`Chrome exited early (${code}):\n${stderrBuf}`));
      }
    });
  });
}

async function waitForDownloadedWebm(dir, timeoutMs = 30000) {
  const start = Date.now();
  let lastSize = -1;
  let stableCount = 0;
  while (Date.now() - start < timeoutMs) {
    const files = fs.readdirSync(dir).filter((f) => f.endsWith(".webm") && !f.endsWith(".crdownload"));
    if (files.length > 0) {
      const full = path.join(dir, files[0]);
      const sz = fs.statSync(full).size;
      if (sz > 0 && sz === lastSize) {
        stableCount += 1;
        if (stableCount >= 3) return full;
      } else {
        lastSize = sz;
        stableCount = 0;
      }
    }
    await new Promise((r) => setTimeout(r, 250));
  }
  throw new Error(`Timed out waiting for downloaded .webm in ${dir}`);
}

async function main() {
  const args = process.argv.slice(2);
  if (args.includes("-h") || args.includes("--help")) {
    printHelp();
    process.exit(0);
  }

  let demo = "dyson-orb-360";
  let mode = "vr360";
  let presetName = null;
  let formatMode = "moonplayer";
  let durationSec = 8;
  let fpsOverride = null;
  let eyeOverride = null;
  let ipd = 18.0;
  let bgmMood = "auto";
  let outDir = path.join(repoRoot, "exports");
  let openFinder = false;

  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (a === "--demo" && args[i + 1]) demo = args[++i];
    else if (a === "--mode" && args[i + 1]) mode = args[++i].toLowerCase();
    else if (a === "--preset" && args[i + 1]) presetName = args[++i];
    else if (a === "--format" && args[i + 1]) formatMode = args[++i].toLowerCase();
    else if (a === "--duration" && args[i + 1]) durationSec = Math.max(1, Number(args[++i]) || 8);
    else if (a === "--fps" && args[i + 1]) fpsOverride = Math.max(15, Number(args[++i]) || 60);
    else if (a === "--eye" && args[i + 1]) eyeOverride = Math.max(512, Number(args[++i]) || 2048);
    else if (a === "--ipd" && args[i + 1]) ipd = Number(args[++i]) || 18.0;
    else if (a === "--bgm" && args[i + 1]) bgmMood = args[++i];
    else if (a === "--out" && args[i + 1]) outDir = path.resolve(args[++i]);
    else if (a === "--open") openFinder = true;
  }

  if (!["vr180", "vr360", "spatial", "2d"].includes(mode)) {
    throw new Error(`Unsupported --mode "${mode}". Use vr180, vr360, spatial, or 2d.`);
  }
  if (!presetName) {
    presetName =
      mode === "vr180" ? "60fps-8k" : mode === "vr360" ? "60fps-6k" : mode === "spatial" ? "4k-60" : "4k60";
  }

  // Ensure dist/ is built
  if (!fs.existsSync(path.join(distDir, "index.html"))) {
    console.log("dist/ not found — running yarn build first...");
    const b = spawnSync("yarn", ["build"], { cwd: repoRoot, stdio: "inherit" });
    if (b.status !== 0) process.exit(b.status || 1);
  }

  fs.mkdirSync(outDir, { recursive: true });
  const tempRoot = fs.mkdtempSync(path.join(os.tmpdir(), "lagopus-render-"));
  const profileDir = path.join(tempRoot, "chrome-profile");
  const downloadDir = path.join(tempRoot, "downloads");
  fs.mkdirSync(profileDir, { recursive: true });
  fs.mkdirSync(downloadDir, { recursive: true });

  const chromeBin = findChromeBinary();
  const { server, port } = await startStaticServer(distDir);
  let chromeProc = null;
  let cdp = null;

  try {
    const launched = await launchHeadlessChrome(chromeBin, profileDir);
    chromeProc = launched.proc;
    cdp = new CdpClient(launched.wsUrl);
    await cdp.connect();

    await cdp.send("Browser.setDownloadBehavior", {
      behavior: "allow",
      downloadPath: downloadDir,
    });

    const { targetId } = await cdp.send("Target.createTarget", {
      url: `http://127.0.0.1:${port}/?tab=${encodeURIComponent(demo)}`,
    });
    const { sessionId } = await cdp.send("Target.attachToTarget", {
      targetId,
      flatten: true,
    });

    await cdp.send("Page.enable", {}, sessionId);
    await cdp.send("Runtime.enable", {}, sessionId);

    console.log(`→ Loading demo "${demo}" (${mode.toUpperCase()}) in headless Metal WebGPU Chrome...`);

    // Wait for Lagopus WebGPU optical pipeline & recorder hooks
    const waitReadyExpr = `(async () => {
      const deadline = Date.now() + 20000;
      while (Date.now() < deadline) {
        if (
          window.__lagopusRecorder &&
          window.__lagopusStepFrame &&
          window.__lagopusSetVrMode &&
          document.querySelector("canvas")
        ) {
          // Hide floating Canvas UI during headless render if desired (canvas-ui is on separate overlay canvas)
          await new Promise((r) => setTimeout(r, 1200));
          return { ok: true, adapter: Boolean(navigator.gpu) };
        }
        await new Promise((r) => setTimeout(r, 150));
      }
      throw new Error("Timed out waiting for Lagopus WebGPU hooks to initialize");
    })()`;

    const readyRes = await cdp.send(
      "Runtime.evaluate",
      { expression: waitReadyExpr, awaitPromise: true, returnByValue: true },
      sessionId
    );
    if (readyRes.exceptionDetails) {
      throw new Error(readyRes.exceptionDetails.text || "Init failed");
    }

    let renderExpr = "";
    if (mode === "vr180") {
      const preset = VR180_PRESETS[presetName];
      if (!preset) throw new Error(`Unknown VR180 preset "${presetName}"`);
      const fps = fpsOverride || preset.fps;
      const eyeSize = eyeOverride || preset.eyeW;
      console.log(
        `→ Rendering VR180 SBS (native): ${eyeSize * 2}x${eyeSize} @ ${fps}fps (${durationSec}s, ${Math.round(
          durationSec * fps
        )} frames) + BGM (${bgmMood})...`
      );
      renderExpr = `window.__lagopusRecorder.renderOfflineVR180Video({
        durationSec: ${durationSec},
        fps: ${fps},
        eyeSize: ${eyeSize},
        ipd: ${ipd},
        bitrateMbps: ${Math.max(44, preset.bitrateMbps)},
        prefix: ${JSON.stringify(`lagopus-${demo}-vr180`)},
        demoId: ${JSON.stringify(demo)},
        includeAudio: ${bgmMood !== "mute"},
        audioMood: ${JSON.stringify(bgmMood)},
      })`;
    } else if (mode === "vr360") {
      const preset = VR360_PRESETS[presetName];
      if (!preset) throw new Error(`Unknown VR360 preset "${presetName}"`);
      const fps = fpsOverride || preset.fps;
      const eyeWidth = eyeOverride || preset.eyeW;
      console.log(
        `→ Rendering VR360 Over-Under (native): ${eyeWidth}x${eyeWidth} (${eyeWidth}x${eyeWidth / 2}/eye) @ ${fps}fps (${durationSec}s, ${Math.round(
          durationSec * fps
        )} frames) + BGM (${bgmMood})...`
      );
      renderExpr = `window.__lagopusRecorder.renderOfflineVR360Video({
        durationSec: ${durationSec},
        fps: ${fps},
        eyeWidth: ${eyeWidth},
        ipd: ${ipd},
        bitrateMbps: ${Math.max(55, preset.bitrateMbps)},
        prefix: ${JSON.stringify(`lagopus-${demo}-vr360`)},
        demoId: ${JSON.stringify(demo)},
        includeAudio: ${bgmMood !== "mute"},
        audioMood: ${JSON.stringify(bgmMood)},
      })`;
    } else if (mode === "spatial") {
      const preset = SPATIAL_PRESETS[presetName];
      if (!preset) throw new Error(`Unknown Spatial Video preset "${presetName}"`);
      const fps = fpsOverride || preset.fps;
      const eyeW = eyeOverride || preset.eyeW;
      const eyeH = eyeOverride ? Math.round((eyeOverride * 9) / 16) & ~1 : preset.eyeH;
      console.log(
        `→ Rendering Apple Spatial Video SBS (native): ${eyeW * 2}x${eyeH} (${eyeW}x${eyeH}/eye) @ ${fps}fps (${durationSec}s) + BGM (${bgmMood})...`
      );
      renderExpr = `window.__lagopusRecorder.renderOfflineSpatialVideo({
        durationSec: ${durationSec},
        fps: ${fps},
        eyeW: ${eyeW},
        eyeH: ${eyeH},
        ipd: ${ipd},
        bitrateMbps: ${Math.max(36, preset.bitrateMbps)},
        prefix: ${JSON.stringify(`lagopus-${demo}-spatial`)},
        demoId: ${JSON.stringify(demo)},
        includeAudio: ${bgmMood !== "mute"},
        audioMood: ${JSON.stringify(bgmMood)},
      })`;
    } else {
      const fps = fpsOverride || 60;
      console.log(`→ Rendering 2D 4K60: 3840x2160 @ ${fps}fps (${durationSec}s) + BGM (${bgmMood})...`);
      renderExpr = `window.__lagopusRecorder.renderOfflineWebCodecsVideo({
        durationSec: ${durationSec},
        fps: ${fps},
        width: 3840,
        height: 2160,
        bitrateMbps: 44,
        prefix: ${JSON.stringify(`lagopus-${demo}-2d`)},
        demoId: ${JSON.stringify(demo)},
        includeAudio: ${bgmMood !== "mute"},
        audioMood: ${JSON.stringify(bgmMood)},
      })`;
    }

    const renderRes = await cdp.send(
      "Runtime.evaluate",
      { expression: renderExpr, awaitPromise: true, returnByValue: true },
      sessionId
    );
    if (renderRes.exceptionDetails) {
      const desc =
        renderRes.exceptionDetails.exception?.description || renderRes.exceptionDetails.text || "Render error";
      throw new Error(`WebGPU offline render failed: ${desc}`);
    }
    const meta = renderRes.result?.value || {};
    if ((meta.bytes || 0) < 1_500_000 && durationSec >= 3) {
      throw new Error(
        `Captured WebM is suspiciously small (${meta.bytes} bytes) — likely a WGSL shader error on "${demo}"!`
      );
    }
    console.log(
      `✓ WebGPU capture complete: ${meta.frames} frames (${meta.width}x${meta.height} @ ${meta.fps}fps, ${(
        (meta.bytes || 0) /
        (1024 * 1024)
      ).toFixed(2)} MB, audio=${meta.hasAudio ? meta.audioMood : "off"})`
    );

    const webmPath = await waitForDownloadedWebm(downloadDir);

    if (mode === "vr180") {
      const outStem = path.join(outDir, `${demo}-${presetName}`);
      const encArgs = [
        path.join(__dirname, "encode-vr180.mjs"),
        webmPath,
        outStem,
        "--preset",
        presetName,
        "--format",
        formatMode,
      ];
      if (!meta.hasAudio && bgmMood !== "mute") {
        encArgs.push("--bgm", bgmMood);
      }
      const res = spawnSync(process.execPath, encArgs, { stdio: "inherit" });
      if (res.status !== 0) process.exit(res.status || 1);
    } else if (mode === "vr360") {
      const outStem = path.join(outDir, `${demo}-${presetName}`);
      const encArgs = [
        path.join(__dirname, "encode-vr360.mjs"),
        webmPath,
        outStem,
        "--preset",
        presetName,
        "--format",
        formatMode,
      ];
      if (!meta.hasAudio && bgmMood !== "mute") {
        encArgs.push("--bgm", bgmMood);
      }
      const res = spawnSync(process.execPath, encArgs, { stdio: "inherit" });
      if (res.status !== 0) process.exit(res.status || 1);
    } else if (mode === "spatial") {
      const outStem = path.join(outDir, `${demo}-${presetName}`);
      const encArgs = [
        path.join(__dirname, "encode-spatial.mjs"),
        webmPath,
        outStem,
        "--preset",
        presetName,
        "--format",
        formatMode,
      ];
      if (!meta.hasAudio && bgmMood !== "mute") {
        encArgs.push("--bgm", bgmMood);
      }
      const res = spawnSync(process.execPath, encArgs, { stdio: "inherit" });
      if (res.status !== 0) process.exit(res.status || 1);
    } else {
      const outMp4 = path.join(outDir, `${demo}-4k60.mp4`);
      const ffArgs = [
        "-y",
        "-i",
        webmPath,
        "-c:v",
        "hevc_videotoolbox",
        "-b:v",
        "44M",
        "-tag:v",
        "hvc1",
        "-pix_fmt",
        "yuv420p",
        "-c:a",
        "aac",
        "-b:a",
        "192k",
        "-movflags",
        "+faststart",
        outMp4,
      ];
      const res = spawnSync("ffmpeg", ffArgs, { stdio: "inherit" });
      if (res.status !== 0) process.exit(res.status || 1);
      console.log(`✓ Saved 2D HEVC MP4: ${outMp4}`);
    }

    if (openFinder && process.platform === "darwin") {
      spawnSync("open", [outDir]);
    }
  } finally {
    if (cdp) cdp.close();
    if (chromeProc && chromeProc.exitCode === null && !chromeProc.killed) {
      await new Promise((resolve) => {
        const timer = setTimeout(() => {
          try {
            chromeProc.kill("SIGKILL");
          } catch (_e) {}
          resolve();
        }, 2000);
        chromeProc.once("exit", () => {
          clearTimeout(timer);
          resolve();
        });
        try {
          chromeProc.kill("SIGTERM");
        } catch (_e) {
          clearTimeout(timer);
          resolve();
        }
      });
    }
    server.close();
    try {
      fs.rmSync(tempRoot, { recursive: true, force: true, maxRetries: 5, retryDelay: 100 });
    } catch (_e) {}
  }
}

main().catch((err) => {
  console.error(`Error: ${err.message}`);
  process.exit(1);
});
