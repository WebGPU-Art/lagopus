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
import {
  PLATFORM_PRESETS,
  buildHevcEncodeArgs,
  buildSourceAudioPtsArgs,
  resolvePlatformPreset,
} from "./platform-presets.mjs";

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
  const platLines = Object.values(PLATFORM_PRESETS)
    .map((p) => `    ${p.id.padEnd(14)} ${p.desc}`)
    .join("\n");
  console.log(`Lagopus Headless Node.js WebGPU VR & Multi-Platform HDR Renderer
Usage:
  node scripts/render-vr.mjs [options]

Target Platform Shortcuts (--platform <name>):
${platLines}
    (Aliases: youtube, bilibili, vimeo, quest, portrait, xiaohongshu, douyin, reels)

Options:
  --demo <id>           Demo ID (e.g. calabi-yau-quintic, polytope-120cell, e8-gosset-lattice,
                        apollonian-cathedral, dyson-orb-360, lorenz-attractor) [default: dyson-orb-360]
  --platform <name>     Apply canonical platform resolution, framerate, SSAA, 10-bit & VR metadata preset
  --mode <mode>         vr180 | vr360 | spatial | 2d | portrait [default: vr360]
  --preset <name>       VR180: youtube-8k60, youtube-5k60, deovr-6k90, 60fps-8k, 90fps-6k, 90fps-4k
                        VR360: youtube-6k60, 60fps-6k, 90fps-4k, 60fps-4k
                        Spatial: 4k-60, 2k-60, 1080p-60
  --format <fmt>        moonplayer (*_180_LR.mp4 / *_360_TB.mp4 + st3d/sv3d) [default], mvhevc (.mov), or both
  --hdr                 Render & encode 10-bit ITU-R BT.2100 Rec.2020 HLG HDR (Main 10 yuv420p10le)
  --10bit / --8bit      10-bit Main10 anti-banding HEVC [default: 10-bit] or legacy 8-bit SDR
  --ssaa <1|2|4|8>      Offline multi-subframe Halton supersampling + micro-shutter motion blur [default: 1, or 2-4 via --platform]
  --shutter <0..1>      Shutter angle fraction for multi-subframe motion blur [default: 0.5]
  --width <W>           Custom width for 2d/portrait mode
  --height <H>          Custom height for 2d/portrait mode
  --bitrate <Mbps>      Override output HEVC bitrate in Mbps
  --duration <sec>      Video duration in seconds [default: 8]
  --fps <N>             Override capture & output FPS
  --eye <N>             Override WebGPU capture eyeSize (VR180) or eyeWidth (VR360)
  --ipd <N>             Stereo IPD in world units [default: 18.0]
  --bgm <mood>          auto | ethereal | cosmic | crystal | deep-sea | quantum | cathedral | zen-garden | music-box | cyber-pulse | singing-bowl | baroque-lute | aurora-shimmer | mute [default: auto]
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
      "--js-flags=--max-old-space-size=8192",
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
  let platformName = null;
  let mode = null;
  let presetName = null;
  let formatMode = null;
  let durationSec = 8;
  let fpsOverride = null;
  let eyeOverride = null;
  let widthOverride = null;
  let heightOverride = null;
  let bitrateOverride = null;
  let hdr = false;
  let bitDepth = 10;
  let ssaaOverride = null;
  let shutter = 0.5;
  let ipd = 18.0;
  let bgmMood = "auto";
  let outDir = path.join(repoRoot, "exports");
  let openFinder = false;

  function readNumericOperand(idx, flag, { min = -Infinity, max = Infinity, integer = false } = {}) {
    const raw = args[idx + 1];
    if (raw === undefined || (raw.startsWith("-") && !/^-\d/.test(raw))) {
      throw new Error(`Missing numeric operand for ${flag}`);
    }
    const num = Number(raw);
    if (!Number.isFinite(num) || num < min || num > max) {
      throw new Error(`Invalid value "${raw}" for ${flag} (expected ${min}..${max})`);
    }
    return integer ? Math.round(num) : num;
  }

  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (a === "--demo" && args[i + 1]) demo = args[++i];
    else if (a === "--platform" && args[i + 1]) platformName = args[++i];
    else if (a === "--mode" && args[i + 1]) mode = args[++i].toLowerCase();
    else if (a === "--preset" && args[i + 1]) presetName = args[++i];
    else if (a === "--format" && args[i + 1]) formatMode = args[++i].toLowerCase();
    else if (a === "--duration") {
      durationSec = readNumericOperand(i, "--duration", { min: 0.5, max: 3600 });
      i++;
    } else if (a === "--fps") {
      fpsOverride = readNumericOperand(i, "--fps", { min: 15, max: 120, integer: true });
      i++;
    } else if (a === "--eye") {
      eyeOverride = readNumericOperand(i, "--eye", { min: 256, max: 8192, integer: true }) & ~1;
      i++;
    } else if (a === "--width") {
      widthOverride = readNumericOperand(i, "--width", { min: 256, max: 8192, integer: true }) & ~1;
      i++;
    } else if (a === "--height") {
      heightOverride = readNumericOperand(i, "--height", { min: 256, max: 8192, integer: true }) & ~1;
      i++;
    } else if (a === "--bitrate") {
      bitrateOverride = readNumericOperand(i, "--bitrate", { min: 5, max: 400 });
      i++;
    } else if (a === "--hdr") {
      hdr = true;
      bitDepth = 10;
    } else if (a === "--10bit") bitDepth = 10;
    else if (a === "--8bit") bitDepth = 8;
    else if (a === "--ssaa") {
      ssaaOverride = readNumericOperand(i, "--ssaa", { min: 1, max: 8, integer: true });
      i++;
    } else if (a === "--shutter") {
      shutter = readNumericOperand(i, "--shutter", { min: 0, max: 1 });
      i++;
    } else if (a === "--ipd") {
      ipd = readNumericOperand(i, "--ipd", { min: 0, max: 120 });
      i++;
    } else if (a === "--bgm" && args[i + 1]) bgmMood = args[++i];
    else if (a === "--out" && args[i + 1]) outDir = path.resolve(args[++i]);
    else if (a === "--open") openFinder = true;
  }

  let platform = null;
  if (platformName) {
    platform = resolvePlatformPreset(platformName);
    if (!platform) {
      throw new Error(
        `Unknown --platform "${platformName}". Valid: ${Object.keys(PLATFORM_PRESETS).join(", ")}`
      );
    }
    if (!mode) mode = platform.mode;
    if (!presetName && platform.vrPreset && mode === platform.mode) {
      presetName = platform.vrPreset;
    }
    if (!formatMode && platform.format && platform.format !== "mp4") formatMode = platform.format;
    if (bitDepth !== 8 && platform.bitDepth) bitDepth = platform.bitDepth;
  }

  if (!mode) mode = "vr360";
  if (!formatMode) formatMode = "moonplayer";
  const ssaa = ssaaOverride ?? (platform ? platform.ssaa : 1);

  if (!["vr180", "vr360", "spatial", "2d", "portrait"].includes(mode)) {
    throw new Error(`Unsupported --mode "${mode}". Use vr180, vr360, spatial, 2d, or portrait.`);
  }
  if (
    hdr &&
    (mode === "spatial" ||
      ((mode === "vr180" || mode === "vr360") && (formatMode === "mvhevc" || formatMode === "both")))
  ) {
    throw new Error(
      `--hdr (10-bit Rec.2020 HLG) is supported for MP4 outputs (--format moonplayer or 2d/portrait), not native MV-HEVC .mov (${mode}/${formatMode}).`
    );
  }
  if (!presetName) {
    presetName =
      mode === "vr180"
        ? "60fps-8k"
        : mode === "vr360"
          ? "60fps-6k"
          : mode === "spatial"
            ? "4k-60"
            : mode === "portrait"
              ? "9x16-4k60"
              : "4k60";
  }

  // Ensure dist/ exists AND is newer than runtime/, shaders/, and calcit.cirru
  function newestMtimeMs(targetPath) {
    if (!fs.existsSync(targetPath)) return 0;
    const st = fs.statSync(targetPath);
    if (!st.isDirectory()) return st.mtimeMs;
    let maxMs = st.mtimeMs;
    for (const ent of fs.readdirSync(targetPath, { withFileTypes: true })) {
      const m = newestMtimeMs(path.join(targetPath, ent.name));
      if (m > maxMs) maxMs = m;
    }
    return maxMs;
  }
  const distIndex = path.join(distDir, "index.html");
  const distMtime = fs.existsSync(distIndex) ? fs.statSync(distIndex).mtimeMs : 0;
  const srcMtime = Math.max(
    newestMtimeMs(path.join(repoRoot, "runtime")),
    newestMtimeMs(path.join(repoRoot, "shaders")),
    newestMtimeMs(path.join(repoRoot, "calcit.cirru"))
  );
  if (!distMtime || distMtime < srcMtime) {
    console.log("dist/ is missing or older than runtime/shaders — running yarn build...");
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
      url: "about:blank",
    });
    const { sessionId } = await cdp.send("Target.attachToTarget", {
      targetId,
      flatten: true,
    });

    await cdp.send("Page.enable", {}, sessionId);
    await cdp.send("Runtime.enable", {}, sessionId);
    await cdp.send(
      "Page.navigate",
      { url: `http://127.0.0.1:${port}/?tab=${encodeURIComponent(demo)}` },
      sessionId
    );

    console.log(`→ Loading demo "${demo}" (${mode.toUpperCase()}) in headless Metal WebGPU Chrome...`);

    // Wait for Lagopus WebGPU optical pipeline & recorder hooks (retry transparently if navigation swaps context)
    const waitReadyExpr = `(async () => {
      const deadline = Date.now() + 25000;
      while (Date.now() < deadline) {
        if (
          location.href.startsWith("http://127.0.0.1:") &&
          window.__lagopusRecorder &&
          window.__lagopusStepFrame &&
          window.__lagopusSetVrMode &&
          typeof window.__lagopusSetHdrMode === "function" &&
          typeof window.__lagopusSetSsaa === "function" &&
          document.querySelector("canvas")
        ) {
          await new Promise((r) => setTimeout(r, 1200));
          return { ok: true, adapter: Boolean(navigator.gpu) };
        }
        await new Promise((r) => setTimeout(r, 150));
      }
      throw new Error("Timed out waiting for Lagopus WebGPU hooks to initialize");
    })()`;

    let readyRes = null;
    for (let attempt = 0; attempt < 4; attempt++) {
      try {
        readyRes = await cdp.send(
          "Runtime.evaluate",
          { expression: waitReadyExpr, awaitPromise: true, returnByValue: true },
          sessionId
        );
        break;
      } catch (err) {
        if (String(err.message || "").includes("Execution context was destroyed") && attempt < 3) {
          await new Promise((r) => setTimeout(r, 400));
          continue;
        }
        throw err;
      }
    }
    if (readyRes.exceptionDetails) {
      throw new Error(readyRes.exceptionDetails.text || "Init failed");
    }

    const hdrTag = hdr ? "HLG-HDR10bit" : `${bitDepth}bit-SDR`;
    let renderExpr = "";
    let target2dW = 3840;
    let target2dH = 2160;
    let target2dFps = 60;
    let target2dBitrate = 48;
    let effectiveCaptureFps = 60;

    if (mode === "vr180") {
      const preset = VR180_PRESETS[presetName];
      if (!preset) throw new Error(`Unknown VR180 preset "${presetName}"`);
      const fps = fpsOverride || preset.fps;
      effectiveCaptureFps = fps;
      const eyeSize = eyeOverride || preset.eyeW;
      const capBitrate = Math.max(hdr ? 100 : 48, bitrateOverride || preset.bitrateMbps);
      console.log(
        `→ Rendering VR180 SBS (${hdrTag}, ${ssaa}x SSAA): ${eyeSize * 2}x${eyeSize} @ ${fps}fps (${durationSec}s, ${Math.round(
          durationSec * fps
        )} frames) + BGM (${bgmMood})...`
      );
      renderExpr = `window.__lagopusRecorder.renderOfflineVR180Video({
        durationSec: ${durationSec},
        fps: ${fps},
        eyeSize: ${eyeSize},
        ipd: ${ipd},
        bitrateMbps: ${capBitrate},
        hdr: ${hdr},
        ssaa: ${ssaa},
        shutter: ${shutter},
        prefix: ${JSON.stringify(`lagopus-${demo}-vr180`)},
        demoId: ${JSON.stringify(demo)},
        includeAudio: ${bgmMood !== "mute"},
        audioMood: ${JSON.stringify(bgmMood)},
      })`;
    } else if (mode === "vr360") {
      const preset = VR360_PRESETS[presetName];
      if (!preset) throw new Error(`Unknown VR360 preset "${presetName}"`);
      const fps = fpsOverride || preset.fps;
      effectiveCaptureFps = fps;
      const eyeWidth = eyeOverride || preset.eyeW;
      const capBitrate = Math.max(hdr ? 110 : 55, bitrateOverride || preset.bitrateMbps);
      console.log(
        `→ Rendering VR360 Over-Under (${hdrTag}, ${ssaa}x SSAA): ${eyeWidth}x${eyeWidth} (${eyeWidth}x${
          eyeWidth / 2
        }/eye) @ ${fps}fps (${durationSec}s, ${Math.round(durationSec * fps)} frames) + BGM (${bgmMood})...`
      );
      renderExpr = `window.__lagopusRecorder.renderOfflineVR360Video({
        durationSec: ${durationSec},
        fps: ${fps},
        eyeWidth: ${eyeWidth},
        ipd: ${ipd},
        bitrateMbps: ${capBitrate},
        hdr: ${hdr},
        ssaa: ${ssaa},
        shutter: ${shutter},
        prefix: ${JSON.stringify(`lagopus-${demo}-vr360`)},
        demoId: ${JSON.stringify(demo)},
        includeAudio: ${bgmMood !== "mute"},
        audioMood: ${JSON.stringify(bgmMood)},
      })`;
    } else if (mode === "spatial") {
      const preset = SPATIAL_PRESETS[presetName];
      if (!preset) throw new Error(`Unknown Spatial Video preset "${presetName}"`);
      const fps = fpsOverride || preset.fps;
      effectiveCaptureFps = fps;
      const eyeW = eyeOverride || preset.eyeW;
      const eyeH = eyeOverride ? Math.round((eyeOverride * 9) / 16) & ~1 : preset.eyeH;
      console.log(
        `→ Rendering Apple Spatial Video SBS (${ssaa}x SSAA): ${eyeW * 2}x${eyeH} (${eyeW}x${eyeH}/eye) @ ${fps}fps (${durationSec}s) + BGM (${bgmMood})...`
      );
      renderExpr = `window.__lagopusRecorder.renderOfflineSpatialVideo({
        durationSec: ${durationSec},
        fps: ${fps},
        eyeW: ${eyeW},
        eyeH: ${eyeH},
        ipd: ${ipd},
        bitrateMbps: ${Math.max(36, bitrateOverride || preset.bitrateMbps)},
        hdr: false,
        ssaa: ${ssaa},
        shutter: ${shutter},
        prefix: ${JSON.stringify(`lagopus-${demo}-spatial`)},
        demoId: ${JSON.stringify(demo)},
        includeAudio: ${bgmMood !== "mute"},
        audioMood: ${JSON.stringify(bgmMood)},
      })`;
    } else {
      const isPortrait = mode === "portrait";
      const is8k2d = !isPortrait && (presetName === "8k60" || presetName === "8k");
      target2dW = widthOverride || (platform && platform.width) || (isPortrait ? 2160 : is8k2d ? 7680 : 3840);
      target2dH = heightOverride || (platform && platform.height) || (isPortrait ? 3840 : is8k2d ? 4320 : 2160);
      target2dFps = fpsOverride || (platform && platform.fps) || 60;
      target2dBitrate = bitrateOverride || (platform && platform.bitrateMbps) || (isPortrait ? 42 : is8k2d ? 82 : 48);
      console.log(
        `→ Rendering ${isPortrait ? "Vertical 9:16 Portrait" : "2D 16:9"} (${hdrTag}, ${ssaa}x SSAA): ${target2dW}x${target2dH} @ ${target2dFps}fps (${durationSec}s) + BGM (${bgmMood})...`
      );
      renderExpr = `window.__lagopusRecorder.renderOfflineWebCodecsVideo({
        durationSec: ${durationSec},
        fps: ${target2dFps},
        width: ${target2dW},
        height: ${target2dH},
        bitrateMbps: ${Math.max(hdr ? 85 : 44, target2dBitrate)},
        hdr: ${hdr},
        ssaa: ${ssaa},
        shutter: ${shutter},
        prefix: ${JSON.stringify(`lagopus-${demo}-${mode}`)},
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

    const hdrSuffix = hdr ? "-hdr" : "";
    const effectiveVrBitrate = bitrateOverride || (platform && platform.bitrateMbps) || null;
    if (mode === "vr180") {
      const stemBase = platform ? `${demo}-${platform.id}${hdrSuffix}` : `${demo}-${presetName}${hdrSuffix}`;
      const outStem = path.join(outDir, stemBase);
      const encArgs = [
        path.join(__dirname, "encode-vr180.mjs"),
        webmPath,
        outStem,
        "--preset",
        presetName,
        "--capture-fps",
        String(meta.fps || effectiveCaptureFps),
        "--format",
        formatMode,
        hdr ? "--hdr" : bitDepth === 8 ? "--8bit" : "--10bit",
      ];
      if (effectiveVrBitrate) encArgs.push("--bitrate", String(effectiveVrBitrate));
      if (!meta.hasAudio && bgmMood !== "mute") {
        encArgs.push("--bgm", bgmMood);
      }
      const res = spawnSync(process.execPath, encArgs, { stdio: "inherit" });
      if (res.status !== 0) throw new Error(`encode-vr180 exited with status ${res.status || 1}`);
    } else if (mode === "vr360") {
      const stemBase = platform ? `${demo}-${platform.id}${hdrSuffix}` : `${demo}-${presetName}${hdrSuffix}`;
      const outStem = path.join(outDir, stemBase);
      const encArgs = [
        path.join(__dirname, "encode-vr360.mjs"),
        webmPath,
        outStem,
        "--preset",
        presetName,
        "--capture-fps",
        String(meta.fps || effectiveCaptureFps),
        "--format",
        formatMode,
        hdr ? "--hdr" : bitDepth === 8 ? "--8bit" : "--10bit",
      ];
      if (effectiveVrBitrate) encArgs.push("--bitrate", String(effectiveVrBitrate));
      if (!meta.hasAudio && bgmMood !== "mute") {
        encArgs.push("--bgm", bgmMood);
      }
      const res = spawnSync(process.execPath, encArgs, { stdio: "inherit" });
      if (res.status !== 0) throw new Error(`encode-vr360 exited with status ${res.status || 1}`);
    } else if (mode === "spatial") {
      const outStem = path.join(outDir, `${demo}-${presetName}`);
      const encArgs = [
        path.join(__dirname, "encode-spatial.mjs"),
        webmPath,
        outStem,
        "--preset",
        presetName,
        "--capture-fps",
        String(meta.fps || effectiveCaptureFps),
        "--format",
        formatMode,
      ];
      if (!meta.hasAudio && bgmMood !== "mute") {
        encArgs.push("--bgm", bgmMood);
      }
      const res = spawnSync(process.execPath, encArgs, { stdio: "inherit" });
      if (res.status !== 0) throw new Error(`encode-spatial exited with status ${res.status || 1}`);
    } else {
      const is8kTag = target2dW >= 7680 || presetName === "8k60" || presetName === "8k";
      const tag = platform
        ? `${platform.suffix}${hdrSuffix}`
        : mode === "portrait"
          ? `9x16-4k60${hdrSuffix}`
          : `${is8kTag ? "8k60" : "4k60"}${hdrSuffix}`;
      const outMp4 = path.join(outDir, `${demo}-${tag}.mp4`);
      const ffArgs = [
        "-y",
        "-i",
        webmPath,
        ...buildHevcEncodeArgs({
          targetW: target2dW,
          targetH: target2dH,
          fps: target2dFps,
          bitrateMbps: target2dBitrate,
          bitDepth,
          hdr,
          exactFramePts: true,
        }),
        ...buildSourceAudioPtsArgs(webmPath),
        "-c:a",
        "aac",
        "-b:a",
        "192k",
        "-movflags",
        "+faststart",
        outMp4,
      ];
      const res = spawnSync("ffmpeg", ffArgs, { stdio: "inherit" });
      if (res.status !== 0) throw new Error(`ffmpeg 2D HEVC encode exited with status ${res.status || 1}`);
      console.log(`✓ Saved ${mode === "portrait" ? "9:16 Portrait" : "2D"} ${hdr ? "10-bit HLG HDR" : `${bitDepth}-bit`} HEVC MP4: ${outMp4}`);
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
