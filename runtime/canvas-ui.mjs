// Lagopus Canvas Floating Menu UI (Zero DOM clutter, HiDPI Canvas 2D overlay)
// Crisp ASCII/English typography + Mouse hover/click/drag + Full Gamepad & Keyboard navigation.

import {
  startCanvasRecording,
  stopCanvasRecording,
  captureCanvasPng,
  exportAmbientWav,
  renderOfflineWebCodecsVideo,
  renderOfflineVR180Video,
  renderOfflineVR360Video,
  isRecording,
  pickSupportedVideoFormat,
} from "./video-recorder.mjs";
import {
  AMBIENT_MOOD_LABELS,
  resolveMoodForDemo,
  sharedAmbientAudio,
} from "./audio-synth.mjs";
import {
  capture_camera_bookmark_$x_ as captureCameraBookmark,
  clear_camera_bookmarks_$x_ as clearCameraBookmarks,
  get_camera_bookmark_count as getCameraBookmarkCount,
  autopilot_enabled_$q_ as isAutopilotEnabled,
  set_autopilot_enabled_$x_ as setAutopilotEnabled,
  start_lorenz_flythrough_$x_ as startLorenzFlythrough,
  poll_camera_gamepad_$x_ as pollCameraGamepad,
} from "../js-out/lagopus.camera-rig.mjs";

const ASCII_DEMO_NAMES = {
  "water-scatter": "WATER SCATTER",
  "cyclone-sphere": "CYCLONE SPHERE",
  "tyndall-beams": "TYNDALL BEAMS",
  "prism-chamber": "PRISM CHAMBER",
  "crystal-sculpture": "CRYSTAL MESH",
  "mesh-nebula": "MESH NEBULA",
  "dsl-kaleido-prism": "DSL KALEIDO",
  "ribbon-prism": "3D RIBBONS",
  "lorenz-attractor": "LORENZ FLYTHROUGH",
  "fractal-zoom": "FRACTAL INFINITE",
  "kleinian-limit": "KLEINIAN LIMIT",
  "apollonian-twist": "APOLLONIAN TWIST",
  "hopf-fibration": "HOPF FIBRATION",
  "gyroid-cathedral": "GYROID SURFACE",
  "quantum-orbital": "QUANTUM ORBITAL",
  "quaternion-julia": "QUATERNION JULIA",
  "blackhole-lens": "GRAVITY LENS",
  "curl-aurora": "CURL AURORA",
  "hyperbolic-dome": "HYPERBOLIC H3",
  "apollonian-cathedral": "APOL CATHEDRAL",
  "kaliset-sanctuary": "KALISET TEMPLE",
  "mandelbox-vault": "MANDELBOX VAULT",
  "dyson-orb-360": "DYSON ORB 360",
  "biolum-abyss-360": "ABYSS DOME 360",
  "mirror-lattice-360": "LATTICE 360",
  "menger-tunnel": "MENGER TUNNEL",
  "sierpinski-vault": "SIERPINSKI VAULT",
  "schottky-arch": "SCHOTTKY ARCH",
  "truchet-tubes": "TRUCHET TUBES",
  "voronoi-cavern": "VORONOI CAVERN",
  "gyroid-reef": "GYROID REEF",
  "nebula-flight": "NEBULA FLIGHT",
  "escher-lattice": "ESCHER LATTICE",
  "circuit-trench": "CIRCUIT TRENCH",
  "cathedral-glass-vr": "STAINED GLASS",
  "torii-lantern-vr": "TORII LANTERNS",
  "bamboo-mist-vr": "BAMBOO MIST",
  "kinetic-orrery-vr": "CELESTIAL ORRERY",
  "jellyfish-bloom-vr": "JELLYFISH BLOOM",
  "christmas-plaza-vr": "100M XMAS PLAZA",
  "christmas-plaza-202m-vr": "202.7M XMAS TREE",
  "xianxia-sword-array-vr": "72 FLYING SWORDS",
  "celestial-star-palace-vr": "STAR PALACE VR",
  "oneill-ringworld-dock-vr": "ONEILL DOCK VR",
  "hyper-knot-geodesics-vr": "4D KNOTS & 600C",
  "calabi-yau-quintic": "CALABI YAU 6D",
  "polytope-120cell": "4D 120-CELL",
  "e8-gosset-lattice": "8D E8 LATTICE",
  "clifford-duoprism": "4D CLIFFORD TORI",
  "hyperbolic-4d-honeycomb": "H3 COXETER CELL",
  "riemann-minimal-helicoid": "BONNET CALYX 4D",
  control: "3D WIDGETS",
};

const GROUP_BADGE_META = {
  optics: { tag: "OPTICS", color: "#2dd4bf" },
  "mesh-optics": { tag: "MESH", color: "#f472b6" },
  "dsl-optics": { tag: "DSL", color: "#fbbf24" },
  klein: { tag: "KLEIN", color: "#60a5fa" },
  packing: { tag: "PACKING", color: "#e879f9" },
  topo: { tag: "TOPO", color: "#38bdf8" },
  minimal: { tag: "MINIMAL", color: "#34d399" },
  quantum: { tag: "QUANTUM", color: "#22d3ee" },
  hyper4d: { tag: "HYPER4D", color: "#fb923c" },
  relativ: { tag: "RELATIV", color: "#facc15" },
  fluid: { tag: "FLUID", color: "#4ade80" },
  "non-euc": { tag: "NON-EUC", color: "#a78bfa" },
  "apol-vr": { tag: "APOL-VR", color: "#f59e0b" },
  kaliset: { tag: "KALISET", color: "#ec4899" },
  "kifs-vr": { tag: "KIFS-VR", color: "#38bdf8" },
  "vr360-sf": { tag: "360-SF", color: "#fbbf24" },
  "vr360-bio": { tag: "360-BIO", color: "#2dd4bf" },
  "vr360-3d": { tag: "360-3D", color: "#c084fc" },
  "st-vr180": { tag: "ST-180", color: "#38bdf8" },
  "orig-180": { tag: "ART-180", color: "#fb7185" },
  highdim: { tag: "HIGHDIM", color: "#f59e0b" },
  classic: { tag: "3D", color: "#64748b" },
};

const PALETTE_NAMES = [
  "ORIGINAL",
  "CYBER SUNSET",
  "DEEP ABYSS",
  "CATHEDRAL GOLD",
  "PRISM RAINBOW",
];

const SECTIONS = ["DEMOS", "PARAMS", "FX & REC"];

function toAsciiLabel(id, fallback) {
  if (ASCII_DEMO_NAMES[id]) return ASCII_DEMO_NAMES[id];
  const src = String(id || fallback || "ITEM");
  return src.replace(/[_-]+/g, " ").toUpperCase();
}

function formatSec(sec) {
  const m = String(Math.floor(sec / 60)).padStart(2, "0");
  const s = String(sec % 60).padStart(2, "0");
  return `${m}:${s}`;
}

function roundRect(ctx, x, y, w, h, r) {
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.arcTo(x + w, y, x + w, y + h, r);
  ctx.arcTo(x + w, y + h, x, y + h, r);
  ctx.arcTo(x, y + h, x, y, r);
  ctx.arcTo(x, y, x + w, y, r);
  ctx.closePath();
}

export class LagopusCanvasUI {
  constructor() {
    this.canvas = null;
    this.ctx = null;
    this.open = true;
    this.sectionIdx = 0; // 0: DEMOS, 1: PARAMS, 2: FX & REC
    this.focusIdx = 0;
    this.scrollOffset = 0;
    this.hoverItemIdx = -1;
    this.draggingSlider = null; // { item, rect }

    this.tabsList = [];
    this.activeTab = "";
    this.handle = null;
    this.onSelectTab = null;
    this.statusMsg = "";
    this.statusColor = "#7dd3fc";
    this.recElapsedSec = 0;
    this.offlineSsaa = 2;
    this.offlineHdr = false;

    // Layout geometry (CSS pixels)
    this.pillRect = { x: 14, y: 14, w: 290, h: 32 };
    this.panelRect = { x: 14, y: 54, w: 296, h: 468 };
    this.tabRects = [];
    this.itemRects = [];
    this.tacticRects = []; // Bottom-center quick-switch bar when active demo exposes `:tactic`
    this.protoRects = [];  // Top-center quick prototype switcher across multi-chapter showcase prototypes

    // Gamepad edge-detection state
    this.prevButtons = [];
    this.lastRepeatMs = 0;
    this.rafId = null;
    this.hiddenFileInput = null;
    this.initialized = false;
  }

  ensureMounted() {
    if (this.initialized) return;
    this.initialized = true;

    // Remove legacy DOM HUDs if present
    const oldNav = document.getElementById("lagopus-optics-hud");
    if (oldNav) oldNav.remove();
    const oldPanel = document.getElementById("lagopus-params-hud");
    if (oldPanel) oldPanel.remove();

    const canvas = document.createElement("canvas");
    canvas.id = "lagopus-ui-canvas";
    Object.assign(canvas.style, {
      position: "fixed",
      inset: "0",
      width: "100vw",
      height: "100vh",
      zIndex: "30",
      pointerEvents: "none",
    });
    document.body.appendChild(canvas);
    this.canvas = canvas;
    this.ctx = canvas.getContext("2d");

    // Hidden file input triggered by [ IMPORT MESH ] canvas button
    const fileInput = document.createElement("input");
    fileInput.type = "file";
    fileInput.accept = ".glb,.gltf,.obj,.stl,.ply";
    fileInput.style.display = "none";
    fileInput.onchange = async () => {
      const f = fileInput.files && fileInput.files[0];
      if (!f || !this.handle || !this.handle.hasMesh) return;
      try {
        const meshLabel = await this.handle.replaceMeshFromFile(f);
        this.setStatus(`LOADED: ${meshLabel}`, "#86efac");
      } catch (err) {
        this.setStatus(`ERR: ${err.message}`, "#fca5a5");
      }
      fileInput.value = "";
    };
    document.body.appendChild(fileInput);
    this.hiddenFileInput = fileInput;

    this.resize();
    window.addEventListener("resize", () => this.resize());
    this.bindInputEvents();
    this.startLoop();

    // Expose programmatic hook for testing / scripting
    window.__lagopusCanvasUI = this;
  }

  resize() {
    if (!this.canvas) return;
    const dpr = window.devicePixelRatio || 1;
    const w = window.innerWidth;
    const h = window.innerHeight;
    this.canvas.width = Math.max(1, Math.floor(w * dpr));
    this.canvas.height = Math.max(1, Math.floor(h * dpr));
    this.panelRect.h = Math.min(486, Math.max(280, h - 72));
  }

  setStatus(msg, color = "#7dd3fc") {
    this.statusMsg = String(msg).slice(0, 40);
    this.statusColor = color;
  }

  sync(tabsList, activeTab, activeRenderObj, onSelect) {
    this.ensureMounted();
    this.tabsList = Array.isArray(tabsList) ? tabsList : [];
    const tabChanged = this.activeTab !== activeTab;
    this.activeTab = activeTab;
    this.handle = activeRenderObj && activeRenderObj.opticsHandle ? activeRenderObj.opticsHandle : null;
    this.onSelectTab = onSelect;
    if (tabChanged) {
      this.statusMsg = "";
      sharedAmbientAudio.setDemo(activeTab);
      if (activeTab === "lorenz-attractor") {
        startLorenzFlythrough();
      }
      if (!this.handle && this.sectionIdx > 0) {
        this.sectionIdx = 0;
        this.focusIdx = 0;
      }
    }
  }

  getActiveItems() {
    if (this.sectionIdx === 0) {
      return this.tabsList.map((t) => ({
        kind: "demo",
        id: t.id,
        label: toAsciiLabel(t.id, t.label),
        group: t.group,
        active: t.id === this.activeTab,
      }));
    }

    if (this.sectionIdx === 1) {
      if (!this.handle) {
        return [{ kind: "info", label: "SELECT AN OPTICS DEMO FOR PARAMS" }];
      }
      const vals = this.handle.getParamValues();
      const items = this.handle.paramsSpec.map((spec, idx) => ({
        kind: "slider",
        label: toAsciiLabel(spec.key, spec.label),
        min: spec.min,
        max: spec.max,
        step: spec.step || 0.01,
        get: () => vals[idx],
        set: (v) => this.handle.setParam(idx, v),
      }));
      items.push({
        kind: "action",
        label: "[ MUTATE PARAMS ]",
        accent: "#fbbf24",
        run: () => {
          this.handle.mutateParams();
          this.setStatus("PARAMS MUTATED", "#fde68a");
        },
      });
      items.push({
        kind: "action",
        label: "[ RESET PARAMS ]",
        run: () => {
          this.handle.resetParams();
          this.setStatus("PARAMS RESET", "#7dd3fc");
        },
      });
      items.push({
        kind: "action",
        label: "[ RESET PARTICLES ]",
        run: () => {
          this.handle.resetParticles();
          this.setStatus("PARTICLES RE-INITIALIZED", "#99f6e4");
        },
      });
      items.push({
        kind: "action",
        label: "[ COPY SHARE URL ]",
        run: () => this.copyShareUrl(),
      });
      items.push({
        kind: "action",
        label: "[ EXPORT PRESET JSON ]",
        run: () => {
          const blob = new Blob([this.handle.exportPresetJson(this.activeTab)], {
            type: "application/json",
          });
          const u = URL.createObjectURL(blob);
          const a = document.createElement("a");
          a.href = u;
          a.download = `lagopus-preset-${this.activeTab}.json`;
          a.click();
          setTimeout(() => URL.revokeObjectURL(u), 2000);
          this.setStatus("EXPORTED PRESET JSON", "#86efac");
        },
      });
      if (this.handle.hasMesh) {
        items.push({
          kind: "action",
          label: "[ IMPORT MESH .GLB/.OBJ/.STL/.PLY ]",
          accent: "#f472b6",
          run: () => this.hiddenFileInput && this.hiddenFileInput.click(),
        });
      }
      return items;
    }

    // Section 2: FX & REC
    const items = [];
    if (this.handle) {
      const fx = this.handle.getPostFxValues();
      items.push({
        kind: "slider",
        label: "BLOOM GLOW",
        min: 0,
        max: 2.0,
        step: 0.05,
        get: () => fx[7],
        set: (v) => this.handle.setPostFx(7, v),
      });
      items.push({
        kind: "slider",
        label: "BLOOM THRESH",
        min: 0.3,
        max: 1.4,
        step: 0.02,
        get: () => fx[8],
        set: (v) => this.handle.setPostFx(8, v),
      });
      items.push({
        kind: "slider",
        label: "ANAMORPHIC",
        min: 0,
        max: 1.0,
        step: 0.04,
        get: () => fx[10],
        set: (v) => this.handle.setPostFx(10, v),
      });
      items.push({
        kind: "slider",
        label: "FEEDBACK",
        min: 0,
        max: 0.94,
        step: 0.02,
        get: () => fx[0],
        set: (v) => this.handle.setPostFx(0, v),
      });
      items.push({
        kind: "slider",
        label: "LENS CA",
        min: 0,
        max: 2.2,
        step: 0.05,
        get: () => fx[2],
        set: (v) => this.handle.setPostFx(2, v),
      });
      items.push({
        kind: "slider",
        label: "FILM GRAIN",
        min: 0,
        max: 0.12,
        step: 0.005,
        get: () => fx[1],
        set: (v) => this.handle.setPostFx(1, v),
      });
      items.push({
        kind: "slider",
        label: "VIGNETTE",
        min: 0,
        max: 1.0,
        step: 0.02,
        get: () => fx[3],
        set: (v) => this.handle.setPostFx(3, v),
      });
      items.push({
        kind: "cycle",
        label: "PALETTE",
        getLabel: () => PALETTE_NAMES[Math.round(fx[4])] || "ORIGINAL",
        stepBy: (delta) => {
          const next = (Math.round(fx[4]) + delta + PALETTE_NAMES.length) % PALETTE_NAMES.length;
          this.handle.setPostFx(4, next);
        },
      });
    }

    // Generative Slow Ambient Music Controls (for live preview & synchronized video export)
    items.push({
      kind: "action",
      label: sharedAmbientAudio.previewEnabled
        ? `[ BGM PREVIEW: ON (${sharedAmbientAudio.effectiveMood().toUpperCase()}) ]`
        : "[ BGM PREVIEW: OFF ]",
      accent: sharedAmbientAudio.previewEnabled ? "#22d3ee" : null,
      run: () => {
        sharedAmbientAudio.setDemo(this.activeTab);
        const on = sharedAmbientAudio.togglePreview();
        const eff = resolveMoodForDemo(this.activeTab, sharedAmbientAudio.mood).toUpperCase();
        this.setStatus(on ? `BGM LIVE: ${eff}` : "BGM PREVIEW MUTED", "#67e8f9");
      },
    });
    items.push({
      kind: "cycle",
      label: "BGM MOOD",
      getLabel: () => {
        if (sharedAmbientAudio.mood === "auto") {
          return `AUTO:${resolveMoodForDemo(this.activeTab, "auto").toUpperCase()}`;
        }
        return AMBIENT_MOOD_LABELS[sharedAmbientAudio.mood] || sharedAmbientAudio.mood.toUpperCase();
      },
      stepBy: (delta) => {
        sharedAmbientAudio.setDemo(this.activeTab);
        const next = sharedAmbientAudio.cycleMood(delta);
        this.setStatus(`BGM MOOD: ${next.toUpperCase()}`, "#a5f3fc");
      },
    });
    items.push({
      kind: "slider",
      label: "BGM VOLUME",
      min: 0.0,
      max: 1.0,
      step: 0.05,
      get: () => sharedAmbientAudio.volume,
      set: (v) => sharedAmbientAudio.setVolume(v),
    });

    items.push({
      kind: "action",
      label: isAutopilotEnabled() ? "[ STOP AUTOPILOT ]" : "[ START AUTOPILOT ]",
      accent: isAutopilotEnabled() ? "#38bdf8" : null,
      run: () => {
        const on = setAutopilotEnabled(!isAutopilotEnabled());
        this.setStatus(on ? "AUTOPILOT ACTIVE" : "AUTOPILOT STOPPED", "#7dd3fc");
      },
    });
    items.push({
      kind: "action",
      label: `[ + CAM BOOKMARK (${getCameraBookmarkCount()}) ]`,
      run: () => {
        const n = captureCameraBookmark();
        this.setStatus(`BOOKMARK #${n} SAVED`, "#99f6e4");
      },
    });
    items.push({
      kind: "action",
      label: "[ CLEAR BOOKMARKS ]",
      run: () => {
        clearCameraBookmarks();
        this.setStatus("BOOKMARKS CLEARED", "#94a3b8");
      },
    });
    const fmt = pickSupportedVideoFormat();
    items.push({
      kind: "action",
      label: isRecording()
        ? `[ STOP REC ${formatSec(this.recElapsedSec)} ]`
        : `[ REC ${fmt ? fmt.ext.toUpperCase() : "VIDEO"} 60FPS ]`,
      accent: isRecording() ? "#fb7185" : "#34d399",
      run: () => this.toggleRecording(),
    });
    const vrModes = ["off", "vr180", "vr360", "spatial"];
    const vrLabels = { off: "OFF (2D)", vr180: "VR180 SBS", vr360: "VR360 OU", spatial: "SPATIAL SBS" };
    items.push({
      kind: "cycle",
      label: "VR MODE",
      getLabel: () => {
        const cur =
          typeof window !== "undefined" && typeof window.__lagopusGetVrMode === "function"
            ? window.__lagopusGetVrMode()
            : "off";
        return vrLabels[cur] || "OFF (2D)";
      },
      stepBy: (delta) => {
        if (this.offlineBusy) {
          this.setStatus("LOCKED DURING OFFLINE EXPORT", "#fde68a");
          return;
        }
        if (typeof window !== "undefined" && typeof window.__lagopusSetVrMode === "function") {
          const cur =
            typeof window.__lagopusGetVrMode === "function" ? window.__lagopusGetVrMode() : "off";
          const idx = Math.max(0, vrModes.indexOf(cur));
          const next = vrModes[(idx + delta + vrModes.length) % vrModes.length];
          window.__lagopusSetVrMode(next, 18.0);
          this.setStatus(`VR MODE: ${vrLabels[next]}`, "#7dd3fc");
        }
      },
    });
    items.push({
      kind: "cycle",
      label: "OFFLINE SSAA",
      getLabel: () => `${this.offlineSsaa}X HALTON`,
      stepBy: (delta) => {
        const choices = [1, 2, 4, 8];
        const idx = Math.max(0, choices.indexOf(this.offlineSsaa));
        this.offlineSsaa = choices[(idx + delta + choices.length) % choices.length];
        this.setStatus(`OFFLINE SSAA: ${this.offlineSsaa}X`, "#99f6e4");
      },
    });
    items.push({
      kind: "cycle",
      label: "OFFLINE HDR",
      getLabel: () => (this.offlineHdr ? "HLG BT.2020" : "SDR BT.709"),
      stepBy: () => {
        this.offlineHdr = !this.offlineHdr;
        this.setStatus(
          this.offlineHdr ? "OFFLINE TRANSFER: HLG HDR" : "OFFLINE TRANSFER: SDR",
          "#fde68a"
        );
      },
    });
    items.push({
      kind: "action",
      label: "[ OFFLINE VR180 90FPS + BGM ]",
      accent: "#38bdf8",
      run: () => this.runOfflineVr180Export(),
    });
    items.push({
      kind: "action",
      label: "[ OFFLINE VR360 60FPS + BGM ]",
      accent: "#c084fc",
      run: () => this.runOfflineVr360Export(),
    });
    items.push({
      kind: "action",
      label: "[ OFFLINE 4K60 10S + BGM (WEBCODECS) ]",
      accent: "#a78bfa",
      run: () => this.runOfflineExport(),
    });
    items.push({
      kind: "action",
      label: "[ OFFLINE 9:16 SHORTS 4K60 + BGM ]",
      accent: "#fb7185",
      run: () => this.runOfflineShortsExport(),
    });
    items.push({
      kind: "action",
      label: "[ EXPORT AMBIENT WAV (30S) ]",
      accent: "#38bdf8",
      run: () => {
        const res = exportAmbientWav({
          durationSec: 30,
          demoId: this.activeTab,
          prefix: `lagopus-bgm-${this.activeTab}`,
        });
        const mb = (res.bytes / (1024 * 1024)).toFixed(1);
        this.setStatus(`SAVED WAV ${mb}MB (${res.mood.toUpperCase()})`, "#7dd3fc");
      },
    });
    items.push({
      kind: "action",
      label: "[ SNAPSHOT PNG ]",
      run: () => {
        captureCanvasPng(`lagopus-${this.activeTab}`);
        this.setStatus("SAVED PNG SNAPSHOT", "#7dd3fc");
      },
    });
    return items;
  }

  async runOfflineExport() {
    if (this.offlineBusy) return;
    this.offlineBusy = true;
    const durationSec = 10;
    const fps = 60;
    const total = durationSec * fps;
    if (this.activeTab === "lorenz-attractor") {
      startLorenzFlythrough();
    }
    const prevVr =
      typeof window !== "undefined" && typeof window.__lagopusGetVrMode === "function"
        ? window.__lagopusGetVrMode()
        : "off";
    if (typeof window !== "undefined" && typeof window.__lagopusSetVrMode === "function") {
      window.__lagopusSetVrMode("off");
    }
    this.setStatus(`OFFLINE 4K60 0/${total}...`, "#c4b5fd");
    try {
      const res = await renderOfflineWebCodecsVideo({
        durationSec,
        fps,
        width: 3840,
        height: 2160,
        bitrateMbps: this.offlineHdr ? 85 : 44,
        hdr: this.offlineHdr,
        ssaa: this.offlineSsaa,
        prefix: `lagopus-${this.activeTab}-4k60${this.offlineHdr ? "-hdr" : ""}`,
        demoId: this.activeTab,
        onProgress: (cur, tot) => {
          this.setStatus(`OFFLINE 4K60 ${cur}/${tot}`, "#c4b5fd");
        },
      });
      const mb = (res.bytes / (1024 * 1024)).toFixed(2);
      const tag = res.hasAudio ? "+BGM" : "";
      this.setStatus(`DONE 4K60${tag} ${mb}MB (${res.frames}F)`, "#86efac");
    } catch (err) {
      this.setStatus(`WEBCODECS ERR: ${err.message}`, "#fca5a5");
    } finally {
      if (typeof window !== "undefined" && typeof window.__lagopusSetVrMode === "function") {
        window.__lagopusSetVrMode(prevVr);
      }
      this.offlineBusy = false;
    }
  }

  async runOfflineShortsExport() {
    if (this.offlineBusy) return;
    this.offlineBusy = true;
    const durationSec = 10;
    const fps = 60;
    const total = durationSec * fps;
    if (this.activeTab === "lorenz-attractor") {
      startLorenzFlythrough();
    }
    const prevVr =
      typeof window !== "undefined" && typeof window.__lagopusGetVrMode === "function"
        ? window.__lagopusGetVrMode()
        : "off";
    if (typeof window !== "undefined" && typeof window.__lagopusSetVrMode === "function") {
      window.__lagopusSetVrMode("off");
    }
    this.setStatus(`SHORTS 9:16 0/${total}...`, "#fda4af");
    try {
      const res = await renderOfflineWebCodecsVideo({
        durationSec,
        fps,
        width: 2160,
        height: 3840,
        bitrateMbps: this.offlineHdr ? 75 : 42,
        hdr: this.offlineHdr,
        ssaa: this.offlineSsaa,
        prefix: `lagopus-${this.activeTab}-shorts-9x16${this.offlineHdr ? "-hdr" : ""}`,
        demoId: this.activeTab,
        onProgress: (cur, tot) => {
          this.setStatus(`SHORTS 9:16 ${cur}/${tot}`, "#fda4af");
        },
      });
      const mb = (res.bytes / (1024 * 1024)).toFixed(2);
      const tag = res.hasAudio ? "+BGM" : "";
      this.setStatus(`DONE 9:16${tag} ${mb}MB (${res.frames}F)`, "#86efac");
    } catch (err) {
      this.setStatus(`SHORTS ERR: ${err.message}`, "#fca5a5");
    } finally {
      if (typeof window !== "undefined" && typeof window.__lagopusSetVrMode === "function") {
        window.__lagopusSetVrMode(prevVr);
      }
      this.offlineBusy = false;
    }
  }

  async runOfflineVr180Export() {
    if (this.offlineBusy) {
      this.setStatus("OFFLINE RENDER IN PROGRESS", "#fde68a");
      return;
    }
    this.offlineBusy = true;
    this.setStatus("RENDERING VR180 90FPS...", "#7dd3fc");
    try {
      const res = await renderOfflineVR180Video({
        durationSec: 8,
        fps: 90,
        eyeSize: 2048, // 4096x2048 SBS @ 90fps (matches Vision Pro 90Hz OLED!)
        ipd: 18.0,
        bitrateMbps: this.offlineHdr ? 85 : 44,
        hdr: this.offlineHdr,
        ssaa: this.offlineSsaa,
        prefix: `lagopus-${this.activeTab}-vr180${this.offlineHdr ? "-hdr" : ""}`,
        demoId: this.activeTab,
        onProgress: (cur, tot) => {
          this.setStatus(`VR180 90FPS ${cur}/${tot}`, "#7dd3fc");
        },
      });
      const mb = (res.bytes / (1024 * 1024)).toFixed(2);
      const tag = res.hasAudio ? "+BGM" : "";
      this.setStatus(`DONE VR180${tag} ${mb}MB (${res.frames}F)`, "#86efac");
    } catch (err) {
      this.setStatus(`VR180 ERR: ${err.message}`, "#fca5a5");
    } finally {
      this.offlineBusy = false;
    }
  }

  async runOfflineVr360Export() {
    if (this.offlineBusy) {
      this.setStatus("OFFLINE RENDER IN PROGRESS", "#fde68a");
      return;
    }
    this.offlineBusy = true;
    this.setStatus("RENDERING VR360 60FPS...", "#d8b4fe");
    try {
      const res = await renderOfflineVR360Video({
        durationSec: 8,
        fps: 60,
        eyeWidth: 2048, // 2048x2048 Over-Under (2048x1024/eye) for fast browser export; use API for 4096x4096
        ipd: 18.0,
        bitrateMbps: this.offlineHdr ? 85 : 44,
        hdr: this.offlineHdr,
        ssaa: this.offlineSsaa,
        prefix: `lagopus-${this.activeTab}-vr360${this.offlineHdr ? "-hdr" : ""}`,
        demoId: this.activeTab,
        onProgress: (cur, tot) => {
          this.setStatus(`VR360 60FPS ${cur}/${tot}`, "#d8b4fe");
        },
      });
      const mb = (res.bytes / (1024 * 1024)).toFixed(2);
      const tag = res.hasAudio ? "+BGM" : "";
      this.setStatus(`DONE VR360${tag} ${mb}MB (${res.frames}F)`, "#86efac");
    } catch (err) {
      this.setStatus(`VR360 ERR: ${err.message}`, "#fca5a5");
    } finally {
      this.offlineBusy = false;
    }
  }

  async copyShareUrl() {
    if (!this.handle) return;
    const vals = this.handle.getParamValues();
    const pVals = [];
    for (let i = 0; i < this.handle.paramsSpec.length; i++) {
      pVals.push(Number(vals[i].toFixed(3)));
    }
    const fxVals = Array.from(this.handle.getPostFxValues().subarray(0, 5)).map((v) =>
      Number(v.toFixed(3))
    );
    const url = new URL(window.location.href);
    url.searchParams.set("tab", this.activeTab);
    url.searchParams.set("p", pVals.join(","));
    url.searchParams.set("fx", fxVals.join(","));
    window.history.replaceState(null, "", url.toString());
    try {
      await navigator.clipboard.writeText(url.toString());
      this.setStatus("COPIED SHARE URL", "#86efac");
    } catch (_e) {
      this.setStatus("URL UPDATED", "#86efac");
    }
  }

  toggleRecording() {
    if (isRecording()) {
      stopCanvasRecording();
      return;
    }
    try {
      startCanvasRecording({
        fps: 60,
        bitrateMbps: 16,
        prefix: `lagopus-${this.activeTab}`,
        demoId: this.activeTab,
        onTick: (sec) => {
          this.recElapsedSec = sec;
          this.setStatus(`REC ${formatSec(sec)} @ 16MBPS`, "#fda4af");
        },
        onStop: (filename, bytes) => {
          const mb = (bytes / (1024 * 1024)).toFixed(1);
          this.setStatus(`SAVED ${mb}MB (${filename.slice(-8)})`, "#86efac");
        },
      });
    } catch (err) {
      this.setStatus(`REC ERR: ${err.message}`, "#fca5a5");
    }
  }

  selectDemo(tabId) {
    try {
      const url = new URL(window.location.href);
      url.searchParams.set("tab", tabId);
      url.searchParams.delete("p");
      url.searchParams.delete("fx");
      window.history.replaceState(null, "", url.toString());
    } catch (_e) {}
    if (this.onSelectTab) this.onSelectTab(tabId);
  }

  activateItem(item) {
    if (!item) return;
    if (item.kind === "demo") {
      this.selectDemo(item.id);
    } else if (item.kind === "action" && item.run) {
      item.run();
    } else if (item.kind === "cycle" && item.stepBy) {
      item.stepBy(1);
    }
  }

  nudgeItem(item, dir) {
    if (!item) return;
    if (item.kind === "slider") {
      const span = item.max - item.min;
      const step = Math.max(item.step || 0.01, span * 0.04);
      const next = Math.min(item.max, Math.max(item.min, item.get() + dir * step));
      const snapped = item.step >= 1 ? Math.round(next / item.step) * item.step : next;
      item.set(snapped);
    } else if (item.kind === "cycle") {
      item.stepBy(dir);
    }
  }

  switchSection(delta) {
    this.sectionIdx = (this.sectionIdx + delta + SECTIONS.length) % SECTIONS.length;
    this.focusIdx = 0;
    this.scrollOffset = 0;
  }

  moveFocus(delta) {
    const items = this.getActiveItems();
    if (items.length === 0) return;
    this.focusIdx = (this.focusIdx + delta + items.length) % items.length;
    this.ensureFocusVisible(items.length);
  }

  ensureFocusVisible(total) {
    const maxRows = this.getVisibleRowCount();
    if (this.focusIdx < this.scrollOffset) {
      this.scrollOffset = this.focusIdx;
    } else if (this.focusIdx >= this.scrollOffset + maxRows) {
      this.scrollOffset = this.focusIdx - maxRows + 1;
    }
    this.scrollOffset = Math.max(0, Math.min(this.scrollOffset, Math.max(0, total - maxRows)));
  }

  getVisibleRowCount() {
    const listH = this.panelRect.h - 102;
    return Math.max(4, Math.floor(listH / 32));
  }

  hitTestRect(r, x, y) {
    return x >= r.x && x <= r.x + r.w && y >= r.y && y <= r.y + r.h;
  }

  isPointOverUI(x, y) {
    if (this.hitTestRect(this.pillRect, x, y)) return true;
    for (const pr of this.protoRects) {
      if (this.hitTestRect(pr.rect, x, y)) return true;
    }
    for (const tr of this.tacticRects) {
      if (this.hitTestRect(tr.rect, x, y)) return true;
    }
    if (this.open && this.hitTestRect(this.panelRect, x, y)) return true;
    return false;
  }

  applySliderPointer(sliderRef, clientX) {
    const { item, barX, barW } = sliderRef;
    const t = Math.min(1, Math.max(0, (clientX - barX) / Math.max(1, barW)));
    let val = item.min + t * (item.max - item.min);
    if (item.step) {
      val = Math.round(val / item.step) * item.step;
    }
    val = Math.min(item.max, Math.max(item.min, val));
    item.set(val);
  }

  bindInputEvents() {
    // Pointer events in capture phase: intercept ONLY when over the floating canvas UI!
    window.addEventListener(
      "pointerdown",
      (e) => {
        const x = e.clientX;
        const y = e.clientY;
        if (!this.isPointOverUI(x, y)) return;

        e.stopPropagation();
        e.preventDefault();

        // Top-left menu pill toggles menu open/close
        if (this.hitTestRect(this.pillRect, x, y)) {
          this.open = !this.open;
          return;
        }

        // Top-center Prototype Quick-Switch Bar
        for (const pr of this.protoRects) {
          if (this.hitTestRect(pr.rect, x, y)) {
            this.selectDemo(pr.tabId);
            this.setStatus(`SWITCHED: ${pr.label}`, "#fde68a");
            return;
          }
        }

        // Bottom-center Chapter / Tactic Quick-Switch Bar (active even when side menu is collapsed!)
        for (const tr of this.tacticRects) {
          if (this.hitTestRect(tr.rect, x, y)) {
            if (this.handle) {
              this.handle.setParam(tr.paramIdx, tr.value);
              this.setStatus(`MODE: ${tr.label}`, "#67e8f9");
            }
            return;
          }
        }

        if (!this.open) return;

        // Section tabs (DEMOS / PARAMS / FX & REC)
        for (let i = 0; i < this.tabRects.length; i++) {
          if (this.hitTestRect(this.tabRects[i], x, y)) {
            this.sectionIdx = i;
            this.focusIdx = 0;
            this.scrollOffset = 0;
            return;
          }
        }

        // Menu items (support both tap activation and touch/pointer vertical drag scrolling)
        for (const entry of this.itemRects) {
          if (this.hitTestRect(entry.rect, x, y)) {
            this.focusIdx = entry.idx;
            if (entry.item.kind === "slider") {
              this.draggingSlider = entry;
              this.applySliderPointer(entry, x);
            } else {
              this.pendingScrollDrag = {
                startY: y,
                startScroll: this.scrollOffset,
                moved: false,
                entry,
              };
            }
            return;
          }
        }
        // Dragging empty area inside panel also scrolls list on touch devices
        if (this.hitTestRect(this.panelRect, x, y)) {
          this.pendingScrollDrag = {
            startY: y,
            startScroll: this.scrollOffset,
            moved: false,
            entry: null,
          };
        }
      },
      { capture: true }
    );

    window.addEventListener(
      "pointermove",
      (e) => {
        const x = e.clientX;
        const y = e.clientY;
        if (this.draggingSlider) {
          e.stopPropagation();
          this.applySliderPointer(this.draggingSlider, x);
          return;
        }
        if (this.pendingScrollDrag) {
          const dy = y - this.pendingScrollDrag.startY;
          if (Math.abs(dy) >= 8) {
            this.pendingScrollDrag.moved = true;
            e.stopPropagation();
            const items = this.getActiveItems();
            const maxScroll = Math.max(0, items.length - this.getVisibleRowCount());
            const deltaRows = Math.round(-dy / 32);
            this.scrollOffset = Math.max(0, Math.min(maxScroll, this.pendingScrollDrag.startScroll + deltaRows));
          }
          return;
        }
        if (!this.open) {
          this.hoverItemIdx = -1;
          return;
        }
        let found = -1;
        for (const entry of this.itemRects) {
          if (this.hitTestRect(entry.rect, x, y)) {
            found = entry.idx;
            break;
          }
        }
        this.hoverItemIdx = found;
      },
      { capture: true }
    );

    window.addEventListener(
      "pointerup",
      () => {
        this.draggingSlider = null;
        if (this.pendingScrollDrag) {
          const drag = this.pendingScrollDrag;
          this.pendingScrollDrag = null;
          if (!drag.moved && drag.entry) {
            this.activateItem(drag.entry.item);
          }
        }
      },
      { capture: true }
    );

    window.addEventListener(
      "wheel",
      (e) => {
        if (this.open && this.hitTestRect(this.panelRect, e.clientX, e.clientY)) {
          e.stopPropagation();
          e.preventDefault();
          const items = this.getActiveItems();
          const maxRows = this.getVisibleRowCount();
          const maxScroll = Math.max(0, items.length - maxRows);
          const dir = e.deltaY > 0 ? 1 : -1;
          this.scrollOffset = Math.max(0, Math.min(maxScroll, this.scrollOffset + dir));
          return;
        }
        // Infinite continuous wheel zoom when viewing 3D fractal explorer!
        if (this.handle && this.activeTab === "fractal-zoom") {
          const zIdx = this.handle.paramsSpec.findIndex((p) => p.key === "zoom_depth");
          if (zIdx >= 0) {
            e.stopPropagation();
            e.preventDefault();
            const cur = this.handle.getParamValues()[zIdx];
            const delta = -e.deltaY * 0.0032;
            const next = Math.max(-2.0, Math.min(120.0, cur + delta));
            this.handle.setParam(zIdx, next);
            const magPow = (next * 0.30103).toFixed(1);
            this.setStatus(`INFINITE ZOOM: 10^${magPow}X`, "#7dd3fc");
          }
        }
      },
      { capture: true, passive: false }
    );

    // Keyboard mirrors Gamepad controls (M: toggle, Arrows: nav/adjust, Enter: select, [ / ]: tabs, Esc: close)
    window.addEventListener("keydown", (e) => {
      if (e.target && (e.target.tagName === "INPUT" || e.target.tagName === "TEXTAREA")) return;
      if (e.key === "m" || e.key === "M") {
        this.open = !this.open;
        return;
      }
      // Number keys 0..8 instant tactic switcher when active demo exposes `:tactic`
      if (this.handle && e.key >= "0" && e.key <= "8") {
        const tIdx = this.handle.paramsSpec.findIndex((p) => p.key === "tactic");
        if (tIdx >= 0) {
          const maxV = Math.round(this.handle.paramsSpec[tIdx].max ?? 8);
          const v = Number(e.key);
          if (v <= maxV) {
            e.preventDefault();
            this.handle.setParam(tIdx, v);
            this.setStatus(`TACTIC [${v}] SELECTED`, "#67e8f9");
            return;
          }
        }
      }
      // +/- quick zoom for 3D infinite fractal explorer
      if (this.handle && this.activeTab === "fractal-zoom" && (e.key === "=" || e.key === "+" || e.key === "-")) {
        const zIdx = this.handle.paramsSpec.findIndex((p) => p.key === "zoom_depth");
        if (zIdx >= 0) {
          e.preventDefault();
          const cur = this.handle.getParamValues()[zIdx];
          const step = e.key === "-" ? -0.35 : 0.35;
          const next = Math.max(-2.0, Math.min(120.0, cur + step));
          this.handle.setParam(zIdx, next);
          const magPow = (next * 0.30103).toFixed(1);
          this.setStatus(`INFINITE ZOOM: 10^${magPow}X`, "#7dd3fc");
          return;
        }
      }
      if (!this.open) return;
      if (e.key === "Escape") {
        this.open = false;
      } else if (e.key === "ArrowDown") {
        e.preventDefault();
        this.moveFocus(1);
      } else if (e.key === "ArrowUp") {
        e.preventDefault();
        this.moveFocus(-1);
      } else if (e.key === "ArrowLeft") {
        e.preventDefault();
        this.nudgeItem(this.getActiveItems()[this.focusIdx], -1);
      } else if (e.key === "ArrowRight") {
        e.preventDefault();
        this.nudgeItem(this.getActiveItems()[this.focusIdx], 1);
      } else if (e.key === "Enter" || e.key === " ") {
        e.preventDefault();
        this.activateItem(this.getActiveItems()[this.focusIdx]);
      } else if (e.key === "[") {
        this.switchSection(-1);
      } else if (e.key === "]") {
        this.switchSection(1);
      }
    });
  }

  pollGamepad() {
    if (typeof navigator === "undefined" || !navigator.getGamepads) return;
    const pads = navigator.getGamepads();
    let pad = null;
    for (let i = 0; i < pads.length; i++) {
      if (pads[i] && pads[i].connected) {
        pad = pads[i];
        break;
      }
    }
    if (!pad) return;

    const now = performance.now();
    const pressed = (idx) => Boolean(pad.buttons[idx] && pad.buttons[idx].pressed);
    const justPressed = (idx) => pressed(idx) && !this.prevButtons[idx];

    // Start (9) or Select/Share (8) toggles Canvas Menu
    if (justPressed(9) || justPressed(8)) {
      this.open = !this.open;
    }

    if (this.open) {
      // B / Circle (1) closes menu
      if (justPressed(1)) {
        this.open = false;
      }
      // L1 (4) / R1 (5) switch menu section tabs
      if (justPressed(4)) this.switchSection(-1);
      if (justPressed(5)) this.switchSection(1);

      // A / Cross (0) activates focused item
      if (justPressed(0)) {
        this.activateItem(this.getActiveItems()[this.focusIdx]);
      }

      // D-Pad Up (12) / Down (13) or Left Stick Y
      const stickY = pad.axes[1] || 0;
      const stickX = pad.axes[0] || 0;
      const canRepeat = now - this.lastRepeatMs > 150;

      if (justPressed(12) || (canRepeat && (pressed(12) || stickY < -0.55))) {
        this.moveFocus(-1);
        this.lastRepeatMs = now;
      } else if (justPressed(13) || (canRepeat && (pressed(13) || stickY > 0.55))) {
        this.moveFocus(1);
        this.lastRepeatMs = now;
      }

      // D-Pad Left (14) / Right (15) or Left Stick X adjusts sliders/cycles
      const curItem = this.getActiveItems()[this.focusIdx];
      if (justPressed(14) || (now - this.lastRepeatMs > 80 && (pressed(14) || stickX < -0.55))) {
        this.nudgeItem(curItem, -1);
        this.lastRepeatMs = now;
      } else if (justPressed(15) || (now - this.lastRepeatMs > 80 && (pressed(15) || stickX > 0.55))) {
        this.nudgeItem(curItem, 1);
        this.lastRepeatMs = now;
      }
    }

    this.prevButtons = pad.buttons.map((b) => Boolean(b && b.pressed));
  }

  render() {
    const ctx = this.ctx;
    if (!ctx || !this.canvas) return;

    const dpr = window.devicePixelRatio || 1;
    const w = this.canvas.width / dpr;
    const h = this.canvas.height / dpr;

    ctx.save();
    ctx.scale(dpr, dpr);
    ctx.clearRect(0, 0, w, h);
    ctx.textBaseline = "middle";

    // 1) Top-Left Floating Toggle Pill (always visible)
    const pr = this.pillRect;
    roundRect(ctx, pr.x, pr.y, pr.w, pr.h, 8);
    ctx.fillStyle = "rgba(8, 12, 24, 0.78)";
    ctx.fill();
    ctx.strokeStyle = this.open ? "rgba(125, 211, 252, 0.75)" : "rgba(255, 255, 255, 0.22)";
    ctx.lineWidth = 1;
    ctx.stroke();

    ctx.font = "600 11px ui-monospace, SFMono-Regular, Menlo, monospace";
    ctx.fillStyle = this.open ? "#7dd3fc" : "#e2e8f0";
    ctx.fillText(this.open ? "[-] MENU" : "[+] MENU", pr.x + 10, pr.y + pr.h * 0.5);

    ctx.fillStyle = "#94a3b8";
    ctx.fillText("|", pr.x + 76, pr.y + pr.h * 0.5);

    ctx.fillStyle = isRecording() ? "#fb7185" : "#99f6e4";
    const activeName = isRecording()
      ? `REC ${formatSec(this.recElapsedSec)}`
      : toAsciiLabel(this.activeTab, "LAGOPUS");
    ctx.fillText(activeName.slice(0, 18), pr.x + 88, pr.y + pr.h * 0.5);

    ctx.fillStyle = "#64748b";
    ctx.font = "500 10px ui-monospace, SFMono-Regular, Menlo, monospace";
    ctx.fillText("M / START", pr.x + pr.w - 64, pr.y + pr.h * 0.5);

    // 1A) Top-Center Multi-Chapter Prototype Switcher Bar (filtered to registered tabs & responsive on narrow viewports)
    this.protoRects = [];
    const registeredTabIds = new Set((this.tabsList || []).map((t) => t.id));
    const showcaseProtos = [
      { tabId: "xianxia-sword-array-vr", label: "七十二飞剑" },
      { tabId: "celestial-star-palace-vr", label: "云海天宫·星阵" },
      { tabId: "oneill-ringworld-dock-vr", label: "奥尼尔星环船坞" },
      { tabId: "hyper-knot-geodesics-vr", label: "四维纽结·600胞" },
    ].filter((p) => registeredTabIds.size === 0 || registeredTabIds.has(p.tabId));

    if (showcaseProtos.length > 1 && showcaseProtos.some((p) => p.tabId === this.activeTab)) {
      const pGap = 6;
      const pH = 30;
      const inlineAvailW = w - (pr.x + pr.w + 16) - 14;
      const canFitInline = inlineAvailW >= showcaseProtos.length * 104 + (showcaseProtos.length - 1) * pGap;

      if (canFitInline) {
        const pW = Math.min(
          122,
          Math.floor((inlineAvailW - (showcaseProtos.length - 1) * pGap) / showcaseProtos.length)
        );
        const totalPW = showcaseProtos.length * pW + (showcaseProtos.length - 1) * pGap;
        const pStartX = Math.max(pr.x + pr.w + 16, Math.min(w - 14 - totalPW, (w - totalPW) * 0.5));
        const pY = 15;
        showcaseProtos.forEach((sp, idx) => {
          this.protoRects.push({
            rect: { x: pStartX + idx * (pW + pGap), y: pY, w: pW, h: pH },
            tabId: sp.tabId,
            label: sp.label,
          });
        });
      } else if (!this.open) {
        // Narrow viewport fallback: wrap cleanly into rows below the top-left menu pill so every button stays inside [14, w - 14]
        const rowAvailW = Math.max(160, w - 28);
        const pCols = Math.max(1, Math.min(showcaseProtos.length, Math.floor((rowAvailW + pGap) / (96 + pGap))));
        const pW = Math.floor((rowAvailW - (pCols - 1) * pGap) / pCols);
        const basePY = pr.y + pr.h + 8;
        showcaseProtos.forEach((sp, idx) => {
          const col = idx % pCols;
          const row = Math.floor(idx / pCols);
          this.protoRects.push({
            rect: { x: 14 + col * (pW + pGap), y: basePY + row * (pH + pGap), w: pW, h: pH },
            tabId: sp.tabId,
            label: sp.label,
          });
        });
      }

      for (const sp of this.protoRects) {
        const { rect } = sp;
        const isCur = this.activeTab === sp.tabId;
        roundRect(ctx, rect.x, rect.y, rect.w, rect.h, 8);
        ctx.fillStyle = isCur ? "rgba(180, 83, 9, 0.88)" : "rgba(8, 12, 24, 0.80)";
        ctx.fill();
        ctx.strokeStyle = isCur ? "rgba(253, 224, 71, 0.95)" : "rgba(148, 163, 184, 0.28)";
        ctx.lineWidth = isCur ? 1.5 : 1;
        ctx.stroke();
        ctx.font =
          "600 11px -apple-system, BlinkMacSystemFont, 'PingFang SC', ui-monospace, sans-serif";
        ctx.fillStyle = isCur ? "#fef9c3" : "#cbd5e1";
        ctx.textAlign = "center";
        ctx.fillText(sp.label, rect.x + rect.w * 0.5, rect.y + rect.h * 0.5);
      }
      ctx.textAlign = "left";
    }

    // 1B) Bottom-Center Chapter / Tactic Quick-Switch Bar (auto-wraps rows on narrow viewports so all modes stay touchable)
    this.tacticRects = [];
    const tacticParamIdx =
      this.handle && Array.isArray(this.handle.paramsSpec)
        ? this.handle.paramsSpec.findIndex((p) => p.key === "tactic")
        : -1;
    if (tacticParamIdx >= 0) {
      const tacticCatalog = {
        "xianxia-sword-array-vr": [
          { value: 0, label: "0: 自动演武" },
          { value: 1, label: "1: 游鱼盘旋" },
          { value: 2, label: "2: 导弹齐射" },
          { value: 3, label: "3: 莲花合围" },
          { value: 4, label: "4: 螺旋分光" },
          { value: 5, label: "5: 远距分光" },
          { value: 6, label: "6: 百剑巨剑" },
          { value: 7, label: "7: 连珠剑雨" },
          { value: 8, label: "8: 霍夫剑阵" },
        ],
        "celestial-star-palace-vr": [
          { value: 0, label: "0: 自动巡礼" },
          { value: 1, label: "1: 山门远眺" },
          { value: 2, label: "2: 天街穿行" },
          { value: 3, label: "3: 浑天星枢" },
          { value: 4, label: "4: 星宿齐鸣" },
          { value: 5, label: "5: 云海俯瞰" },
        ],
        "oneill-ringworld-dock-vr": [
          { value: 0, label: "0: 自动航行" },
          { value: 1, label: "1: 巨构全貌" },
          { value: 2, label: "2: 主轴航道" },
          { value: 3, label: "3: 环形泊位" },
          { value: 4, label: "4: 跃迁编队" },
          { value: 5, label: "5: 行星视窗" },
        ],
        "hyper-knot-geodesics-vr": [
          { value: 0, label: "0: 自动拓扑" },
          { value: 1, label: "1: 环面纽结" },
          { value: 2, label: "2: 博罗梅奥" },
          { value: 3, label: "3: 六百胞体" },
          { value: 4, label: "4: 赛弗特叶" },
          { value: 5, label: "5: 八字辛流" },
        ],
      };
      const tacticModes = tacticCatalog[this.activeTab] || tacticCatalog["xianxia-sword-array-vr"];
      const curTactic = Math.round(this.handle.getParamValues()[tacticParamIdx] || 0);
      const availW = Math.max(160, w - 28);
      const gap = 4;
      const minPillW = 70;
      const maxCols = Math.max(1, Math.min(tacticModes.length, Math.floor((availW + gap) / (minPillW + gap))));
      const rowCount = Math.ceil(tacticModes.length / maxCols);
      const cols = Math.ceil(tacticModes.length / rowCount);
      const pillW = Math.min(108, Math.floor((availW - (cols - 1) * gap) / cols));
      const pillH = 30;
      const baseBarY = h - 16 - rowCount * pillH - (rowCount - 1) * gap;

      tacticModes.forEach((m, idx) => {
        const row = Math.floor(idx / cols);
        const col = idx % cols;
        const itemsInRow = Math.min(cols, tacticModes.length - row * cols);
        const rowW = itemsInRow * pillW + (itemsInRow - 1) * gap;
        const rowStartX = Math.max(14, (w - rowW) * 0.5);
        const rx = rowStartX + col * (pillW + gap);
        const ry = baseBarY + row * (pillH + gap);
        const rect = { x: rx, y: ry, w: pillW, h: pillH };
        this.tacticRects.push({ rect, paramIdx: tacticParamIdx, value: m.value, label: m.label });
        const active = curTactic === m.value;

        roundRect(ctx, rect.x, rect.y, rect.w, rect.h, 8);
        ctx.fillStyle = active ? "rgba(14, 116, 144, 0.88)" : "rgba(8, 12, 24, 0.80)";
        ctx.fill();
        ctx.strokeStyle = active ? "rgba(103, 232, 249, 0.95)" : "rgba(148, 163, 184, 0.28)";
        ctx.lineWidth = active ? 1.5 : 1;
        ctx.stroke();

        ctx.font =
          "600 11px -apple-system, BlinkMacSystemFont, 'PingFang SC', ui-monospace, sans-serif";
        ctx.fillStyle = active ? "#ecfeff" : "#cbd5e1";
        ctx.textAlign = "center";
        ctx.fillText(m.label, rect.x + rect.w * 0.5, rect.y + rect.h * 0.5);
        ctx.textAlign = "left";
      });
    }

    if (!this.open) {
      ctx.restore();
      return;
    }

    // 2) Main Floating Menu Panel
    const mr = this.panelRect;
    roundRect(ctx, mr.x, mr.y, mr.w, mr.h, 12);
    ctx.fillStyle = "rgba(8, 12, 24, 0.84)";
    ctx.fill();
    ctx.strokeStyle = "rgba(148, 163, 184, 0.28)";
    ctx.lineWidth = 1;
    ctx.stroke();

    // 3) Section Tabs Row (DEMOS | PARAMS | FX & REC)
    this.tabRects = [];
    const tabY = mr.y + 10;
    const tabW = (mr.w - 28) / SECTIONS.length;
    SECTIONS.forEach((name, idx) => {
      const tx = mr.x + 10 + idx * (tabW + 4);
      const rect = { x: tx, y: tabY, w: tabW, h: 26 };
      this.tabRects.push(rect);
      const isCur = idx === this.sectionIdx;

      roundRect(ctx, rect.x, rect.y, rect.w, rect.h, 6);
      ctx.fillStyle = isCur ? "rgba(56, 189, 248, 0.24)" : "rgba(255, 255, 255, 0.04)";
      ctx.fill();
      ctx.strokeStyle = isCur ? "rgba(125, 211, 252, 0.85)" : "rgba(255, 255, 255, 0.12)";
      ctx.stroke();

      ctx.font = "600 11px ui-monospace, SFMono-Regular, Menlo, monospace";
      ctx.fillStyle = isCur ? "#7dd3fc" : "#94a3b8";
      ctx.textAlign = "center";
      ctx.fillText(name, rect.x + rect.w * 0.5, rect.y + rect.h * 0.5);
      ctx.textAlign = "left";
    });

    // 4) Scrollable Item List
    const items = this.getActiveItems();
    const maxRows = this.getVisibleRowCount();
    const startIdx = Math.min(this.scrollOffset, Math.max(0, items.length - maxRows));
    const endIdx = Math.min(items.length, startIdx + maxRows);
    this.itemRects = [];

    let yCursor = mr.y + 46;
    for (let i = startIdx; i < endIdx; i++) {
      const item = items[i];
      const rowRect = { x: mr.x + 10, y: yCursor, w: mr.w - 20, h: 28 };
      const isFocused = i === this.focusIdx;
      const isHovered = i === this.hoverItemIdx;

      roundRect(ctx, rowRect.x, rowRect.y, rowRect.w, rowRect.h, 6);
      if (item.kind === "demo" && item.active) {
        ctx.fillStyle = "rgba(56, 189, 248, 0.22)";
      } else if (isFocused || isHovered) {
        ctx.fillStyle = "rgba(255, 255, 255, 0.10)";
      } else {
        ctx.fillStyle = "rgba(255, 255, 255, 0.03)";
      }
      ctx.fill();

      if (isFocused) {
        ctx.strokeStyle = "rgba(125, 211, 252, 0.85)";
        ctx.lineWidth = 1.2;
        ctx.stroke();
      }

      const midY = rowRect.y + rowRect.h * 0.5;
      ctx.font = "500 11px ui-monospace, SFMono-Regular, Menlo, monospace";

      if (item.kind === "demo") {
        const badge = GROUP_BADGE_META[item.group] || { tag: "3D", color: "#64748b" };
        const badgeColor = badge.color;
        ctx.fillStyle = badgeColor;
        ctx.fillText(item.active ? ">" : "*", rowRect.x + 8, midY);

        ctx.fillStyle = item.active ? "#f0f9ff" : "#cbd5e1";
        ctx.fillText(item.label, rowRect.x + 22, midY);

        ctx.font = "500 9px ui-monospace, SFMono-Regular, Menlo, monospace";
        ctx.fillStyle = badgeColor;
        ctx.textAlign = "right";
        ctx.fillText(badge.tag, rowRect.x + rowRect.w - 8, midY);
        ctx.textAlign = "left";
        this.itemRects.push({ idx: i, item, rect: rowRect });
      } else if (item.kind === "slider") {
        const val = item.get();
        const ratio = Math.min(1, Math.max(0, (val - item.min) / Math.max(1e-5, item.max - item.min)));

        ctx.fillStyle = "#cbd5e1";
        ctx.fillText(item.label.slice(0, 11), rowRect.x + 8, midY);

        const barX = rowRect.x + 96;
        const barW = rowRect.w - 148;
        const barY = midY - 3;
        roundRect(ctx, barX, barY, barW, 6, 3);
        ctx.fillStyle = "rgba(148, 163, 184, 0.25)";
        ctx.fill();

        roundRect(ctx, barX, barY, Math.max(4, barW * ratio), 6, 3);
        ctx.fillStyle = isFocused ? "#38bdf8" : "#2dd4bf";
        ctx.fill();

        ctx.fillStyle = "#99f6e4";
        ctx.textAlign = "right";
        ctx.fillText(Number(val).toFixed(2), rowRect.x + rowRect.w - 8, midY);
        ctx.textAlign = "left";

        this.itemRects.push({ idx: i, item, rect: rowRect, barX, barW });
      } else if (item.kind === "cycle") {
        ctx.fillStyle = "#cbd5e1";
        ctx.fillText(item.label, rowRect.x + 8, midY);
        ctx.fillStyle = "#c4b5fd";
        ctx.textAlign = "right";
        ctx.fillText(`< ${item.getLabel()} >`, rowRect.x + rowRect.w - 8, midY);
        ctx.textAlign = "left";
        this.itemRects.push({ idx: i, item, rect: rowRect });
      } else if (item.kind === "action") {
        ctx.fillStyle = item.accent || "#e2e8f0";
        ctx.textAlign = "center";
        ctx.fillText(item.label, rowRect.x + rowRect.w * 0.5, midY);
        ctx.textAlign = "left";
        this.itemRects.push({ idx: i, item, rect: rowRect });
      } else {
        ctx.fillStyle = "#64748b";
        ctx.textAlign = "center";
        ctx.fillText(item.label, rowRect.x + rowRect.w * 0.5, midY);
        ctx.textAlign = "left";
      }

      yCursor += 32;
    }

    // Scroll indicator when list overflows
    if (items.length > maxRows) {
      const trackX = mr.x + mr.w - 6;
      const trackY = mr.y + 46;
      const trackH = maxRows * 32 - 4;
      const thumbH = Math.max(20, (maxRows / items.length) * trackH);
      const thumbY =
        trackY + (startIdx / Math.max(1, items.length - maxRows)) * (trackH - thumbH);
      roundRect(ctx, trackX, thumbY, 3, thumbH, 2);
      ctx.fillStyle = "rgba(125, 211, 252, 0.55)";
      ctx.fill();
    }

    // 5) Status & Control Legend Footer
    const footerY = mr.y + mr.h - 44;
    ctx.strokeStyle = "rgba(255, 255, 255, 0.10)";
    ctx.beginPath();
    ctx.moveTo(mr.x + 10, footerY);
    ctx.lineTo(mr.x + mr.w - 10, footerY);
    ctx.stroke();

    ctx.font = "500 10px ui-monospace, SFMono-Regular, Menlo, monospace";
    if (this.statusMsg) {
      ctx.fillStyle = this.statusColor;
      ctx.fillText(this.statusMsg, mr.x + 12, footerY + 14);
    } else if (this.handle && this.handle.hasMesh) {
      ctx.fillStyle = "#fbcfe8";
      ctx.fillText(`MESH: ${String(this.handle.getMeshName() || "").slice(0, 32)}`, mr.x + 12, footerY + 14);
    } else {
      ctx.fillStyle = "#64748b";
      ctx.fillText("L1/R1:TABS  DPAD:NAV  A:OK  B:HIDE", mr.x + 12, footerY + 14);
    }

    ctx.fillStyle = "#475569";
    ctx.fillText("MOUSE: CLICK/DRAG/WHEEL  |  KEY: M/ARROWS", mr.x + 12, footerY + 30);

    ctx.restore();
  }

  startLoop() {
    const frame = () => {
      this.pollGamepad();
      pollCameraGamepad(this.open);
      this.render();
      this.rafId = window.requestAnimationFrame(frame);
    };
    this.rafId = window.requestAnimationFrame(frame);
  }
}

export const sharedCanvasUI = new LagopusCanvasUI();
