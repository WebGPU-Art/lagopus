// Lagopus Optics v2.5 — 5-Stage Pass Graph + Temporal Feedback + Film Post-FX + Camera Rig + Presets HUD
// Zero TypeScript; shares GPUDevice, GPUCanvasContext, DepthTexture & Gamepad/Touch Camera with pure Calcit lagopus.core.*

import {
  get_device as getDevice,
  get_context as getContext,
  get_depth_texture as getDepthTexture,
  set_depth_texture_$x_ as setDepthTexture,
  set_buffer_need_clear_$x_ as setBufferNeedClear,
  cone_back_scale as coneBackScale,
} from "../js-out/lagopus.core.state.mjs";
import {
  get_viewer_position_js as getViewerPosition,
  get_viewer_scale as getViewerScale,
  get_viewer_upward_js as getViewerUpward,
  new_lookat_point_js as newLookatPoint,
} from "../js-out/lagopus.core.perspective.mjs";
import { paint_lagopus_tree_$x_ as paintLagopusTree } from "../js-out/lagopus.core.gpu.mjs";
import { buildProceduralTorusKnot, loadMeshFromFile } from "./mesh-loader.mjs";
import {
  createBundledDemoCardAtlas,
  createCardAtlasFromDeckSpec,
  createPaperTextureArrayFromCanvases,
  DEMO_CARD_MANIFEST,
  loadDemoCardAndCompanionAssets,
  renderPaperSheetCanvas,
} from "./scene-cards.mjs";
import {
  get_camera_state_js as getCameraState,
  apply_camera_state_js_$x_ as applyCameraState,
  tick_camera_autopilot_$x_ as tickCameraAutopilot,
  start_lorenz_flythrough_$x_ as startLorenzFlythrough,
  set_autopilot_enabled_$x_ as setAutopilotEnabled,
} from "../js-out/lagopus.camera-rig.mjs";
import { sharedCanvasUI } from "./canvas-ui.mjs";

function vLength(v) {
  return Math.hypot(v[0], v[1], v[2]);
}

function vNormalize(v) {
  const l = Math.hypot(v[0], v[1], v[2]) || 1;
  return [v[0] / l, v[1] / l, v[2] / l];
}

function vCross(a, b) {
  return [
    a[1] * b[2] - a[2] * b[1],
    a[2] * b[0] - a[0] * b[2],
    a[0] * b[1] - a[1] * b[0],
  ];
}

let animRafId = null;
let animRunning = false;
let fixedClockOverride = null; // { timeSec, dtSec } when doing deterministic offline capture
let exportSizeOverride = null; // { width, height } when rendering native 4K offline video
let savedExportState = null;
let vrMode = "off"; // "off" | "vr180" | "vr360" | "spatial"
let vr180Ipd = 18.0;
let hdrOutputMode = false; // true = 16-bit float HLG render + GPU 10-bit I420P10 BT.2020nc readback
let latestHdrReadback = null; // { stagingBuf, byteLength, width, height }
const MAX_SSAA_SAMPLES = 8;
let offlineSsaaSamples = 1; // 1 (realtime) | 2 | 4 | 8 Halton sub-frame supersampling
let offlineShutterAngle = 0.5; // 0.0 .. 1.0 (0.5 = 180-deg cinema micro-shutter motion blur)
const activeSceneHandles = new Set();

const I420P10_PACK_WGSL = `
@group(0) @binding(0) var src_hdr: texture_2d<f32>;
@group(0) @binding(1) var<storage, read_write> out_words: array<atomic<u32>>;

fn write_u16(idx16: u32, val16: u32) {
  let word_idx = idx16 >> 1u;
  let shift = (idx16 & 1u) * 16u;
  atomicOr(&out_words[word_idx], (val16 & 0xffffu) << shift);
}

fn rgb_to_y01_bt2020(c: vec3f) -> f32 {
  return 0.2627 * c.r + 0.6780 * c.g + 0.0593 * c.b;
}

@compute @workgroup_size(8, 8, 1)
fn pack_i420p10_main(@builtin(global_invocation_id) gid: vec3u) {
  let dims = textureDimensions(src_hdr, 0);
  let w = dims.x & ~1u;
  let h = dims.y & ~1u;
  let cw = w >> 1u;
  let ch = h >> 1u;
  if (gid.x >= cw || gid.y >= ch) {
    return;
  }

  let x0 = gid.x * 2u;
  let y0 = gid.y * 2u;
  let c00 = clamp(textureLoad(src_hdr, vec2i(i32(x0),      i32(y0)),      0).rgb, vec3f(0.0), vec3f(1.0));
  let c10 = clamp(textureLoad(src_hdr, vec2i(i32(x0 + 1u), i32(y0)),      0).rgb, vec3f(0.0), vec3f(1.0));
  let c01 = clamp(textureLoad(src_hdr, vec2i(i32(x0),      i32(y0 + 1u)), 0).rgb, vec3f(0.0), vec3f(1.0));
  let c11 = clamp(textureLoad(src_hdr, vec2i(i32(x0 + 1u), i32(y0 + 1u)), 0).rgb, vec3f(0.0), vec3f(1.0));

  // ITU-R BT.2100 10-bit narrow/TV range: Y in [64..940], Cb/Cr in [64..960]
  let y00 = u32(clamp(round(64.0 + 876.0 * rgb_to_y01_bt2020(c00)), 64.0, 940.0));
  let y10 = u32(clamp(round(64.0 + 876.0 * rgb_to_y01_bt2020(c10)), 64.0, 940.0));
  let y01 = u32(clamp(round(64.0 + 876.0 * rgb_to_y01_bt2020(c01)), 64.0, 940.0));
  let y11 = u32(clamp(round(64.0 + 876.0 * rgb_to_y01_bt2020(c11)), 64.0, 940.0));

  write_u16(y0 * w + x0, y00);
  write_u16(y0 * w + x0 + 1u, y10);
  write_u16((y0 + 1u) * w + x0, y01);
  write_u16((y0 + 1u) * w + x0 + 1u, y11);

  let avg = (c00 + c10 + c01 + c11) * 0.25;
  let y_avg = rgb_to_y01_bt2020(avg);
  let cb01 = (avg.b - y_avg) / 1.8814;
  let cr01 = (avg.r - y_avg) / 1.4746;
  let cb10 = u32(clamp(round(512.0 + 896.0 * cb01), 64.0, 960.0));
  let cr10 = u32(clamp(round(512.0 + 896.0 * cr01), 64.0, 960.0));

  let y_plane_u16 = w * h;
  let uv_plane_u16 = cw * ch;
  let c_idx = gid.y * cw + gid.x;
  write_u16(y_plane_u16 + c_idx, cb10);
  write_u16(y_plane_u16 + uv_plane_u16 + c_idx, cr10);
}
`;

function halton(index, base) {
  let result = 0.0;
  let f = 1.0 / base;
  let i = index;
  while (i > 0) {
    result += f * (i % base);
    i = Math.floor(i / base);
    f /= base;
  }
  return result;
}

export function getHdrMode() {
  return hdrOutputMode;
}

export function setHdrMode(enabled) {
  hdrOutputMode = Boolean(enabled);
  if (!hdrOutputMode) {
    latestHdrReadback = null;
  }
  return hdrOutputMode;
}

export async function createHdrVideoFrame(timestampUs, durationUs) {
  if (!latestHdrReadback || typeof VideoFrame === "undefined") {
    return null;
  }
  const { stagingBuf, byteLength, width, height } = latestHdrReadback;
  await stagingBuf.mapAsync(GPUMapMode.READ, 0, byteLength);
  try {
    const mapped = stagingBuf.getMappedRange(0, byteLength);
    return new VideoFrame(mapped, {
      format: "I420P10",
      codedWidth: width,
      codedHeight: height,
      timestamp: timestampUs,
      duration: durationUs,
      colorSpace: {
        primaries: "bt2020",
        transfer: "hlg",
        matrix: "bt2020-ncl",
        fullRange: false,
      },
    });
  } finally {
    stagingBuf.unmap();
  }
}

export function getSsaaConfig() {
  return { samples: offlineSsaaSamples, shutter: offlineShutterAngle };
}

export function setSsaaConfig(samples = 1, shutter = 0.5) {
  const n = Math.round(Number(samples) || 1);
  offlineSsaaSamples = Math.max(1, Math.min(MAX_SSAA_SAMPLES, n));
  if (typeof shutter === "number" && Number.isFinite(shutter)) {
    offlineShutterAngle = Math.max(0.0, Math.min(1.0, shutter));
  }
  return getSsaaConfig();
}

export function getVrMode() {
  return vrMode;
}

export function setVrMode(mode, ipd = null) {
  if (mode === "vr180" || mode === "vr360" || mode === "spatial" || mode === "off") {
    vrMode = mode;
  } else if (typeof mode === "boolean") {
    vrMode = mode ? "vr180" : "off";
  }
  if (typeof ipd === "number" && Number.isFinite(ipd) && ipd >= 0) {
    vr180Ipd = ipd;
  }
  return vrMode;
}

export function isVr180Mode() {
  return vrMode === "vr180";
}

export function setVr180Mode(enabled, ipd = null) {
  return setVrMode(enabled ? "vr180" : "off", ipd) === "vr180";
}

export function startAnimationLoop() {
  if (animRunning) return;
  animRunning = true;
  const tick = () => {
    if (!animRunning) return;
    paintLagopusTree();
    animRafId = window.requestAnimationFrame(tick);
  };
  animRafId = window.requestAnimationFrame(tick);
}

export function stopAnimationLoop() {
  animRunning = false;
  if (animRafId !== null) {
    window.cancelAnimationFrame(animRafId);
    animRafId = null;
  }
}

export async function waitActiveSceneReady() {
  const handles = Array.from(activeSceneHandles);
  for (const h of handles) {
    if (h && typeof h.waitReady === "function") {
      await h.waitReady();
    }
  }
}

export async function waitGpuIdle() {
  const device = getDevice();
  if (device && device.queue && typeof device.queue.onSubmittedWorkDone === "function") {
    await device.queue.onSubmittedWorkDone();
  }
}

export function stepDeterministicFrame(dtSec = 1 / 60, timeSec = 0) {
  fixedClockOverride = { dtSec, timeSec };
  try {
    paintLagopusTree();
  } finally {
    fixedClockOverride = null;
  }
}

export function setOfflineExportSize(width, height) {
  const device = getDevice();
  const context = getContext();
  if (!device || !context) return;
  const canvas = context.canvas || document.querySelector("canvas");
  if (!canvas) return;

  if (width && height) {
    if (savedExportState) setOfflineExportSize(null);
    const wasRunning = animRunning;
    stopAnimationLoop();
    const origW = canvas.width;
    const origH = canvas.height;
    const origDepth = getDepthTexture();

    canvas.width = width;
    canvas.height = height;

    const exportDepth = device.createTexture({
      label: "optics@offline-export-depth",
      size: [width, height],
      format: "depth24plus-stencil8",
      usage: GPUTextureUsage.RENDER_ATTACHMENT,
    });
    setDepthTexture(exportDepth);

    exportSizeOverride = { width, height };
    savedExportState = {
      canvas,
      origW,
      origH,
      origDepth,
      exportDepth,
      wasRunning,
    };
  } else if (savedExportState) {
    const s = savedExportState;
    savedExportState = null;
    exportSizeOverride = null;
    s.canvas.width = s.origW;
    s.canvas.height = s.origH;
    setDepthTexture(s.origDepth);
    try { s.exportDepth.destroy(); } catch (_e) {}
    if (s.wasRunning) {
      startAnimationLoop();
    } else {
      paintLagopusTree();
    }
  }
}

export function disposeAllOpticalScenes() {
  for (const handle of activeSceneHandles) {
    try {
      handle.dispose();
    } catch (_e) {}
  }
  activeSceneHandles.clear();
}

export function readUrlTab(fallback, validTabIds) {
  try {
    const params = new URLSearchParams(window.location.search);
    const t = params.get("tab");
    if (t && Array.isArray(validTabIds) && validTabIds.includes(t)) {
      return t;
    }
  } catch (_e) {}
  return fallback;
}

function readUrlFloatList(key) {
  try {
    const params = new URLSearchParams(window.location.search);
    const raw = params.get(key);
    if (!raw) return null;
    const nums = raw.split(",").map((s) => parseFloat(s));
    return nums.every((n) => Number.isFinite(n)) ? nums : null;
  } catch (_e) {
    return null;
  }
}

// ============================================================================
// Shared Built-in Mipmap, Mesh G-Buffer & Post-FX Pipelines (cached per GPUDevice)
// ============================================================================
let cachedSharedDevice = null;
let sharedMipPipeline = null;
let sharedMipLayout = null;
let sharedMipSampler = null;
let sharedMeshFrontPipeline = null;
let sharedMeshBackPipeline = null;
let sharedMeshUniformLayout = null;
let sharedSsaaAccumPipeline = null;
let sharedFeedbackPipeline = null;
let sharedBloomPrefilterPipeline = null;
let sharedBloomDownsamplePipeline = null;
let sharedBloomUpsamplePipeline = null;
let sharedPostFxPipeline = null;
let sharedPostFxHdr16Pipeline = null;
let sharedI420P10Layout = null;
let sharedI420P10Pipeline = null;
let sharedPostFxLayout = null;
let sharedVolSplatPipeline = null;
let sharedVolResolvePipeline = null;
let sharedVolLayout = null;
let sharedDummyTex = null;
let sharedDummyCardArrayTex = null;
let sharedDummyTriBuf = null;

function ensureSharedResources(device, mipShaderCode, meshGbufferShaderCode, postFxShaderCode, volumeShaderCode) {
  if (
    cachedSharedDevice === device &&
    sharedMipPipeline &&
    sharedMeshFrontPipeline &&
    sharedPostFxPipeline &&
    sharedVolSplatPipeline
  ) {
    return;
  }
  cachedSharedDevice = device;
  const presentationFormat = window.navigator.gpu.getPreferredCanvasFormat();

  sharedDummyTex = device.createTexture({
    label: "optics@dummy-1x1",
    size: [1, 1],
    format: "rgba16float",
    usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.RENDER_ATTACHMENT,
  });
  sharedDummyCardArrayTex = device.createTexture({
    label: "optics@dummy-card-array",
    size: [1, 1, 1],
    format: "rgba8unorm",
    usage: GPUTextureUsage.TEXTURE_BINDING,
  });
  sharedDummyTriBuf = device.createBuffer({
    label: "optics@dummy-tri",
    size: 64,
    usage: GPUBufferUsage.STORAGE,
  });

  // 4-Level HDR Mipmap Downsample Pipeline
  sharedMipSampler = device.createSampler({
    magFilter: "linear",
    minFilter: "linear",
    addressModeU: "clamp-to-edge",
    addressModeV: "clamp-to-edge",
  });
  sharedMipLayout = device.createBindGroupLayout({
    label: "optics@mip-layout",
    entries: [
      { binding: 0, visibility: GPUShaderStage.FRAGMENT, sampler: { type: "filtering" } },
      { binding: 1, visibility: GPUShaderStage.FRAGMENT, texture: { sampleType: "float" } },
    ],
  });
  const mipMod = device.createShaderModule({ label: "optics@mip-shader", code: mipShaderCode });
  sharedMipPipeline = device.createRenderPipeline({
    label: "optics@mip-pipeline",
    layout: device.createPipelineLayout({ bindGroupLayouts: [sharedMipLayout] }),
    vertex: { module: mipMod, entryPoint: "mip_vert" },
    fragment: {
      module: mipMod,
      entryPoint: "mip_frag",
      targets: [{ format: "rgba16float" }],
    },
    primitive: { topology: "triangle-list" },
  });

  // Dual-Face Mesh G-Buffer Pipelines (Back-Face + Front-Face)
  sharedMeshUniformLayout = device.createBindGroupLayout({
    label: "optics@mesh-gbuf-g0",
    entries: [
      {
        binding: 0,
        visibility: GPUShaderStage.VERTEX | GPUShaderStage.FRAGMENT,
        buffer: { type: "uniform" },
      },
    ],
  });
  const meshMod = device.createShaderModule({
    label: "optics@mesh-gbuf-shader",
    code: meshGbufferShaderCode,
  });
  meshMod.getCompilationInfo().then((info) => {
    globalThis.__lagopusHandleCompilationInfo?.(info, meshGbufferShaderCode);
  });

  const meshVertexBuffers = [
    {
      arrayStride: 32,
      attributes: [
        { shaderLocation: 0, offset: 0, format: "float32x4" },
        { shaderLocation: 1, offset: 16, format: "float32x4" },
      ],
    },
  ];
  const meshPipeLayout = device.createPipelineLayout({
    bindGroupLayouts: [sharedMeshUniformLayout],
  });

  sharedMeshBackPipeline = device.createRenderPipeline({
    label: "optics@mesh-back-pipeline",
    layout: meshPipeLayout,
    vertex: { module: meshMod, entryPoint: "mesh_vert", buffers: meshVertexBuffers },
    fragment: {
      module: meshMod,
      entryPoint: "mesh_back_frag",
      targets: [{ format: "rgba16float" }],
    },
    primitive: { topology: "triangle-list", cullMode: "front" },
    depthStencil: { format: "depth24plus", depthWriteEnabled: true, depthCompare: "greater" },
  });

  sharedMeshFrontPipeline = device.createRenderPipeline({
    label: "optics@mesh-front-pipeline",
    layout: meshPipeLayout,
    vertex: { module: meshMod, entryPoint: "mesh_vert", buffers: meshVertexBuffers },
    fragment: {
      module: meshMod,
      entryPoint: "mesh_front_frag",
      targets: [{ format: "rgba16float" }, { format: "rgba16float" }],
    },
    primitive: { topology: "triangle-list", cullMode: "back" },
    depthStencil: { format: "depth24plus", depthWriteEnabled: true, depthCompare: "less" },
  });

  // Stage 5: Temporal Feedback + Film Post-FX Pipelines
  sharedPostFxLayout = device.createBindGroupLayout({
    label: "optics@postfx-layout",
    entries: [
      { binding: 0, visibility: GPUShaderStage.FRAGMENT, sampler: { type: "filtering" } },
      { binding: 1, visibility: GPUShaderStage.FRAGMENT, texture: { sampleType: "float" } },
      { binding: 2, visibility: GPUShaderStage.FRAGMENT, texture: { sampleType: "float" } },
      { binding: 3, visibility: GPUShaderStage.FRAGMENT, buffer: { type: "uniform" } },
    ],
  });
  const postMod = device.createShaderModule({
    label: "optics@postfx-shader",
    code: postFxShaderCode,
  });
  postMod.getCompilationInfo().then((info) => {
    globalThis.__lagopusHandleCompilationInfo?.(info, postFxShaderCode);
  });
  const postPipeLayout = device.createPipelineLayout({
    bindGroupLayouts: [sharedPostFxLayout],
  });

  sharedFeedbackPipeline = device.createRenderPipeline({
    label: "optics@feedback-pipeline",
    layout: postPipeLayout,
    vertex: { module: postMod, entryPoint: "post_vert" },
    fragment: {
      module: postMod,
      entryPoint: "feedback_frag",
      targets: [{ format: "rgba16float" }],
    },
    primitive: { topology: "triangle-list" },
  });

  sharedSsaaAccumPipeline = device.createRenderPipeline({
    label: "optics@ssaa-accum-pipeline",
    layout: postPipeLayout,
    vertex: { module: postMod, entryPoint: "post_vert" },
    fragment: {
      module: postMod,
      entryPoint: "ssaa_accum_frag",
      targets: [
        {
          format: "rgba16float",
          blend: {
            color: { srcFactor: "constant", dstFactor: "one", operation: "add" },
            alpha: { srcFactor: "constant", dstFactor: "one", operation: "add" },
          },
        },
      ],
    },
    primitive: { topology: "triangle-list" },
  });

  sharedBloomPrefilterPipeline = device.createRenderPipeline({
    label: "optics@bloom-prefilter",
    layout: postPipeLayout,
    vertex: { module: postMod, entryPoint: "post_vert" },
    fragment: {
      module: postMod,
      entryPoint: "bloom_prefilter_frag",
      targets: [{ format: "rgba16float" }],
    },
    primitive: { topology: "triangle-list" },
  });

  sharedBloomDownsamplePipeline = device.createRenderPipeline({
    label: "optics@bloom-downsample",
    layout: postPipeLayout,
    vertex: { module: postMod, entryPoint: "post_vert" },
    fragment: {
      module: postMod,
      entryPoint: "bloom_downsample_frag",
      targets: [{ format: "rgba16float" }],
    },
    primitive: { topology: "triangle-list" },
  });

  sharedBloomUpsamplePipeline = device.createRenderPipeline({
    label: "optics@bloom-upsample",
    layout: postPipeLayout,
    vertex: { module: postMod, entryPoint: "post_vert" },
    fragment: {
      module: postMod,
      entryPoint: "bloom_upsample_frag",
      targets: [
        {
          format: "rgba16float",
          blend: {
            color: { srcFactor: "one", dstFactor: "one", operation: "add" },
            alpha: { srcFactor: "one", dstFactor: "one", operation: "add" },
          },
        },
      ],
    },
    primitive: { topology: "triangle-list" },
  });

  sharedPostFxPipeline = device.createRenderPipeline({
    label: "optics@postfx-pipeline",
    layout: postPipeLayout,
    vertex: { module: postMod, entryPoint: "post_vert" },
    fragment: {
      module: postMod,
      entryPoint: "post_frag",
      targets: [{ format: presentationFormat }],
    },
    primitive: { topology: "triangle-list" },
    depthStencil: {
      depthWriteEnabled: false,
      depthCompare: "always",
      format: "depth24plus-stencil8",
    },
  });

  sharedPostFxHdr16Pipeline = device.createRenderPipeline({
    label: "optics@postfx-hdr16-pipeline",
    layout: postPipeLayout,
    vertex: { module: postMod, entryPoint: "post_vert" },
    fragment: {
      module: postMod,
      entryPoint: "post_frag",
      targets: [{ format: "rgba16float" }],
    },
    primitive: { topology: "triangle-list" },
  });

  sharedI420P10Layout = device.createBindGroupLayout({
    label: "optics@i420p10-layout",
    entries: [
      { binding: 0, visibility: GPUShaderStage.COMPUTE, texture: { sampleType: "float" } },
      { binding: 1, visibility: GPUShaderStage.COMPUTE, buffer: { type: "storage" } },
    ],
  });
  const i420Mod = device.createShaderModule({ label: "optics@i420p10-shader", code: I420P10_PACK_WGSL });
  sharedI420P10Pipeline = device.createComputePipeline({
    label: "optics@i420p10-pipeline",
    layout: device.createPipelineLayout({ bindGroupLayouts: [sharedI420P10Layout] }),
    compute: { module: i420Mod, entryPoint: "pack_i420p10_main" },
  });

  // 64^3 3D Radiance Volume Splat & Resolve Compute Pipelines
  sharedVolLayout = device.createBindGroupLayout({
    label: "optics@volume-layout",
    entries: [
      { binding: 0, visibility: GPUShaderStage.COMPUTE, buffer: { type: "read-only-storage" } },
      { binding: 1, visibility: GPUShaderStage.COMPUTE, buffer: { type: "storage" } },
      {
        binding: 2,
        visibility: GPUShaderStage.COMPUTE,
        storageTexture: { access: "write-only", format: "rgba16float", viewDimension: "3d" },
      },
    ],
  });
  const volMod = device.createShaderModule({ label: "optics@volume-shader", code: volumeShaderCode });
  volMod.getCompilationInfo().then((info) => {
    globalThis.__lagopusHandleCompilationInfo?.(info, volumeShaderCode);
  });
  const volPipeLayout = device.createPipelineLayout({ bindGroupLayouts: [sharedVolLayout] });
  sharedVolSplatPipeline = device.createComputePipeline({
    label: "optics@vol-splat",
    layout: volPipeLayout,
    compute: { module: volMod, entryPoint: "splat_volume_main" },
  });
  sharedVolResolvePipeline = device.createComputePipeline({
    label: "optics@vol-resolve",
    layout: volPipeLayout,
    compute: { module: volMod, entryPoint: "resolve_volume_main" },
  });
}

// ============================================================================
// 5-Stage Optical Scene Factory + Temporal Feedback & Post-FX
// ============================================================================
export function createOpticalSceneV2(options) {
  const {
    demoId = "",
    label = "optics-scene",
    shader,
    mipShader,
    meshGbufferShader,
    postFxShader,
    volumeShader,
    particleCount = 32768,
    hasMesh = false,
    meshPreset = "torus-knot",
    meshScale = 135.0,
    paramsSpec = [],
  } = options;

  const device = getDevice();
  const context = getContext();
  if (!device || !context) {
    throw new Error("Lagopus WebGPU device/context not initialized");
  }

  ensureSharedResources(device, mipShader, meshGbufferShader, postFxShader, volumeShader);

  const hdrFormat = "rgba16float";
  const mipLevels = 4;

  const shaderModule = device.createShaderModule({
    label: `${label}@optics`,
    code: shader,
  });
  shaderModule.getCompilationInfo().then((info) => {
    globalThis.__lagopusHandleCompilationInfo?.(info, shader);
  });

  // FrameUniforms (28 floats = 112 bytes; pool of MAX_SSAA_SAMPLES buffers for single-submit multi-subframe SSAA)
  const frameArray = new Float32Array(28);
  const frameArrayRight = new Float32Array(28);
  const frameUniformPool = [];
  const frameUniformRightPool = [];
  for (let s = 0; s < MAX_SSAA_SAMPLES; s++) {
    frameUniformPool.push(
      device.createBuffer({
        label: `${label}@frame-uniform-${s}`,
        size: frameArray.byteLength,
        usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
      })
    );
    frameUniformRightPool.push(
      device.createBuffer({
        label: `${label}@frame-uniform-right-${s}`,
        size: frameArrayRight.byteLength,
        usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
      })
    );
  }
  const frameUniformBuffer = frameUniformPool[0];
  const frameUniformBufferRight = frameUniformRightPool[0];

  // DemoParams (32 floats = 128 bytes = 8 x vec4f)
  const paramsArray = new Float32Array(32);
  const urlParams = readUrlFloatList("p");
  for (let i = 0; i < Math.min(paramsSpec.length, 32); i++) {
    paramsArray[i] =
      urlParams && urlParams[i] !== undefined
        ? Math.min(paramsSpec[i].max, Math.max(paramsSpec[i].min, urlParams[i]))
        : paramsSpec[i].default;
  }
  const paramsUniformBuffer = device.createBuffer({
    label: `${label}@params-uniform`,
    size: paramsArray.byteLength,
    usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
  });
  device.queue.writeBuffer(paramsUniformBuffer, 0, paramsArray);

  // PostFxUniforms (12 floats = 48 bytes:
  // feedback, grain, lens_ca, vignette, palette_mode, time, frame_index,
  // bloom_intensity, bloom_threshold, bloom_radius, bloom_anamorphic, pad)
  const isLorenz =
    demoId === "lorenz-attractor" ||
    demoId === ":lorenz-attractor" ||
    label === "lorenz-attractor" ||
    label === "洛伦兹吸引子";
  const isZeroBloomSelfLit =
    demoId === "xianxia-sword-array-vr" ||
    demoId === ":xianxia-sword-array-vr" ||
    label === "xianxia-sword-array-vr" ||
    label === "七十二飞剑诛魔剑阵 VR" ||
    demoId === "celestial-star-palace-vr" ||
    demoId === ":celestial-star-palace-vr" ||
    label === "云海天宫·周天星斗大阵 VR" ||
    demoId === "oneill-ringworld-dock-vr" ||
    demoId === ":oneill-ringworld-dock-vr" ||
    label === "星环船坞·奥尼尔深空巨构 VR" ||
    demoId === "hyper-knot-geodesics-vr" ||
    demoId === ":hyper-knot-geodesics-vr" ||
    label === "四维六百胞体·纽结流光阵 VR";
  const isCrispArchVr =
    demoId === "christmas-plaza-vr" ||
    demoId === ":christmas-plaza-vr" ||
    label === "christmas-plaza-vr" ||
    demoId === "christmas-plaza-202m-vr" ||
    demoId === ":christmas-plaza-202m-vr" ||
    label === "christmas-plaza-202m-vr" ||
    demoId === "spatial-cards-showcase-vr" ||
    demoId === ":spatial-cards-showcase-vr" ||
    label === "spatial-cards-showcase-vr" ||
    demoId === "rubiks-tutor-vr" ||
    demoId === ":rubiks-tutor-vr" ||
    label === "rubiks-tutor-vr" ||
    label === "三维魔方空间数学 VR 讲堂" ||
    demoId === "alpine-forest-vr" ||
    demoId === ":alpine-forest-vr" ||
    label === "alpine-forest-vr" ||
    label === "万顷林海光追穿行 VR";
  const opaqueParticles = isLorenz;
  const postFxArray = opaqueParticles || isZeroBloomSelfLit
    ? new Float32Array([0.0, 0.0, 0.0, 0.08, 0.0, 0.0, 0.0, 0.0, 1.5, 0.90, 0.0, 0.0])
    : isCrispArchVr
      ? new Float32Array([0.0, 0.0, 0.0, 0.08, 0.0, 0.0, 0.0, 0.26, 1.35, 0.82, 0.0, 0.0])
      : new Float32Array([0.0, 0.008, 0.06, 0.18, 0.0, 0.0, 0.0, 0.85, 0.72, 1.20, 0.32, 0.0]);
  const urlFx = readUrlFloatList("fx");
  if (urlFx) {
    for (let i = 0; i < Math.min(urlFx.length, 5); i++) {
      postFxArray[i] = urlFx[i];
    }
    if (urlFx[5] !== undefined) postFxArray[7] = urlFx[5];
    if (urlFx[6] !== undefined) postFxArray[8] = urlFx[6];
    if (urlFx[7] !== undefined) postFxArray[10] = urlFx[7];
  }
  const postFxGpuArray = new Float32Array(12);
  const postFxUniformBuffer = device.createBuffer({
    label: `${label}@postfx-uniform`,
    size: postFxArray.byteLength,
    usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
  });
  device.queue.writeBuffer(postFxUniformBuffer, 0, postFxArray);

  // Ping-Pong Particle Storage Buffers
  const particleByteLength = Math.max(1, particleCount) * 32;
  const particleBuffers = [0, 1].map((idx) =>
    device.createBuffer({
      label: `${label}@particles-${idx}`,
      size: particleByteLength,
      usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST,
    })
  );

  // 64^3 3D Radiance Volume Accumulator Buffer (4 MB) & 3D HDR Texture
  const volDim = 64;
  const volumeAccumBuf = device.createBuffer({
    label: `${label}@vol-accum`,
    size: volDim * volDim * volDim * 4 * 4,
    usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST,
  });
  const radianceVolumeTex = device.createTexture({
    label: `${label}@radiance-3d`,
    size: [volDim, volDim, volDim],
    dimension: "3d",
    format: hdrFormat,
    usage: GPUTextureUsage.STORAGE_BINDING | GPUTextureUsage.TEXTURE_BINDING,
  });
  const volumeBindGroups = [0, 1].map((i) =>
    device.createBindGroup({
      layout: sharedVolLayout,
      entries: [
        { binding: 0, resource: { buffer: particleBuffers[(i + 1) % 2] } },
        { binding: 1, resource: { buffer: volumeAccumBuf } },
        { binding: 2, resource: radianceVolumeTex.createView() },
      ],
    })
  );

  // Mesh & Declarative 3D Card / Companion GPU Buffers
  let meshVertexBuf = null;
  let meshIndexBuf = null;
  let meshIndexCount = 0;
  let meshTriBuf = null;
  let activeMeshName = hasMesh ? meshPreset : null;
  let meshTriBindGroup = null;
  let cardAtlasTex = null;
  let cardDeckGeneration = 0;
  let companionTimelineBuf = null;
  let companionReadyPromise = Promise.resolve();
  let companionLoadError = null;
  const syncBundledCards = createBundledDemoCardAtlas(device, demoId);
  if (syncBundledCards) {
    cardAtlasTex = syncBundledCards.texture;
  }

  const uniformLayout = device.createBindGroupLayout({
    label: `${label}@g0`,
    entries: [
      {
        binding: 0,
        visibility: GPUShaderStage.COMPUTE | GPUShaderStage.VERTEX | GPUShaderStage.FRAGMENT,
        buffer: { type: "uniform" },
      },
      {
        binding: 1,
        visibility: GPUShaderStage.COMPUTE | GPUShaderStage.VERTEX | GPUShaderStage.FRAGMENT,
        buffer: { type: "uniform" },
      },
    ],
  });

  const computeParticleLayout = device.createBindGroupLayout({
    label: `${label}@g1-compute`,
    entries: [
      { binding: 0, visibility: GPUShaderStage.COMPUTE, buffer: { type: "read-only-storage" } },
      { binding: 1, visibility: GPUShaderStage.COMPUTE, buffer: { type: "storage" } },
    ],
  });

  const readParticleLayout = device.createBindGroupLayout({
    label: `${label}@g1-read`,
    entries: [
      {
        binding: 0,
        visibility: GPUShaderStage.VERTEX | GPUShaderStage.FRAGMENT,
        buffer: { type: "read-only-storage" },
      },
    ],
  });

  const sceneTexLayout = device.createBindGroupLayout({
    label: `${label}@g2-textures`,
    entries: [
      { binding: 0, visibility: GPUShaderStage.FRAGMENT, sampler: { type: "filtering" } },
      { binding: 1, visibility: GPUShaderStage.FRAGMENT, texture: { sampleType: "float" } },
      { binding: 2, visibility: GPUShaderStage.FRAGMENT, texture: { sampleType: "float" } },
      { binding: 3, visibility: GPUShaderStage.FRAGMENT, texture: { sampleType: "float" } },
      { binding: 4, visibility: GPUShaderStage.FRAGMENT, texture: { sampleType: "float" } },
      {
        binding: 5,
        visibility: GPUShaderStage.FRAGMENT,
        texture: { sampleType: "float", viewDimension: "3d" },
      },
      {
        binding: 6,
        visibility: GPUShaderStage.FRAGMENT,
        texture: { sampleType: "float", viewDimension: "2d-array" },
      },
    ],
  });

  const meshTriLayout = device.createBindGroupLayout({
    label: `${label}@g3-mesh-tris`,
    entries: [
      {
        binding: 0,
        visibility: GPUShaderStage.COMPUTE | GPUShaderStage.FRAGMENT,
        buffer: { type: "read-only-storage" },
      },
      {
        binding: 1,
        visibility: GPUShaderStage.COMPUTE | GPUShaderStage.FRAGMENT,
        buffer: { type: "read-only-storage" },
      },
    ],
  });

  const uniformBindGroupPool = frameUniformPool.map((buf) =>
    device.createBindGroup({
      layout: uniformLayout,
      entries: [
        { binding: 0, resource: { buffer: buf } },
        { binding: 1, resource: { buffer: paramsUniformBuffer } },
      ],
    })
  );
  const uniformBindGroupRightPool = frameUniformRightPool.map((buf) =>
    device.createBindGroup({
      layout: uniformLayout,
      entries: [
        { binding: 0, resource: { buffer: buf } },
        { binding: 1, resource: { buffer: paramsUniformBuffer } },
      ],
    })
  );
  const meshFrameBindGroupPool = frameUniformPool.map((buf) =>
    device.createBindGroup({
      layout: sharedMeshUniformLayout,
      entries: [{ binding: 0, resource: { buffer: buf } }],
    })
  );
  const uniformBindGroup = uniformBindGroupPool[0];

  const computeParticleBindGroups = [0, 1].map((i) =>
    device.createBindGroup({
      layout: computeParticleLayout,
      entries: [
        { binding: 0, resource: { buffer: particleBuffers[i] } },
        { binding: 1, resource: { buffer: particleBuffers[(i + 1) % 2] } },
      ],
    })
  );

  const readParticleBindGroups = [0, 1].map((i) =>
    device.createBindGroup({
      layout: readParticleLayout,
      entries: [{ binding: 0, resource: { buffer: particleBuffers[(i + 1) % 2] } }],
    })
  );

  const sceneSampler = device.createSampler({
    magFilter: "linear",
    minFilter: "linear",
    mipmapFilter: "linear",
    maxAnisotropy: 8,
    addressModeU: "clamp-to-edge",
    addressModeV: "clamp-to-edge",
  });

  let needsParticleInit = true;

  function rebuildMeshTriBindGroup() {
    meshTriBindGroup = device.createBindGroup({
      layout: meshTriLayout,
      entries: [
        { binding: 0, resource: { buffer: meshTriBuf || sharedDummyTriBuf } },
        { binding: 1, resource: { buffer: companionTimelineBuf || sharedDummyTriBuf } },
      ],
    });
  }

  function uploadMeshAsset(asset) {
    // Allocate and populate replacement GPU buffers before destroying the previous ones
    const nextVertexBuf = device.createBuffer({
      label: `${label}@mesh-vbo`,
      size: asset.vertexData.byteLength,
      usage: GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST,
      mappedAtCreation: true,
    });
    new Float32Array(nextVertexBuf.getMappedRange()).set(asset.vertexData);
    nextVertexBuf.unmap();

    const nextIndexBuf = device.createBuffer({
      label: `${label}@mesh-ibo`,
      size: asset.indexData.byteLength,
      usage: GPUBufferUsage.INDEX | GPUBufferUsage.COPY_DST,
      mappedAtCreation: true,
    });
    new Uint32Array(nextIndexBuf.getMappedRange()).set(asset.indexData);
    nextIndexBuf.unmap();

    const nextTriBuf = device.createBuffer({
      label: `${label}@mesh-tris`,
      size: asset.triData.byteLength,
      usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST,
      mappedAtCreation: true,
    });
    new Float32Array(nextTriBuf.getMappedRange()).set(asset.triData);
    nextTriBuf.unmap();

    const prevVertexBuf = meshVertexBuf;
    const prevIndexBuf = meshIndexBuf;
    const prevTriBuf = meshTriBuf;

    meshVertexBuf = nextVertexBuf;
    meshIndexBuf = nextIndexBuf;
    meshIndexCount = asset.indexCount;
    meshTriBuf = nextTriBuf;
    rebuildMeshTriBindGroup();

    if (prevVertexBuf) prevVertexBuf.destroy();
    if (prevIndexBuf) prevIndexBuf.destroy();
    if (prevTriBuf) prevTriBuf.destroy();

    activeMeshName = `${asset.name} (${asset.triCount.toLocaleString()} tris)`;
    needsParticleInit = true;
  }

  if (hasMesh) {
    uploadMeshAsset(buildProceduralTorusKnot(3, 5, 160, 26, meshScale));
  } else {
    rebuildMeshTriBindGroup();
  }

  // Pipelines
  const emptyGroup2Layout = device.createBindGroupLayout({ entries: [] });
  const emptyGroup2BindGroup = device.createBindGroup({ layout: emptyGroup2Layout, entries: [] });

  const computePipeLayout = device.createPipelineLayout({
    bindGroupLayouts: [uniformLayout, computeParticleLayout, emptyGroup2Layout, meshTriLayout],
  });

  const initPipeline = device.createComputePipeline({
    label: `${label}@init-pipeline`,
    layout: computePipeLayout,
    compute: { module: shaderModule, entryPoint: "init_main" },
  });

  const computePipeline = device.createComputePipeline({
    label: `${label}@compute-pipeline`,
    layout: computePipeLayout,
    compute: { module: shaderModule, entryPoint: "compute_main" },
  });

  const particlePipelineDesc = {
    label: `${label}@particle-pipeline`,
    layout: device.createPipelineLayout({
      bindGroupLayouts: [uniformLayout, readParticleLayout],
    }),
    vertex: { module: shaderModule, entryPoint: "particle_vert" },
    fragment: {
      module: shaderModule,
      entryPoint: "particle_frag",
      targets: [
        opaqueParticles
          ? { format: hdrFormat }
          : {
              format: hdrFormat,
              blend: {
                color: { srcFactor: "one", dstFactor: "one", operation: "add" },
                alpha: { srcFactor: "one", dstFactor: "one", operation: "add" },
              },
            },
      ],
    },
    primitive: { topology: "triangle-list" },
  };
  if (opaqueParticles) {
    particlePipelineDesc.depthStencil = {
      format: "depth24plus",
      depthWriteEnabled: true,
      depthCompare: "less",
    };
    particlePipelineDesc.multisample = { count: 4 };
  }
  const particlePipeline = device.createRenderPipeline(particlePipelineDesc);

  // Stage 4 Optics Pipeline now renders to HDR `opticsOutTex` so Stage 5 can apply Temporal Feedback + Film Post-FX!
  const opticsPipeline = device.createRenderPipeline({
    label: `${label}@optics-pipeline`,
    layout: device.createPipelineLayout({
      bindGroupLayouts: [uniformLayout, readParticleLayout, sceneTexLayout, meshTriLayout],
    }),
    vertex: { module: shaderModule, entryPoint: "optics_vert" },
    fragment: {
      module: shaderModule,
      entryPoint: "optics_frag",
      targets: [{ format: hdrFormat }],
    },
    primitive: { topology: "triangle-list" },
  });

  // Dynamic offscreen textures
  let sceneTex = null;
  let sceneMipViews = [];
  let mipBindGroups = [];
  let opticsOutTex = null;
  let ssaaAccumTex = null;
  let ssaaAccumBindGroup = null;
  let hdrCaptureTex = null;
  let hdrI420StorageBuf = null;
  let hdrI420StagingBuf = null;
  let hdrI420BindGroup = null;
  let hdrI420ByteLen = 0;
  let feedbackTex = [null, null];
  let feedbackBindGroups = [null, null];
  let bloomTex = [];
  let bloomPrefilterBindGroups = [null, null];
  let bloomDownBindGroups = [];
  let bloomUpBindGroups = [];
  let postFxBindGroups = [null, null];
  let meshFrontTex = null;
  let meshBackTex = null;
  let meshIdTex = null;
  let meshDepthTex = null;
  let particleMsaaTex = null;
  let particleDepthTex = null;
  let sceneTexBindGroup = null;
  let texW = 0;
  let texH = 0;

  function destroyOffscreenTextures() {
    if (sceneTex) { sceneTex.destroy(); sceneTex = null; }
    if (opticsOutTex) { opticsOutTex.destroy(); opticsOutTex = null; }
    if (ssaaAccumTex) { ssaaAccumTex.destroy(); ssaaAccumTex = null; ssaaAccumBindGroup = null; }
    if (hdrCaptureTex) { hdrCaptureTex.destroy(); hdrCaptureTex = null; hdrI420BindGroup = null; }
    if (hdrI420StorageBuf) { hdrI420StorageBuf.destroy(); hdrI420StorageBuf = null; }
    if (hdrI420StagingBuf) { hdrI420StagingBuf.destroy(); hdrI420StagingBuf = null; }
    hdrI420ByteLen = 0;
    if (feedbackTex[0]) { feedbackTex[0].destroy(); feedbackTex[0] = null; }
    if (feedbackTex[1]) { feedbackTex[1].destroy(); feedbackTex[1] = null; }
    for (const bt of bloomTex) {
      if (bt) bt.destroy();
    }
    bloomTex = [];
    if (meshFrontTex) { meshFrontTex.destroy(); meshFrontTex = null; }
    if (meshBackTex) { meshBackTex.destroy(); meshBackTex = null; }
    if (meshIdTex) { meshIdTex.destroy(); meshIdTex = null; }
    if (meshDepthTex) { meshDepthTex.destroy(); meshDepthTex = null; }
    if (particleMsaaTex) { particleMsaaTex.destroy(); particleMsaaTex = null; }
    if (particleDepthTex) { particleDepthTex.destroy(); particleDepthTex = null; }
  }

  function ensureOffscreenTextures(w, h) {
    if (sceneTex && texW === w && texH === h) return;
    destroyOffscreenTextures();
    texW = Math.max(16, w);
    texH = Math.max(16, h);

    sceneTex = device.createTexture({
      label: `${label}@hdr-scene`,
      size: [texW, texH],
      mipLevelCount: mipLevels,
      format: hdrFormat,
      usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING,
    });
    sceneMipViews = [];
    for (let m = 0; m < mipLevels; m++) {
      sceneMipViews.push(sceneTex.createView({ baseMipLevel: m, mipLevelCount: 1 }));
    }
    mipBindGroups = [];
    for (let m = 0; m < mipLevels - 1; m++) {
      mipBindGroups.push(
        device.createBindGroup({
          layout: sharedMipLayout,
          entries: [
            { binding: 0, resource: sharedMipSampler },
            { binding: 1, resource: sceneMipViews[m] },
          ],
        })
      );
    }

    opticsOutTex = device.createTexture({
      label: `${label}@optics-hdr-out`,
      size: [texW, texH],
      format: hdrFormat,
      usage:
        GPUTextureUsage.RENDER_ATTACHMENT |
        GPUTextureUsage.TEXTURE_BINDING |
        GPUTextureUsage.COPY_DST,
    });
    feedbackTex = [0, 1].map((i) =>
      device.createTexture({
        label: `${label}@feedback-${i}`,
        size: [texW, texH],
        format: hdrFormat,
        usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING,
      })
    );

    feedbackBindGroups = [0, 1].map((i) =>
      device.createBindGroup({
        layout: sharedPostFxLayout,
        entries: [
          { binding: 0, resource: sharedMipSampler },
          { binding: 1, resource: opticsOutTex.createView() },
          { binding: 2, resource: feedbackTex[i].createView() },
          { binding: 3, resource: { buffer: postFxUniformBuffer } },
        ],
      })
    );
    // 5-Level Half-Res HDR Bloom Pyramid (Game-Engine Downsample + Tent-Filter Upsample)
    bloomTex = [];
    let bw = Math.max(8, texW >> 1);
    let bh = Math.max(8, texH >> 1);
    for (let k = 0; k < 5; k++) {
      bloomTex.push(
        device.createTexture({
          label: `${label}@bloom-${k}`,
          size: [bw, bh],
          format: hdrFormat,
          usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING,
        })
      );
      bw = Math.max(4, bw >> 1);
      bh = Math.max(4, bh >> 1);
    }

    bloomPrefilterBindGroups = [0, 1].map((i) =>
      device.createBindGroup({
        layout: sharedPostFxLayout,
        entries: [
          { binding: 0, resource: sharedMipSampler },
          { binding: 1, resource: feedbackTex[(i + 1) % 2].createView() },
          { binding: 2, resource: sharedDummyTex.createView() },
          { binding: 3, resource: { buffer: postFxUniformBuffer } },
        ],
      })
    );
    bloomDownBindGroups = [];
    for (let k = 0; k < 4; k++) {
      bloomDownBindGroups.push(
        device.createBindGroup({
          layout: sharedPostFxLayout,
          entries: [
            { binding: 0, resource: sharedMipSampler },
            { binding: 1, resource: bloomTex[k].createView() },
            { binding: 2, resource: sharedDummyTex.createView() },
            { binding: 3, resource: { buffer: postFxUniformBuffer } },
          ],
        })
      );
    }
    bloomUpBindGroups = [];
    for (let k = 4; k >= 1; k--) {
      bloomUpBindGroups.push(
        device.createBindGroup({
          layout: sharedPostFxLayout,
          entries: [
            { binding: 0, resource: sharedMipSampler },
            { binding: 1, resource: bloomTex[k].createView() },
            { binding: 2, resource: sharedDummyTex.createView() },
            { binding: 3, resource: { buffer: postFxUniformBuffer } },
          ],
        })
      );
    }

    postFxBindGroups = [0, 1].map((i) =>
      device.createBindGroup({
        layout: sharedPostFxLayout,
        entries: [
          { binding: 0, resource: sharedMipSampler },
          { binding: 1, resource: feedbackTex[(i + 1) % 2].createView() },
          { binding: 2, resource: bloomTex[0].createView() },
          { binding: 3, resource: { buffer: postFxUniformBuffer } },
        ],
      })
    );

    if (hasMesh) {
      meshFrontTex = device.createTexture({
        label: `${label}@mesh-front`,
        size: [texW, texH],
        format: hdrFormat,
        usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING,
      });
      meshBackTex = device.createTexture({
        label: `${label}@mesh-back`,
        size: [texW, texH],
        format: hdrFormat,
        usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING,
      });
      meshIdTex = device.createTexture({
        label: `${label}@mesh-id`,
        size: [texW, texH],
        format: hdrFormat,
        usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING,
      });
      meshDepthTex = device.createTexture({
        label: `${label}@mesh-depth`,
        size: [texW, texH],
        format: "depth24plus",
        usage: GPUTextureUsage.RENDER_ATTACHMENT,
      });
    }
    if (opaqueParticles) {
      particleMsaaTex = device.createTexture({
        label: `${label}@particle-msaa`,
        size: [texW, texH],
        sampleCount: 4,
        format: hdrFormat,
        usage: GPUTextureUsage.RENDER_ATTACHMENT,
      });
      particleDepthTex = device.createTexture({
        label: `${label}@particle-depth`,
        size: [texW, texH],
        sampleCount: 4,
        format: "depth24plus",
        usage: GPUTextureUsage.RENDER_ATTACHMENT,
      });
    }

    sceneTexBindGroup = device.createBindGroup({
      layout: sceneTexLayout,
      entries: [
        { binding: 0, resource: sceneSampler },
        { binding: 1, resource: sceneTex.createView() },
        { binding: 2, resource: (meshFrontTex || sharedDummyTex).createView() },
        { binding: 3, resource: (meshBackTex || sharedDummyTex).createView() },
        { binding: 4, resource: (meshIdTex || sharedDummyTex).createView() },
        { binding: 5, resource: radianceVolumeTex.createView() },
        {
          binding: 6,
          resource: (cardAtlasTex || sharedDummyCardArrayTex).createView({
            dimension: "2d-array",
          }),
        },
      ],
    });
  }

  // Optional async external companion loader (`.lgpa` / `.lgtl` or dynamic card URLs)
  const cleanDemoKey = String(demoId || "").trim().replace(/^:/, "");
  const manifestEntry = DEMO_CARD_MANIFEST[cleanDemoKey];
  const preloadedCompanions =
    typeof globalThis !== "undefined" &&
    (globalThis.__LAGOPUS_PRELOADED_CARDS?.[cleanDemoKey] ||
      globalThis.__LAGOPUS_PRELOADED_COMPANIONS?.[cleanDemoKey]);
  const hasAsyncCardLoad =
    !syncBundledCards &&
    Boolean(
      (manifestEntry && (manifestEntry.cardsUrl || manifestEntry.sheetsUrl)) ||
        (preloadedCompanions && preloadedCompanions.sheets)
    );
  const hasAsyncTimelineLoad = Boolean(
    (manifestEntry && manifestEntry.timelineUrl) ||
      (preloadedCompanions && preloadedCompanions.timeline)
  );
  const requiresAsyncArtwork = hasAsyncCardLoad;

  if (hasAsyncCardLoad || hasAsyncTimelineLoad) {
    const expectedDeckGen = cardDeckGeneration;
    companionReadyPromise = loadDemoCardAndCompanionAssets(device, cleanDemoKey, {
      skipCardDeck: Boolean(syncBundledCards),
    })
      .then((loaded) => {
        if (!loaded || disposed) {
          if (loaded?.cardTex) loaded.cardTex.destroy();
          if (loaded?.timelineBuf) loaded.timelineBuf.destroy();
          return;
        }
        if (loaded.cardTex) {
          if (cardDeckGeneration !== expectedDeckGen) {
            // A newer `replaceCardDeck` call superseded this initial load; discard stale texture!
            loaded.cardTex.destroy();
          } else {
            const prevTex = cardAtlasTex;
            cardAtlasTex = loaded.cardTex;
            if (prevTex) prevTex.destroy();
            if (sceneTex) {
              sceneTexBindGroup = device.createBindGroup({
                layout: sceneTexLayout,
                entries: [
                  { binding: 0, resource: sceneSampler },
                  { binding: 1, resource: sceneTex.createView() },
                  { binding: 2, resource: (meshFrontTex || sharedDummyTex).createView() },
                  { binding: 3, resource: (meshBackTex || sharedDummyTex).createView() },
                  { binding: 4, resource: (meshIdTex || sharedDummyTex).createView() },
                  { binding: 5, resource: radianceVolumeTex.createView() },
                  {
                    binding: 6,
                    resource: cardAtlasTex.createView({ dimension: "2d-array" }),
                  },
                ],
              });
            }
          }
        }
        if (loaded.timelineBuf) {
          const prevTl = companionTimelineBuf;
          companionTimelineBuf = loaded.timelineBuf;
          rebuildMeshTriBindGroup();
          if (prevTl) prevTl.destroy();
          needsParticleInit = true;
        }
        paintLagopusTree();
      })
      .catch((err) => {
        companionLoadError = err;
        console.warn(`[scene-cards] Failed loading companion assets for "${cleanDemoKey}":`, err);
      });
  }

  let startMs = performance.now();
  let lastMs = startMs;
  let stepIndex = 0;
  let disposed = false;

  const sceneHandle = {
    label,
    hasMesh,
    paramsSpec,
    getParamValues: () => paramsArray,
    getPostFxValues: () => postFxArray,
    getMeshName: () => activeMeshName,
    setParam: (slotIdx, val) => {
      if (disposed || slotIdx < 0 || slotIdx >= 32) return;
      paramsArray[slotIdx] = val;
      device.queue.writeBuffer(paramsUniformBuffer, slotIdx * 4, paramsArray.subarray(slotIdx, slotIdx + 1));
    },
    setPostFx: (slotIdx, val) => {
      if (disposed || slotIdx < 0 || slotIdx >= 11) return;
      postFxArray[slotIdx] = val;
      device.queue.writeBuffer(postFxUniformBuffer, 0, postFxArray);
    },
    mutateParams: () => {
      if (disposed) return;
      for (let i = 0; i < Math.min(paramsSpec.length, 32); i++) {
        const s = paramsSpec[i];
        const span = s.max - s.min;
        const delta = (Math.random() - 0.5) * span * 0.55;
        let next = Math.min(s.max, Math.max(s.min, paramsArray[i] + delta));
        if (s.step && s.step >= 1) next = Math.round(next / s.step) * s.step;
        paramsArray[i] = next;
      }
      device.queue.writeBuffer(paramsUniformBuffer, 0, paramsArray);
    },
    resetParams: () => {
      if (disposed) return;
      for (let i = 0; i < Math.min(paramsSpec.length, 32); i++) {
        paramsArray[i] = paramsSpec[i].default;
      }
      device.queue.writeBuffer(paramsUniformBuffer, 0, paramsArray);
    },
    exportPresetJson: (tabId) => {
      const vals = [];
      for (let i = 0; i < paramsSpec.length; i++) vals.push(Number(paramsArray[i].toFixed(4)));
      return JSON.stringify(
        {
          tab: tabId,
          params: vals,
          postFx: Array.from(postFxArray.subarray(0, 5)).map((v) => Number(v.toFixed(4))),
          camera: getCameraState(),
        },
        null,
        2
      );
    },
    applyPresetObj: (preset) => {
      if (!preset || disposed) return;
      if (Array.isArray(preset.params)) {
        for (let i = 0; i < Math.min(preset.params.length, paramsSpec.length); i++) {
          paramsArray[i] = preset.params[i];
        }
        device.queue.writeBuffer(paramsUniformBuffer, 0, paramsArray);
      }
      if (Array.isArray(preset.postFx)) {
        for (let i = 0; i < Math.min(preset.postFx.length, 5); i++) {
          postFxArray[i] = preset.postFx[i];
        }
        device.queue.writeBuffer(postFxUniformBuffer, 0, postFxArray);
      }
      if (preset.camera) applyCameraState(preset.camera);
    },
    resetParticles: () => {
      needsParticleInit = true;
    },
    replaceMeshFromFile: async (file) => {
      if (disposed || !hasMesh) return null;
      const asset = await loadMeshFromFile(file, meshScale);
      uploadMeshAsset(asset);
      return activeMeshName;
    },
    waitReady: async () => {
      if (disposed) return;
      await companionReadyPromise;
      if (!disposed && requiresAsyncArtwork && companionLoadError && cardDeckGeneration === 0) {
        throw companionLoadError;
      }
    },
    waitCompanionAssets: () => sceneHandle.waitReady(),
    renderPaperSheetCanvas,
    setPaperSheetCanvases: (canvases) => {
      if (disposed || !Array.isArray(canvases) || canvases.length === 0) return;
      const nextTex = createPaperTextureArrayFromCanvases(device, canvases, `${label}@canvas-sheets`);
      cardDeckGeneration += 1;
      companionLoadError = null;
      const prevTex = cardAtlasTex;
      cardAtlasTex = nextTex;
      if (prevTex) prevTex.destroy();
      if (sceneTex) {
        sceneTexBindGroup = device.createBindGroup({
          layout: sceneTexLayout,
          entries: [
            { binding: 0, resource: sceneSampler },
            { binding: 1, resource: sceneTex.createView() },
            { binding: 2, resource: (meshFrontTex || sharedDummyTex).createView() },
            { binding: 3, resource: (meshBackTex || sharedDummyTex).createView() },
            { binding: 4, resource: (meshIdTex || sharedDummyTex).createView() },
            { binding: 5, resource: radianceVolumeTex.createView() },
            {
              binding: 6,
              resource: cardAtlasTex.createView({ dimension: "2d-array" }),
            },
          ],
        });
      }
      paintLagopusTree();
    },
    replaceCardDeck: (deckSpec) => {
      if (disposed || !deckSpec) return;
      cardDeckGeneration += 1;
      companionLoadError = null;
      const built = createCardAtlasFromDeckSpec(device, deckSpec, `${label}@custom-cards`);
      const prevTex = cardAtlasTex;
      cardAtlasTex = built.texture;
      if (prevTex) prevTex.destroy();
      if (sceneTex) {
        sceneTexBindGroup = device.createBindGroup({
          layout: sceneTexLayout,
          entries: [
            { binding: 0, resource: sceneSampler },
            { binding: 1, resource: sceneTex.createView() },
            { binding: 2, resource: (meshFrontTex || sharedDummyTex).createView() },
            { binding: 3, resource: (meshBackTex || sharedDummyTex).createView() },
            { binding: 4, resource: (meshIdTex || sharedDummyTex).createView() },
            { binding: 5, resource: radianceVolumeTex.createView() },
            {
              binding: 6,
              resource: cardAtlasTex.createView({ dimension: "2d-array" }),
            },
          ],
        });
      }
      paintLagopusTree();
    },
    dispose: () => {
      if (disposed) return;
      disposed = true;
      destroyOffscreenTextures();
      frameUniformPool.forEach((b) => b.destroy());
      frameUniformRightPool.forEach((b) => b.destroy());
      paramsUniformBuffer.destroy();
      postFxUniformBuffer.destroy();
      volumeAccumBuf.destroy();
      radianceVolumeTex.destroy();
      particleBuffers.forEach((b) => b.destroy());
      if (meshVertexBuf) meshVertexBuf.destroy();
      if (meshIndexBuf) meshIndexBuf.destroy();
      if (meshTriBuf) meshTriBuf.destroy();
      if (cardAtlasTex) cardAtlasTex.destroy();
      if (companionTimelineBuf) companionTimelineBuf.destroy();
      activeSceneHandles.delete(sceneHandle);
    },
  };
  activeSceneHandles.add(sceneHandle);

  // Automatically start calm, steady giant-scale camera fly-through for the Lorenz Attractor demo
  if (isLorenz) {
    startLorenzFlythrough();
  } else {
    setAutopilotEnabled(false);
  }
  const urlCam = readUrlFloatList("cam");
  if (urlCam && urlCam.length === 3) {
    setAutopilotEnabled(false);
    applyCameraState({ pos: [urlCam[0], urlCam[1], urlCam[2]] });
  }
  if (typeof window !== "undefined") {
    window.__lagopusSetCamPos = (x, y, z) => {
      if (!Number.isFinite(x) || !Number.isFinite(y) || !Number.isFinite(z)) return;
      setAutopilotEnabled(false);
      applyCameraState({ pos: [Number(x), Number(y), Number(z)] });
      paintLagopusTree();
    };
  }

  return {
    type: "object",
    hitRegion: null,
    opticsHandle: sceneHandle,
    renderer: (_loopTimes, commandEncoder) => {
      if (disposed) return;
      let timeSec, dtSec;
      if (fixedClockOverride) {
        timeSec = fixedClockOverride.timeSec;
        dtSec = fixedClockOverride.dtSec;
      } else {
        const now = performance.now();
        timeSec = (now - startMs) * 0.001;
        dtSec = Math.min(Math.max((now - lastMs) * 0.001, 0.001), 0.05);
        lastMs = now;
      }

      // Advance Catmull-Rom camera spline when autopilot is active
      tickCameraAutopilot(dtSec);

      const dpr = exportSizeOverride ? 1 : (window.devicePixelRatio || 1);
      const canvasW = exportSizeOverride
        ? exportSizeOverride.width
        : Math.max(16, Math.floor(window.innerWidth * dpr));
      const canvasH = exportSizeOverride
        ? exportSizeOverride.height
        : Math.max(16, Math.floor(window.innerHeight * dpr));
      ensureOffscreenTextures(canvasW, canvasH);

      const lookAt = newLookatPoint();
      const lookDistance = vLength(lookAt);
      const forward = vNormalize(lookAt);
      const upward = getViewerUpward();
      const rightward = vCross(forward, upward);
      const viewportRatio = canvasH / Math.max(1, canvasW);
      const viewerScale = getViewerScale();
      const viewerPos = getViewerPosition();

      frameArray[0] = coneBackScale;
      frameArray[1] = viewportRatio;
      frameArray[2] = lookDistance;
      frameArray[3] = viewerScale;
      frameArray[4] = forward[0];
      frameArray[5] = forward[1];
      frameArray[6] = forward[2];
      frameArray[7] = timeSec;
      frameArray[8] = upward[0];
      frameArray[9] = upward[1];
      frameArray[10] = upward[2];
      frameArray[11] = dtSec;
      frameArray[12] = rightward[0];
      frameArray[13] = rightward[1];
      frameArray[14] = rightward[2];
      frameArray[15] = stepIndex;
      frameArray[16] = viewerPos[0];
      frameArray[17] = viewerPos[1];
      frameArray[18] = viewerPos[2];
      frameArray[19] = dpr;
      frameArray[20] = canvasW;
      frameArray[21] = canvasH;
      frameArray[22] =
        vrMode === "spatial" ? -3.0 : vrMode === "vr360" ? -2.0 : vrMode === "vr180" ? -1.0 : 0.0;
      frameArray[23] = vrMode !== "off" ? vr180Ipd : 0.0;
      frameArray[24] = 0.0;
      frameArray[25] = 0.0;
      frameArray[26] = 1.0;
      frameArray[27] = 0.0;

      const ssaaCount = Math.max(1, Math.min(MAX_SSAA_SAMPLES, offlineSsaaSamples));
      if (ssaaCount > 1 && !ssaaAccumTex) {
        ssaaAccumTex = device.createTexture({
          label: `${label}@ssaa-hdr-accum`,
          size: [texW, texH],
          format: hdrFormat,
          usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC,
        });
        ssaaAccumBindGroup = device.createBindGroup({
          layout: sharedPostFxLayout,
          entries: [
            { binding: 0, resource: sharedMipSampler },
            { binding: 1, resource: opticsOutTex.createView() },
            { binding: 2, resource: sharedDummyTex.createView() },
            { binding: 3, resource: { buffer: postFxUniformBuffer } },
          ],
        });
      }

      for (let s = 0; s < ssaaCount; s++) {
        const subTime =
          ssaaCount > 1
            ? Math.max(0.0, timeSec + ((s + 0.5) / ssaaCount - 0.5) * dtSec * offlineShutterAngle)
            : timeSec;
        // Decorrelated per-frame Halton (2, 3) sub-pixel offset in [-0.5, +0.5] pixel -> full-canvas NDC
        const haltonIdx = (stepIndex % 16) * ssaaCount + s + 1;
        const jx = ssaaCount > 1 ? halton(haltonIdx, 2) - 0.5 : 0.0;
        const jy = ssaaCount > 1 ? halton(haltonIdx, 3) - 0.5 : 0.0;

        frameArray[7] = subTime;
        frameArray[24] = (jx * 2.0) / Math.max(1, canvasW);
        frameArray[25] = (jy * 2.0) / Math.max(1, canvasH);
        frameArray[27] = s;
        device.queue.writeBuffer(frameUniformPool[s], 0, frameArray);

        if (vrMode !== "off") {
          frameArrayRight.set(frameArray);
          frameArrayRight[22] = vrMode === "spatial" ? 3.0 : vrMode === "vr360" ? 2.0 : 1.0;
          device.queue.writeBuffer(frameUniformRightPool[s], 0, frameArrayRight);
        }
      }

      postFxArray[5] = timeSec;
      postFxArray[6] = stepIndex;
      postFxArray[11] = hdrOutputMode ? 1.0 : 0.0;
      postFxGpuArray.set(postFxArray);
      if (vrMode === "vr180" || vrMode === "vr360" || vrMode === "spatial") {
        // Never apply full-canvas radial chromatic aberration, full-canvas vignette, or cross-seam anamorphic streaks
        // across Side-by-Side / Over-Under stereo atlases: preserves exact integer-pixel sharpness & zero eye asymmetry!
        postFxGpuArray[2] = 0.0; // lens_ca = 0 -> exact textureLoad() in post_frag (zero resampling blur!)
        postFxGpuArray[3] = 0.0; // vignette = 0 -> uniform brightness across both eyes
        postFxGpuArray[10] = 0.0; // bloom_anamorphic = 0 -> no horizontal glare bleeding across SBS eye seam
      }
      device.queue.writeBuffer(postFxUniformBuffer, 0, postFxGpuArray);

      const workgroups = Math.ceil(particleCount / 64);
      // Slice 4K/8K+ fullscreen raymarching into 4-16 separate CommandBuffers so Apple Silicon Metal
      // can preempt between tiles (~15ms each) and keep macOS WindowServer desktop compositing silky-smooth!
      const useTiledPreemption = texW * texH >= 3840 * 2160;
      let curEnc = useTiledPreemption
        ? device.createCommandEncoder({ label: `${label}@pre` })
        : commandEncoder;

      // STAGE 0: GPU Particle Init
      if (needsParticleInit) {
        const initPass = curEnc.beginComputePass({ label: `${label}@init` });
        initPass.setPipeline(initPipeline);
        initPass.setBindGroup(0, uniformBindGroup);
        initPass.setBindGroup(1, computeParticleBindGroups[0]);
        initPass.setBindGroup(2, emptyGroup2BindGroup);
        initPass.setBindGroup(3, meshTriBindGroup);
        initPass.dispatchWorkgroups(workgroups);
        initPass.setBindGroup(1, computeParticleBindGroups[1]);
        initPass.dispatchWorkgroups(workgroups);
        initPass.end();
        needsParticleInit = false;
      }

      const ping = stepIndex % 2;

      // STAGE 1: Compute Particle Sim
      const computePass = curEnc.beginComputePass({ label: `${label}@compute` });
      computePass.setPipeline(computePipeline);
      computePass.setBindGroup(0, uniformBindGroup);
      computePass.setBindGroup(1, computeParticleBindGroups[ping]);
      computePass.setBindGroup(2, emptyGroup2BindGroup);
      computePass.setBindGroup(3, meshTriBindGroup);
      computePass.dispatchWorkgroups(workgroups);
      computePass.end();

      // STAGE 1B: Splat & Resolve 64^3 3D Radiance Volume (for 360-deg off-screen reflections!)
      curEnc.clearBuffer(volumeAccumBuf);
      const volPass = curEnc.beginComputePass({ label: `${label}@volume-3d` });
      volPass.setBindGroup(0, volumeBindGroups[ping]);
      volPass.setPipeline(sharedVolSplatPipeline);
      volPass.dispatchWorkgroups(workgroups);
      volPass.setPipeline(sharedVolResolvePipeline);
      volPass.dispatchWorkgroups(volDim / 4, volDim / 4, volDim / 4);
      volPass.end();

      const ssaaWeight = 1.0 / ssaaCount;

      for (let s = 0; s < ssaaCount; s++) {
        const subUniformBG = uniformBindGroupPool[s];
        const subUniformRightBG = uniformBindGroupRightPool[s];
        const subMeshFrameBG = meshFrameBindGroupPool[s];

        // STAGE 2: Optional Dual-Face Mesh G-Buffer
        if (hasMesh && meshVertexBuf && meshIndexBuf && meshIndexCount > 0) {
          const backPass = curEnc.beginRenderPass({
            label: `${label}@mesh-back-${s}`,
            colorAttachments: [
              { view: meshBackTex.createView(), clearValue: { r: 0, g: 0, b: 0, a: 0 }, loadOp: "clear", storeOp: "store" },
            ],
            depthStencilAttachment: {
              view: meshDepthTex.createView(),
              depthClearValue: 0.0,
              depthLoadOp: "clear",
              depthStoreOp: "store",
            },
          });
          backPass.setPipeline(sharedMeshBackPipeline);
          backPass.setBindGroup(0, subMeshFrameBG);
          backPass.setVertexBuffer(0, meshVertexBuf);
          backPass.setIndexBuffer(meshIndexBuf, "uint32");
          backPass.drawIndexed(meshIndexCount);
          backPass.end();

          const frontPass = curEnc.beginRenderPass({
            label: `${label}@mesh-front-${s}`,
            colorAttachments: [
              { view: meshFrontTex.createView(), clearValue: { r: 0, g: 0, b: 0, a: 0 }, loadOp: "clear", storeOp: "store" },
              { view: meshIdTex.createView(), clearValue: { r: 0, g: 0, b: 0, a: 0 }, loadOp: "clear", storeOp: "store" },
            ],
            depthStencilAttachment: {
              view: meshDepthTex.createView(),
              depthClearValue: 1.0,
              depthLoadOp: "clear",
              depthStoreOp: "store",
            },
          });
          frontPass.setPipeline(sharedMeshFrontPipeline);
          frontPass.setBindGroup(0, subMeshFrameBG);
          frontPass.setVertexBuffer(0, meshVertexBuf);
          frontPass.setIndexBuffer(meshIndexBuf, "uint32");
          frontPass.drawIndexed(meshIndexCount);
          frontPass.end();
        }

        // STAGE 3: HDR Particles (4x MSAA hardware resolve for opaque geometric strips) + 4-Level Mipmap
        const particlePassDesc = {
          label: `${label}@particles-hdr-${s}`,
          colorAttachments: [
            opaqueParticles && particleMsaaTex
              ? {
                  view: particleMsaaTex.createView(),
                  resolveTarget: sceneMipViews[0],
                  clearValue: { r: 0, g: 0, b: 0, a: 0 },
                  loadOp: "clear",
                  storeOp: "discard",
                }
              : {
                  view: sceneMipViews[0],
                  clearValue: { r: 0, g: 0, b: 0, a: 0 },
                  loadOp: "clear",
                  storeOp: "store",
                },
          ],
        };
        if (opaqueParticles && particleDepthTex) {
          particlePassDesc.depthStencilAttachment = {
            view: particleDepthTex.createView(),
            depthClearValue: 1.0,
            depthLoadOp: "clear",
            depthStoreOp: "discard",
          };
        }
        const particlePass = curEnc.beginRenderPass(particlePassDesc);
        particlePass.setPipeline(particlePipeline);
        particlePass.setBindGroup(1, readParticleBindGroups[ping]);
        if (vrMode === "vr180" || vrMode === "spatial") {
          const halfW = Math.max(1, Math.floor(texW / 2));
          particlePass.setViewport(0, 0, halfW, texH, 0, 1);
          particlePass.setScissorRect(0, 0, halfW, texH);
          particlePass.setBindGroup(0, subUniformBG);
          particlePass.draw(6, particleCount, 0, 0);
          const rightW = Math.max(1, texW - halfW);
          particlePass.setViewport(halfW, 0, rightW, texH, 0, 1);
          particlePass.setScissorRect(halfW, 0, rightW, texH);
          particlePass.setBindGroup(0, subUniformRightBG);
          particlePass.draw(6, particleCount, 0, 0);
        } else if (vrMode === "vr360") {
          const halfH = Math.max(1, Math.floor(texH / 2));
          particlePass.setViewport(0, 0, texW, halfH, 0, 1);
          particlePass.setScissorRect(0, 0, texW, halfH);
          particlePass.setBindGroup(0, subUniformBG);
          particlePass.draw(6, particleCount, 0, 0);
          const botH = Math.max(1, texH - halfH);
          particlePass.setViewport(0, halfH, texW, botH, 0, 1);
          particlePass.setScissorRect(0, halfH, texW, botH);
          particlePass.setBindGroup(0, subUniformRightBG);
          particlePass.draw(6, particleCount, 0, 0);
        } else {
          particlePass.setBindGroup(0, subUniformBG);
          particlePass.draw(6, particleCount, 0, 0);
        }
        particlePass.end();

        for (let m = 0; m < mipLevels - 1; m++) {
          const mipPass = curEnc.beginRenderPass({
            label: `${label}@mip-${m + 1}-${s}`,
            colorAttachments: [
              { view: sceneMipViews[m + 1], clearValue: { r: 0, g: 0, b: 0, a: 0 }, loadOp: "clear", storeOp: "store" },
            ],
          });
          mipPass.setPipeline(sharedMipPipeline);
          mipPass.setBindGroup(0, mipBindGroups[m]);
          mipPass.draw(3, 1, 0, 0);
          mipPass.end();
        }

        // STAGE 4: Fullscreen Optics Composite -> opticsOutTex (HDR)
        if (useTiledPreemption) {
          device.queue.submit([curEnc.finish()]);
          const tileCols = texW >= 5000 ? 4 : 2;
          const tileRows = texH >= 3000 ? 4 : 2;
          const opticsView = opticsOutTex.createView();
          let tIdx = 0;
          for (let ty = 0; ty < tileRows; ty++) {
            const y0 = Math.floor((ty * texH) / tileRows);
            const y1 = Math.floor(((ty + 1) * texH) / tileRows);
            const th = y1 - y0;
            if (th <= 0) continue;
            for (let tx = 0; tx < tileCols; tx++) {
              const x0 = Math.floor((tx * texW) / tileCols);
              const x1 = Math.floor(((tx + 1) * texW) / tileCols);
              const tw = x1 - x0;
              if (tw <= 0) continue;
              const tileEnc = device.createCommandEncoder({ label: `${label}@optics-tile-${s}-${tIdx}` });
              const opticsPass = tileEnc.beginRenderPass({
                label: `${label}@optics-hdr-${s}-${tIdx}`,
                colorAttachments: [
                  {
                    view: opticsView,
                    clearValue: { r: 0.01, g: 0.015, b: 0.03, a: 1.0 },
                    loadOp: tIdx === 0 ? "clear" : "load",
                    storeOp: "store",
                  },
                ],
              });
              opticsPass.setPipeline(opticsPipeline);
              opticsPass.setBindGroup(0, subUniformBG);
              opticsPass.setBindGroup(1, readParticleBindGroups[ping]);
              opticsPass.setBindGroup(2, sceneTexBindGroup);
              opticsPass.setBindGroup(3, meshTriBindGroup);
              opticsPass.setScissorRect(x0, y0, tw, th);
              opticsPass.draw(3, 1, 0, 0);
              opticsPass.end();
              device.queue.submit([tileEnc.finish()]);
              tIdx++;
            }
          }
          curEnc =
            s === ssaaCount - 1
              ? commandEncoder
              : device.createCommandEncoder({ label: `${label}@sub-${s}` });
        } else {
          const opticsPass = curEnc.beginRenderPass({
            label: `${label}@optics-hdr-${s}`,
            colorAttachments: [
              { view: opticsOutTex.createView(), clearValue: { r: 0.01, g: 0.015, b: 0.03, a: 1.0 }, loadOp: "clear", storeOp: "store" },
            ],
          });
          opticsPass.setPipeline(opticsPipeline);
          opticsPass.setBindGroup(0, subUniformBG);
          opticsPass.setBindGroup(1, readParticleBindGroups[ping]);
          opticsPass.setBindGroup(2, sceneTexBindGroup);
          opticsPass.setBindGroup(3, meshTriBindGroup);
          opticsPass.draw(3, 1, 0, 0);
          opticsPass.end();
        }

        if (ssaaCount > 1 && ssaaAccumTex && ssaaAccumBindGroup) {
          const accumPass = curEnc.beginRenderPass({
            label: `${label}@ssaa-accum-${s}`,
            colorAttachments: [
              {
                view: ssaaAccumTex.createView(),
                clearValue: { r: 0, g: 0, b: 0, a: 0 },
                loadOp: s === 0 ? "clear" : "load",
                storeOp: "store",
              },
            ],
          });
          accumPass.setPipeline(sharedSsaaAccumPipeline);
          accumPass.setBlendConstant({ r: ssaaWeight, g: ssaaWeight, b: ssaaWeight, a: ssaaWeight });
          accumPass.setBindGroup(0, ssaaAccumBindGroup);
          accumPass.draw(3, 1, 0, 0);
          accumPass.end();
        }
      }

      if (ssaaCount > 1 && ssaaAccumTex) {
        commandEncoder.copyTextureToTexture(
          { texture: ssaaAccumTex },
          { texture: opticsOutTex },
          [texW, texH, 1]
        );
      }

      // STAGE 5A: Temporal Feedback Blend -> feedbackTex[(ping+1)%2]
      const fbPass = commandEncoder.beginRenderPass({
        label: `${label}@feedback`,
        colorAttachments: [
          { view: feedbackTex[(ping + 1) % 2].createView(), clearValue: { r: 0, g: 0, b: 0, a: 1 }, loadOp: "clear", storeOp: "store" },
        ],
      });
      fbPass.setPipeline(sharedFeedbackPipeline);
      fbPass.setBindGroup(0, feedbackBindGroups[ping]);
      fbPass.draw(3, 1, 0, 0);
      fbPass.end();

      // STAGE 5B: AAA Game-Engine 5-Level Physically-Based HDR Bloom Pyramid
      if (postFxArray[7] > 0.005 && bloomTex.length === 5) {
        const prePass = commandEncoder.beginRenderPass({
          label: `${label}@bloom-prefilter`,
          colorAttachments: [
            { view: bloomTex[0].createView(), clearValue: { r: 0, g: 0, b: 0, a: 1 }, loadOp: "clear", storeOp: "store" },
          ],
        });
        prePass.setPipeline(sharedBloomPrefilterPipeline);
        prePass.setBindGroup(0, bloomPrefilterBindGroups[ping]);
        prePass.draw(3, 1, 0, 0);
        prePass.end();

        for (let k = 0; k < 4; k++) {
          const downPass = commandEncoder.beginRenderPass({
            label: `${label}@bloom-down-${k + 1}`,
            colorAttachments: [
              { view: bloomTex[k + 1].createView(), clearValue: { r: 0, g: 0, b: 0, a: 1 }, loadOp: "clear", storeOp: "store" },
            ],
          });
          downPass.setPipeline(sharedBloomDownsamplePipeline);
          downPass.setBindGroup(0, bloomDownBindGroups[k]);
          downPass.draw(3, 1, 0, 0);
          downPass.end();
        }

        for (let u = 0; u < 4; u++) {
          const dstIdx = 3 - u;
          const upPass = commandEncoder.beginRenderPass({
            label: `${label}@bloom-up-${dstIdx}`,
            colorAttachments: [
              { view: bloomTex[dstIdx].createView(), loadOp: "load", storeOp: "store" },
            ],
          });
          upPass.setPipeline(sharedBloomUpsamplePipeline);
          upPass.setBindGroup(0, bloomUpBindGroups[u]);
          upPass.draw(3, 1, 0, 0);
          upPass.end();
        }
      }

      // STAGE 5C: Film Post-FX + HDR Bloom Composite -> Swapchain Canvas
      // STAGE 5C: Film Post-FX + HDR Bloom Composite -> Swapchain Canvas (plus 16-bit float -> 10-bit I420P10 readback in HDR mode)
      const targetView = context.getCurrentTexture().createView();
      const depthTexture = getDepthTexture();

      const postPass = commandEncoder.beginRenderPass({
        label: `${label}@postfx`,
        colorAttachments: [
          { view: targetView, clearValue: { r: 0.01, g: 0.015, b: 0.03, a: 1.0 }, loadOp: "clear", storeOp: "store" },
        ],
        depthStencilAttachment: {
          view: depthTexture.createView(),
          depthClearValue: 1.0,
          depthLoadOp: "clear",
          depthStoreOp: "store",
          stencilLoadOp: "clear",
          stencilStoreOp: "store",
        },
      });
      postPass.setPipeline(sharedPostFxPipeline);
      postPass.setBindGroup(0, postFxBindGroups[ping]);
      postPass.draw(3, 1, 0, 0);
      postPass.end();

      if (hdrOutputMode && sharedPostFxHdr16Pipeline && sharedI420P10Pipeline) {
        const evenW = texW & ~1;
        const evenH = texH & ~1;
        const exactBytes = (evenW * evenH + (evenW >> 1) * (evenH >> 1) * 2) * 2;
        const alignedBytes = (exactBytes + 3) & ~3;
        if (!hdrCaptureTex || hdrI420ByteLen !== exactBytes) {
          if (hdrCaptureTex) hdrCaptureTex.destroy();
          if (hdrI420StorageBuf) hdrI420StorageBuf.destroy();
          if (hdrI420StagingBuf) hdrI420StagingBuf.destroy();
          hdrCaptureTex = device.createTexture({
            label: `${label}@hdr16-capture`,
            size: [evenW, evenH],
            format: "rgba16float",
            usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING,
          });
          hdrI420StorageBuf = device.createBuffer({
            label: `${label}@i420p10-storage`,
            size: alignedBytes,
            usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_SRC | GPUBufferUsage.COPY_DST,
          });
          hdrI420StagingBuf = device.createBuffer({
            label: `${label}@i420p10-staging`,
            size: alignedBytes,
            usage: GPUBufferUsage.MAP_READ | GPUBufferUsage.COPY_DST,
          });
          hdrI420BindGroup = device.createBindGroup({
            layout: sharedI420P10Layout,
            entries: [
              { binding: 0, resource: hdrCaptureTex.createView() },
              { binding: 1, resource: { buffer: hdrI420StorageBuf } },
            ],
          });
          hdrI420ByteLen = exactBytes;
        }

        const hdr16Pass = commandEncoder.beginRenderPass({
          label: `${label}@postfx-hdr16`,
          colorAttachments: [
            { view: hdrCaptureTex.createView(), clearValue: { r: 0, g: 0, b: 0, a: 1 }, loadOp: "clear", storeOp: "store" },
          ],
        });
        hdr16Pass.setPipeline(sharedPostFxHdr16Pipeline);
        hdr16Pass.setBindGroup(0, postFxBindGroups[ping]);
        hdr16Pass.draw(3, 1, 0, 0);
        hdr16Pass.end();

        commandEncoder.clearBuffer(hdrI420StorageBuf, 0, alignedBytes);
        const packPass = commandEncoder.beginComputePass({ label: `${label}@pack-i420p10` });
        packPass.setPipeline(sharedI420P10Pipeline);
        packPass.setBindGroup(0, hdrI420BindGroup);
        packPass.dispatchWorkgroups(Math.ceil((evenW >> 1) / 8), Math.ceil((evenH >> 1) / 8), 1);
        packPass.end();

        commandEncoder.copyBufferToBuffer(hdrI420StorageBuf, 0, hdrI420StagingBuf, 0, alignedBytes);
        latestHdrReadback = {
          stagingBuf: hdrI420StagingBuf,
          byteLength: exactBytes,
          width: evenW,
          height: evenH,
        };
      } else {
        latestHdrReadback = null;
      }

      setBufferNeedClear(false);
      stepIndex += 1;
    },
  };
}

// ============================================================================
// Auto-Derived HUD: Bottom Nav + Right-Side Params, Post-FX, Presets, Camera Rig & Recording
// ============================================================================
let activeDropHandle = null;
let dropBound = false;

function ensureGlobalMeshDropListener(onMeshUpdated) {
  if (dropBound) return;
  dropBound = true;
  window.addEventListener("dragover", (e) => {
    if (activeDropHandle && activeDropHandle.hasMesh) e.preventDefault();
  });
  window.addEventListener("drop", async (e) => {
    if (!activeDropHandle || !activeDropHandle.hasMesh) return;
    e.preventDefault();
    const file = e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0];
    if (!file) return;
    try {
      const meshLabel = await activeDropHandle.replaceMeshFromFile(file);
      onMeshUpdated(meshLabel, null);
    } catch (err) {
      console.error(err);
      onMeshUpdated(null, err.message || String(err));
    }
  });
}

if (typeof window !== "undefined") {
  window.__lagopusStepFrame = stepDeterministicFrame;
  window.__lagopusSetExportSize = setOfflineExportSize;
  window.__lagopusSetVrMode = setVrMode;
  window.__lagopusGetVrMode = getVrMode;
  window.__lagopusSetVr180Mode = setVr180Mode;
  window.__lagopusIsVr180Mode = isVr180Mode;
  window.__lagopusSetHdrMode = setHdrMode;
  window.__lagopusGetHdrMode = getHdrMode;
  window.__lagopusCreateHdrVideoFrame = createHdrVideoFrame;
  window.__lagopusSetSsaa = setSsaaConfig;
  window.__lagopusGetSsaa = getSsaaConfig;
  window.__lagopusWaitSceneReady = waitActiveSceneReady;
  window.__lagopusWaitCompanionAssets = waitActiveSceneReady;
  window.__lagopusWaitGpuIdle = waitGpuIdle;
  window.__lagopusPauseLoop = () => {
    const wasRunning = animRunning;
    stopAnimationLoop();
    return wasRunning;
  };
  window.__lagopusResumeLoop = (wasRunning) => {
    if (wasRunning) startAnimationLoop();
  };
}

export function syncShowcaseHud(tabsList, activeTab, activeRenderObj, onSelect) {
  const handle = activeRenderObj && activeRenderObj.opticsHandle ? activeRenderObj.opticsHandle : null;
  activeDropHandle = handle;
  ensureGlobalMeshDropListener((meshLabel, errMsg) => {
    if (errMsg) sharedCanvasUI.setStatus(`ERR: ${errMsg}`, "#fca5a5");
    else if (meshLabel) sharedCanvasUI.setStatus(`LOADED: ${meshLabel}`, "#86efac");
  });
  sharedCanvasUI.sync(tabsList, activeTab, activeRenderObj, onSelect);
}
