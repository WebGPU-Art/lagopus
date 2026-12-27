#!/usr/bin/env node
// Local HTTPS Spatial Server for Apple Vision Pro Safari WebXR testing.
// Vision Pro Safari requires a Secure Context (`https://`) over LAN Wi-Fi to expose `navigator.xr`.
// Features:
//   - Auto-generates a local self-signed TLS certificate (with SAN for all local LAN IPv4 addresses)
//   - Serves `dist/` (falling back to `public/` & workspace root) with full HTTP 206 Byte-Range support
//     (mandatory for visionOS Safari `<audio>` M4A streaming & timeline scrubbing!)

import { execFileSync } from "node:child_process";
import fs from "node:fs";
import https from "node:https";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "..");
const DIST_DIR = path.join(REPO_ROOT, "dist");
const PUBLIC_DIR = path.join(REPO_ROOT, "public");
const PORT = Number(process.env.WEBXR_PORT || 8443);

const MIME_TYPES = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".wasm": "application/wasm",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".svg": "image/svg+xml",
  ".m4a": "audio/mp4",
  ".mp4": "video/mp4",
  ".mov": "video/quicktime",
  ".wav": "audio/wav",
  ".lgpa": "application/octet-stream",
  ".lgtl": "application/octet-stream",
};

function getLanIpv4List() {
  const ips = ["127.0.0.1"];
  const nets = os.networkInterfaces();
  for (const list of Object.values(nets)) {
    for (const net of list || []) {
      if (net.family === "IPv4" && !net.internal && !ips.includes(net.address)) {
        ips.push(net.address);
      }
    }
  }
  return ips;
}

function ensureSelfSignedCert(ips) {
  const certDir = path.join(os.tmpdir(), "lagopus-webxr-tls");
  fs.mkdirSync(certDir, { recursive: true });
  const keyPath = path.join(certDir, "key.pem");
  const certPath = path.join(certDir, "cert.pem");
  const metaPath = path.join(certDir, "ips.json");
  const ipSig = JSON.stringify(ips);

  if (
    fs.existsSync(keyPath) &&
    fs.existsSync(certPath) &&
    fs.existsSync(metaPath) &&
    fs.readFileSync(metaPath, "utf8") === ipSig
  ) {
    return {
      key: fs.readFileSync(keyPath),
      cert: fs.readFileSync(certPath),
    };
  }

  const sanEntries = ["DNS:localhost", ...ips.map((ip) => `IP:${ip}`)].join(",");
  execFileSync(
    "openssl",
    [
      "req",
      "-x509",
      "-newkey",
      "rsa:2048",
      "-nodes",
      "-sha256",
      "-days",
      "30",
      "-subj",
      "/CN=Lagopus-WebXR-Local",
      "-addext",
      `subjectAltName=${sanEntries}`,
      "-keyout",
      keyPath,
      "-out",
      certPath,
    ],
    { stdio: "ignore" }
  );
  fs.writeFileSync(metaPath, ipSig, "utf8");
  return {
    key: fs.readFileSync(keyPath),
    cert: fs.readFileSync(certPath),
  };
}

function resolveSafeFile(urlPathname) {
  let decoded;
  try {
    decoded = decodeURIComponent(urlPathname);
  } catch {
    return null;
  }
  const rel = decoded === "/" ? "/webxr.html" : decoded;
  const roots = [DIST_DIR, PUBLIC_DIR];
  for (const root of roots) {
    if (!fs.existsSync(root)) continue;
    const candidate = path.resolve(root, "." + rel);
    if (candidate !== root && !candidate.startsWith(root + path.sep)) continue;
    if (fs.existsSync(candidate) && fs.statSync(candidate).isFile()) {
      return candidate;
    }
  }
  // Allow only explicit companion asset reads under `/assets/` (never unrestricted REPO_ROOT like `/.git/config`!)
  if (rel.startsWith("/assets/")) {
    const assetsRoot = path.join(REPO_ROOT, "assets");
    if (fs.existsSync(assetsRoot)) {
      const candidate = path.resolve(assetsRoot, "." + rel.slice("/assets".length));
      if (
        (candidate === assetsRoot || candidate.startsWith(assetsRoot + path.sep)) &&
        fs.existsSync(candidate) &&
        fs.statSync(candidate).isFile()
      ) {
        return candidate;
      }
    }
  }
  return null;
}

const ips = getLanIpv4List();
const tlsOpts = ensureSelfSignedCert(ips);

const server = https.createServer(tlsOpts, (req, res) => {
  let parsed;
  try {
    parsed = new URL(req.url || "/", `https://${req.headers.host || "localhost"}`);
  } catch {
    res.writeHead(400, { "Content-Type": "text/plain; charset=utf-8" });
    res.end("400 Bad Request");
    return;
  }
  const filePath = resolveSafeFile(parsed.pathname);
  if (!filePath) {
    res.writeHead(404, { "Content-Type": "text/plain; charset=utf-8" });
    res.end("404 Not Found");
    return;
  }

  const stat = fs.statSync(filePath);
  const ext = path.extname(filePath).toLowerCase();
  const contentType = MIME_TYPES[ext] || "application/octet-stream";

  res.setHeader("Accept-Ranges", "bytes");
  res.setHeader("Cache-Control", "no-cache");
  res.setHeader("Content-Type", contentType);

  if (req.method === "HEAD") {
    res.setHeader("Content-Length", stat.size);
    res.writeHead(200);
    res.end();
    return;
  }

  const range = req.headers.range;
  if (range && range.startsWith("bytes=")) {
    const [startStr, endStr] = range.slice(6).split("-");
    const start = Number.parseInt(startStr, 10);
    const end = endStr ? Number.parseInt(endStr, 10) : stat.size - 1;
    if (Number.isFinite(start) && Number.isFinite(end) && start >= 0 && end < stat.size && start <= end) {
      res.writeHead(206, {
        "Content-Range": `bytes ${start}-${end}/${stat.size}`,
        "Content-Length": end - start + 1,
      });
      fs.createReadStream(filePath, { start, end }).pipe(res);
      return;
    }
  }

  res.setHeader("Content-Length", stat.size);
  res.writeHead(200);
  fs.createReadStream(filePath).pipe(res);
});

server.listen(PORT, "0.0.0.0", () => {
  console.log("\n✨ Lagopus WebXR 6DoF Spatial Server (HTTPS Secure Context for Apple Vision Pro)");
  console.log("────────────────────────────────────────────────────────────────────────────────");
  for (const ip of ips) {
    const tag = ip === "127.0.0.1" ? "本机桌面预览" : "Vision Pro 局域网打开";
    console.log(`  • ${tag}: https://${ip}:${PORT}/webxr.html`);
  }
  console.log("────────────────────────────────────────────────────────────────────────────────");
  console.log("提示：首次在 Vision Pro Safari 打开局域网自签名 HTTPS 时，点击「显示详细信息 → 访问此网站」即可启用 WebXR。\n");
});
