// Lagopus Optics v2.5 — 5-Stage Pass Graph + Temporal Feedback + Film Post-FX + Camera Rig + Presets HUD
// Zero TypeScript; shares GPUDevice, GPUCanvasContext, DepthTexture & Gamepad/Touch Camera with @triadica/lagopus

import {
  atomDevice,
  atomContext,
  atomDepthTexture,
  atomBufferNeedClear,
  atomCanvasTexture,
  atomBloomEnabled,
} from "@triadica/lagopus/lib/global.mjs";
import { coneBackScale } from "@triadica/lagopus/lib/config.mjs";
import {
  atomViewerPosition,
  atomViewerScale,
  atomViewerUpward,
  newLookatPoint,
} from "@triadica/lagopus/lib/perspective.mjs";
import { paintLagopusTree } from "@triadica/lagopus/lib/paint.mjs";
import { vNormalize, vCross, vLength } from "@triadica/touch-control";
import { buildProceduralTorusKnot, loadMeshFromFile } from "./mesh-loader.mjs";
import {
  startCanvasRecording,
  stopCanvasRecording,
  captureCanvasPng,
  isRecording,
  pickSupportedVideoFormat,
} from "./video-recorder.mjs";
import {
  captureCameraBookmark,
  clearCameraBookmarks,
  getCameraBookmarkCount,
  isAutopilotEnabled,
  setAutopilotEnabled,
  getCameraState,
  applyCameraState,
  tickCameraAutopilot,
} from "./camera-rig.mjs";

let animRafId = null;
let animRunning = false;
let fixedClockOverride = null; // { timeSec, dtSec } when doing deterministic offline capture
const activeSceneHandles = new Set();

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

export function stepDeterministicFrame(dtSec = 1 / 60, timeSec = 0) {
  fixedClockOverride = { dtSec, timeSec };
  try {
    paintLagopusTree();
  } finally {
    fixedClockOverride = null;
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
let sharedFeedbackPipeline = null;
let sharedPostFxPipeline = null;
let sharedPostFxLayout = null;
let sharedDummyTex = null;
let sharedDummyTriBuf = null;

function ensureSharedResources(device, mipShaderCode, meshGbufferShaderCode, postFxShaderCode) {
  if (cachedSharedDevice === device && sharedMipPipeline && sharedMeshFrontPipeline && sharedPostFxPipeline) {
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
}

// ============================================================================
// 5-Stage Optical Scene Factory + Temporal Feedback & Post-FX
// ============================================================================
export function createOpticalSceneV2(options) {
  const {
    label = "optics-scene",
    shader,
    mipShader,
    meshGbufferShader,
    postFxShader,
    particleCount = 32768,
    hasMesh = false,
    meshPreset = "torus-knot",
    meshScale = 135.0,
    paramsSpec = [],
  } = options;

  const device = atomDevice.deref();
  const context = atomContext.deref();
  if (!device || !context) {
    throw new Error("Lagopus WebGPU device/context not initialized");
  }

  ensureSharedResources(device, mipShader, meshGbufferShader, postFxShader);

  const hdrFormat = "rgba16float";
  const mipLevels = 4;

  const shaderModule = device.createShaderModule({
    label: `${label}@optics`,
    code: shader,
  });
  shaderModule.getCompilationInfo().then((info) => {
    globalThis.__lagopusHandleCompilationInfo?.(info, shader);
  });

  // FrameUniforms (28 floats = 112 bytes)
  const frameArray = new Float32Array(28);
  const frameUniformBuffer = device.createBuffer({
    label: `${label}@frame-uniform`,
    size: frameArray.byteLength,
    usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
  });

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

  // PostFxUniforms (8 floats = 32 bytes: feedback, grain, lens_ca, vignette, palette_mode, time, frame_index, pad)
  const postFxArray = new Float32Array([0.0, 0.022, 0.30, 0.22, 0.0, 0.0, 0.0, 0.0]);
  const urlFx = readUrlFloatList("fx");
  if (urlFx) {
    for (let i = 0; i < Math.min(urlFx.length, 5); i++) {
      postFxArray[i] = urlFx[i];
    }
  }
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

  // Mesh GPU Buffers
  let meshVertexBuf = null;
  let meshIndexBuf = null;
  let meshIndexCount = 0;
  let meshTriBuf = null;
  let activeMeshName = hasMesh ? meshPreset : null;
  let meshTriBindGroup = null;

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
    ],
  });

  const uniformBindGroup = device.createBindGroup({
    layout: uniformLayout,
    entries: [
      { binding: 0, resource: { buffer: frameUniformBuffer } },
      { binding: 1, resource: { buffer: paramsUniformBuffer } },
    ],
  });

  const meshFrameBindGroup = device.createBindGroup({
    layout: sharedMeshUniformLayout,
    entries: [{ binding: 0, resource: { buffer: frameUniformBuffer } }],
  });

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
    addressModeU: "clamp-to-edge",
    addressModeV: "clamp-to-edge",
  });

  let needsParticleInit = true;

  function uploadMeshAsset(asset) {
    if (meshVertexBuf) meshVertexBuf.destroy();
    if (meshIndexBuf) meshIndexBuf.destroy();
    if (meshTriBuf) meshTriBuf.destroy();

    meshVertexBuf = device.createBuffer({
      label: `${label}@mesh-vbo`,
      size: asset.vertexData.byteLength,
      usage: GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST,
      mappedAtCreation: true,
    });
    new Float32Array(meshVertexBuf.getMappedRange()).set(asset.vertexData);
    meshVertexBuf.unmap();

    meshIndexBuf = device.createBuffer({
      label: `${label}@mesh-ibo`,
      size: asset.indexData.byteLength,
      usage: GPUBufferUsage.INDEX | GPUBufferUsage.COPY_DST,
      mappedAtCreation: true,
    });
    new Uint32Array(meshIndexBuf.getMappedRange()).set(asset.indexData);
    meshIndexBuf.unmap();
    meshIndexCount = asset.indexCount;

    meshTriBuf = device.createBuffer({
      label: `${label}@mesh-tris`,
      size: asset.triData.byteLength,
      usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST,
      mappedAtCreation: true,
    });
    new Float32Array(meshTriBuf.getMappedRange()).set(asset.triData);
    meshTriBuf.unmap();

    meshTriBindGroup = device.createBindGroup({
      layout: meshTriLayout,
      entries: [{ binding: 0, resource: { buffer: meshTriBuf } }],
    });

    activeMeshName = `${asset.name} (${asset.triCount.toLocaleString()} tris)`;
    needsParticleInit = true;
  }

  if (hasMesh) {
    uploadMeshAsset(buildProceduralTorusKnot(3, 5, 160, 26, meshScale));
  } else {
    meshTriBindGroup = device.createBindGroup({
      layout: meshTriLayout,
      entries: [{ binding: 0, resource: { buffer: sharedDummyTriBuf } }],
    });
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

  const particlePipeline = device.createRenderPipeline({
    label: `${label}@particle-pipeline`,
    layout: device.createPipelineLayout({
      bindGroupLayouts: [uniformLayout, readParticleLayout],
    }),
    vertex: { module: shaderModule, entryPoint: "particle_vert" },
    fragment: {
      module: shaderModule,
      entryPoint: "particle_frag",
      targets: [
        {
          format: hdrFormat,
          blend: {
            color: { srcFactor: "one", dstFactor: "one", operation: "add" },
            alpha: { srcFactor: "one", dstFactor: "one", operation: "add" },
          },
        },
      ],
    },
    primitive: { topology: "triangle-list" },
  });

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
  let feedbackTex = [null, null];
  let feedbackBindGroups = [null, null];
  let postFxBindGroups = [null, null];
  let meshFrontTex = null;
  let meshBackTex = null;
  let meshIdTex = null;
  let meshDepthTex = null;
  let sceneTexBindGroup = null;
  let texW = 0;
  let texH = 0;

  function destroyOffscreenTextures() {
    if (sceneTex) { sceneTex.destroy(); sceneTex = null; }
    if (opticsOutTex) { opticsOutTex.destroy(); opticsOutTex = null; }
    if (feedbackTex[0]) { feedbackTex[0].destroy(); feedbackTex[0] = null; }
    if (feedbackTex[1]) { feedbackTex[1].destroy(); feedbackTex[1] = null; }
    if (meshFrontTex) { meshFrontTex.destroy(); meshFrontTex = null; }
    if (meshBackTex) { meshBackTex.destroy(); meshBackTex = null; }
    if (meshIdTex) { meshIdTex.destroy(); meshIdTex = null; }
    if (meshDepthTex) { meshDepthTex.destroy(); meshDepthTex = null; }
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
      usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING,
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
    postFxBindGroups = [0, 1].map((i) =>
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

    sceneTexBindGroup = device.createBindGroup({
      layout: sceneTexLayout,
      entries: [
        { binding: 0, resource: sceneSampler },
        { binding: 1, resource: sceneTex.createView() },
        { binding: 2, resource: (meshFrontTex || sharedDummyTex).createView() },
        { binding: 3, resource: (meshBackTex || sharedDummyTex).createView() },
        { binding: 4, resource: (meshIdTex || sharedDummyTex).createView() },
      ],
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
      if (disposed || slotIdx < 0 || slotIdx >= 5) return;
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
    dispose: () => {
      if (disposed) return;
      disposed = true;
      destroyOffscreenTextures();
      frameUniformBuffer.destroy();
      paramsUniformBuffer.destroy();
      postFxUniformBuffer.destroy();
      particleBuffers.forEach((b) => b.destroy());
      if (meshVertexBuf) meshVertexBuf.destroy();
      if (meshIndexBuf) meshIndexBuf.destroy();
      if (meshTriBuf) meshTriBuf.destroy();
      activeSceneHandles.delete(sceneHandle);
    },
  };
  activeSceneHandles.add(sceneHandle);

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

      const dpr = window.devicePixelRatio || 1;
      const canvasW = Math.max(16, Math.floor(window.innerWidth * dpr));
      const canvasH = Math.max(16, Math.floor(window.innerHeight * dpr));
      ensureOffscreenTextures(canvasW, canvasH);

      const lookAt = newLookatPoint();
      const lookDistance = vLength(lookAt);
      const forward = vNormalize(lookAt);
      const upward = atomViewerUpward.deref();
      const rightward = vCross(forward, upward);
      const viewportRatio = window.innerHeight / Math.max(1, window.innerWidth);
      const viewerScale = atomViewerScale.deref();
      const viewerPos = atomViewerPosition.deref();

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
      frameArray[22] = 0;
      frameArray[23] = 0;

      device.queue.writeBuffer(frameUniformBuffer, 0, frameArray);

      postFxArray[5] = timeSec;
      postFxArray[6] = stepIndex;
      device.queue.writeBuffer(postFxUniformBuffer, 0, postFxArray);

      const workgroups = Math.ceil(particleCount / 64);

      // STAGE 0: GPU Particle Init
      if (needsParticleInit) {
        const initPass = commandEncoder.beginComputePass({ label: `${label}@init` });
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
      const computePass = commandEncoder.beginComputePass({ label: `${label}@compute` });
      computePass.setPipeline(computePipeline);
      computePass.setBindGroup(0, uniformBindGroup);
      computePass.setBindGroup(1, computeParticleBindGroups[ping]);
      computePass.setBindGroup(2, emptyGroup2BindGroup);
      computePass.setBindGroup(3, meshTriBindGroup);
      computePass.dispatchWorkgroups(workgroups);
      computePass.end();

      // STAGE 2: Optional Dual-Face Mesh G-Buffer
      if (hasMesh && meshVertexBuf && meshIndexBuf && meshIndexCount > 0) {
        const backPass = commandEncoder.beginRenderPass({
          label: `${label}@mesh-back`,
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
        backPass.setBindGroup(0, meshFrameBindGroup);
        backPass.setVertexBuffer(0, meshVertexBuf);
        backPass.setIndexBuffer(meshIndexBuf, "uint32");
        backPass.drawIndexed(meshIndexCount);
        backPass.end();

        const frontPass = commandEncoder.beginRenderPass({
          label: `${label}@mesh-front`,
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
        frontPass.setBindGroup(0, meshFrameBindGroup);
        frontPass.setVertexBuffer(0, meshVertexBuf);
        frontPass.setIndexBuffer(meshIndexBuf, "uint32");
        frontPass.drawIndexed(meshIndexCount);
        frontPass.end();
      }

      // STAGE 3: HDR Particles + 4-Level Mipmap
      const particlePass = commandEncoder.beginRenderPass({
        label: `${label}@particles-hdr`,
        colorAttachments: [
          { view: sceneMipViews[0], clearValue: { r: 0, g: 0, b: 0, a: 0 }, loadOp: "clear", storeOp: "store" },
        ],
      });
      particlePass.setPipeline(particlePipeline);
      particlePass.setBindGroup(0, uniformBindGroup);
      particlePass.setBindGroup(1, readParticleBindGroups[ping]);
      particlePass.draw(6, particleCount, 0, 0);
      particlePass.end();

      for (let m = 0; m < mipLevels - 1; m++) {
        const mipPass = commandEncoder.beginRenderPass({
          label: `${label}@mip-${m + 1}`,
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
      const opticsPass = commandEncoder.beginRenderPass({
        label: `${label}@optics-hdr`,
        colorAttachments: [
          { view: opticsOutTex.createView(), clearValue: { r: 0.01, g: 0.015, b: 0.03, a: 1.0 }, loadOp: "clear", storeOp: "store" },
        ],
      });
      opticsPass.setPipeline(opticsPipeline);
      opticsPass.setBindGroup(0, uniformBindGroup);
      opticsPass.setBindGroup(1, readParticleBindGroups[ping]);
      opticsPass.setBindGroup(2, sceneTexBindGroup);
      opticsPass.setBindGroup(3, meshTriBindGroup);
      opticsPass.draw(3, 1, 0, 0);
      opticsPass.end();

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

      // STAGE 5B: Film Post-FX (Lens CA, Cosine Palette, Vignette, Grain) -> Swapchain Canvas
      const targetView = atomBloomEnabled.deref()
        ? atomCanvasTexture.deref().createView()
        : context.getCurrentTexture().createView();
      const depthTexture = atomDepthTexture.deref();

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

      atomBufferNeedClear.reset(false);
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
}

export function syncShowcaseHud(tabsList, activeTab, activeRenderObj, onSelect) {
  // 1) Bottom-Left Demo Switcher Bar
  let navRoot = document.getElementById("lagopus-optics-hud");
  if (!navRoot) {
    navRoot = document.createElement("div");
    navRoot.id = "lagopus-optics-hud";
    Object.assign(navRoot.style, {
      position: "fixed",
      left: "12px",
      bottom: "12px",
      zIndex: "20",
      display: "flex",
      flexWrap: "wrap",
      gap: "6px",
      maxWidth: "min(840px, calc(100vw - 24px))",
      padding: "8px 10px",
      borderRadius: "10px",
      background: "rgba(10, 14, 26, 0.74)",
      backdropFilter: "blur(8px)",
      border: "1px solid rgba(255, 255, 255, 0.14)",
      fontFamily: "system-ui, -apple-system, sans-serif",
      fontSize: "12px",
      color: "#e2e8f0",
      userSelect: "none",
    });
    document.body.appendChild(navRoot);
  }

  navRoot.innerHTML = "";
  for (const item of tabsList) {
    const btn = document.createElement("button");
    btn.textContent = item.label;
    const isActive = item.id === activeTab;
    const isMesh = item.group === "mesh-optics";
    const isDsl = item.group === "dsl-optics";
    const isOptics = item.group === "optics" || isMesh || isDsl;
    Object.assign(btn.style, {
      cursor: "pointer",
      border: isActive
        ? "1px solid rgba(125, 211, 252, 0.95)"
        : isDsl
          ? "1px solid rgba(251, 191, 36, 0.6)"
          : isMesh
            ? "1px solid rgba(244, 114, 182, 0.55)"
            : isOptics
              ? "1px solid rgba(94, 234, 212, 0.45)"
              : "1px solid rgba(255, 255, 255, 0.14)",
      borderRadius: "6px",
      padding: "4px 9px",
      fontSize: "12px",
      fontWeight: isOptics ? "600" : "400",
      color: isActive ? "#0b1120" : isDsl ? "#fde68a" : isMesh ? "#fbcfe8" : isOptics ? "#99f6e4" : "#cbd5e1",
      background: isActive
        ? "#7dd3fc"
        : isDsl
          ? "rgba(245, 158, 11, 0.18)"
          : isMesh
            ? "rgba(236, 72, 153, 0.18)"
            : isOptics
              ? "rgba(20, 184, 166, 0.16)"
              : "rgba(255, 255, 255, 0.05)",
      transition: "all 0.15s ease",
    });
    btn.onclick = () => {
      try {
        const url = new URL(window.location.href);
        url.searchParams.set("tab", item.id);
        url.searchParams.delete("p");
        url.searchParams.delete("fx");
        window.history.replaceState(null, "", url.toString());
      } catch (_e) {}
      onSelect(item.id);
    };
    navRoot.appendChild(btn);
  }

  // 2) Right-Side Panel
  const handle = activeRenderObj && activeRenderObj.opticsHandle ? activeRenderObj.opticsHandle : null;
  activeDropHandle = handle;

  let panel = document.getElementById("lagopus-params-hud");
  if (!handle || !handle.paramsSpec || handle.paramsSpec.length === 0) {
    if (panel) panel.style.display = "none";
    return;
  }

  if (!panel) {
    panel = document.createElement("div");
    panel.id = "lagopus-params-hud";
    Object.assign(panel.style, {
      position: "fixed",
      right: "14px",
      top: "14px",
      zIndex: "20",
      width: "252px",
      maxHeight: "calc(100vh - 28px)",
      overflowY: "auto",
      padding: "12px 14px",
      borderRadius: "12px",
      background: "rgba(10, 14, 28, 0.78)",
      backdropFilter: "blur(10px)",
      border: "1px solid rgba(255, 255, 255, 0.15)",
      fontFamily: "system-ui, -apple-system, sans-serif",
      fontSize: "12px",
      color: "#e2e8f0",
      userSelect: "none",
    });
    document.body.appendChild(panel);
  }
  panel.style.display = "block";
  panel.innerHTML = "";

  const makeSmallBtn = (txt, fn) => {
    const b = document.createElement("button");
    b.textContent = txt;
    Object.assign(b.style, {
      flex: "1",
      cursor: "pointer",
      padding: "4px 6px",
      borderRadius: "6px",
      border: "1px solid rgba(255,255,255,0.18)",
      background: "rgba(255,255,255,0.07)",
      color: "#e2e8f0",
      fontSize: "11px",
    });
    b.onclick = fn;
    return b;
  };

  const makeSliderRow = (labelText, min, max, step, initVal, onChange) => {
    const row = document.createElement("div");
    row.style.marginBottom = "7px";
    const labelRow = document.createElement("div");
    Object.assign(labelRow.style, {
      display: "flex",
      justifyContent: "space-between",
      marginBottom: "2px",
      fontSize: "11px",
      color: "#cbd5e1",
    });
    const nameEl = document.createElement("span");
    nameEl.textContent = labelText;
    const valEl = document.createElement("span");
    valEl.style.fontFamily = "ui-monospace, monospace";
    valEl.style.color = "#99f6e4";
    valEl.textContent = Number(initVal).toFixed(2);
    labelRow.appendChild(nameEl);
    labelRow.appendChild(valEl);

    const input = document.createElement("input");
    input.type = "range";
    input.min = String(min);
    input.max = String(max);
    input.step = String(step || 0.01);
    input.value = String(initVal);
    Object.assign(input.style, { width: "100%", accentColor: "#38bdf8", cursor: "pointer" });
    input.oninput = () => {
      const v = parseFloat(input.value);
      valEl.textContent = v.toFixed(2);
      onChange(v);
    };
    row.appendChild(labelRow);
    row.appendChild(input);
    return { row, input, valEl };
  };

  const header = document.createElement("div");
  Object.assign(header.style, {
    fontWeight: "600",
    fontSize: "12px",
    color: "#7dd3fc",
    marginBottom: "8px",
  });
  header.textContent = `参数调控 · ${handle.label}`;
  panel.appendChild(header);

  const values = handle.getParamValues();
  const sliderRefs = [];
  handle.paramsSpec.forEach((spec, idx) => {
    const ctrl = makeSliderRow(spec.label, spec.min, spec.max, spec.step, values[idx], (v) =>
      handle.setParam(idx, v)
    );
    sliderRefs.push({ ...ctrl, spec, idx });
    panel.appendChild(ctrl.row);
  });

  const syncSliders = () => {
    const cur = handle.getParamValues();
    sliderRefs.forEach(({ input, valEl, idx }) => {
      input.value = String(cur[idx]);
      valEl.textContent = Number(cur[idx]).toFixed(2);
    });
  };

  // Presets & Mutate Toolbar
  const actionRow1 = document.createElement("div");
  Object.assign(actionRow1.style, { display: "flex", gap: "5px", marginTop: "6px" });
  actionRow1.appendChild(
    makeSmallBtn("随机变异", () => {
      handle.mutateParams();
      syncSliders();
    })
  );
  actionRow1.appendChild(
    makeSmallBtn("重置参数", () => {
      handle.resetParams();
      syncSliders();
    })
  );
  actionRow1.appendChild(makeSmallBtn("重置粒子", () => handle.resetParticles()));
  panel.appendChild(actionRow1);

  const presetStatus = document.createElement("div");
  Object.assign(presetStatus.style, { fontSize: "10px", color: "#94a3b8", marginTop: "4px", minHeight: "13px" });

  const actionRow2 = document.createElement("div");
  Object.assign(actionRow2.style, { display: "flex", gap: "5px", marginTop: "5px" });
  actionRow2.appendChild(
    makeSmallBtn("复制参数链接", async () => {
      const pVals = [];
      for (let i = 0; i < handle.paramsSpec.length; i++) pVals.push(Number(values[i].toFixed(3)));
      const fxVals = Array.from(handle.getPostFxValues().subarray(0, 5)).map((v) => Number(v.toFixed(3)));
      const url = new URL(window.location.href);
      url.searchParams.set("tab", activeTab);
      url.searchParams.set("p", pVals.join(","));
      url.searchParams.set("fx", fxVals.join(","));
      window.history.replaceState(null, "", url.toString());
      try {
        await navigator.clipboard.writeText(url.toString());
        presetStatus.textContent = "已复制分享链接到剪贴板";
      } catch (_e) {
        presetStatus.textContent = "已写入浏览器地址栏";
      }
      presetStatus.style.color = "#86efac";
    })
  );
  actionRow2.appendChild(
    makeSmallBtn("导出 JSON", () => {
      const blob = new Blob([handle.exportPresetJson(activeTab)], { type: "application/json" });
      const u = URL.createObjectURL(blob);
      const a = document.createElement("a");
      a.href = u;
      a.download = `lagopus-preset-${activeTab}.json`;
      a.click();
      setTimeout(() => URL.revokeObjectURL(u), 2000);
      presetStatus.textContent = "已导出预设 JSON";
      presetStatus.style.color = "#7dd3fc";
    })
  );
  panel.appendChild(actionRow2);
  panel.appendChild(presetStatus);

  // Post-FX & Temporal Feedback Section
  const fxVals = handle.getPostFxValues();
  const fxBox = document.createElement("div");
  Object.assign(fxBox.style, {
    marginTop: "8px",
    paddingTop: "8px",
    borderTop: "1px solid rgba(255,255,255,0.12)",
  });
  const fxTitle = document.createElement("div");
  Object.assign(fxTitle.style, { fontSize: "11px", fontWeight: "600", color: "#c4b5fd", marginBottom: "6px" });
  fxTitle.textContent = "后期与尾迹 · Feedback & Post-FX";
  fxBox.appendChild(fxTitle);

  fxBox.appendChild(makeSliderRow("尾迹反馈", 0.0, 0.94, 0.02, fxVals[0], (v) => handle.setPostFx(0, v)).row);
  fxBox.appendChild(makeSliderRow("镜头色差", 0.0, 2.2, 0.05, fxVals[2], (v) => handle.setPostFx(2, v)).row);
  fxBox.appendChild(makeSliderRow("胶片颗粒", 0.0, 0.12, 0.005, fxVals[1], (v) => handle.setPostFx(1, v)).row);
  fxBox.appendChild(makeSliderRow("暗角", 0.0, 1.0, 0.02, fxVals[3], (v) => handle.setPostFx(3, v)).row);

  const palRow = document.createElement("div");
  Object.assign(palRow.style, { display: "flex", alignItems: "center", justifyContent: "space-between", marginTop: "4px" });
  const palLabel = document.createElement("span");
  palLabel.style.fontSize = "11px";
  palLabel.style.color = "#cbd5e1";
  palLabel.textContent = "配色方案";
  const palSelect = document.createElement("select");
  Object.assign(palSelect.style, {
    background: "rgba(15, 23, 42, 0.9)",
    color: "#e2e8f0",
    border: "1px solid rgba(255,255,255,0.2)",
    borderRadius: "5px",
    padding: "2px 6px",
    fontSize: "11px",
  });
  [
    ["0", "原色 (Original)"],
    ["1", "赛博日落 (Sunset)"],
    ["2", "深海荧光 (Abyss)"],
    ["3", "金色穹顶 (Cathedral)"],
    ["4", "棱镜虹彩 (Prism)"],
  ].forEach(([val, txt]) => {
    const opt = document.createElement("option");
    opt.value = val;
    opt.textContent = txt;
    if (Math.round(fxVals[4]) === Number(val)) opt.selected = true;
    palSelect.appendChild(opt);
  });
  palSelect.onchange = () => handle.setPostFx(4, parseFloat(palSelect.value));
  palRow.appendChild(palLabel);
  palRow.appendChild(palSelect);
  fxBox.appendChild(palRow);
  panel.appendChild(fxBox);

  // Camera Spline Autopilot Section
  const camBox = document.createElement("div");
  Object.assign(camBox.style, {
    marginTop: "8px",
    paddingTop: "8px",
    borderTop: "1px solid rgba(255,255,255,0.12)",
  });
  const camRow = document.createElement("div");
  Object.assign(camRow.style, { display: "flex", gap: "5px" });
  const autoBtn = makeSmallBtn(isAutopilotEnabled() ? "停止运镜" : "自动运镜", () => {
    const on = setAutopilotEnabled(!isAutopilotEnabled());
    autoBtn.textContent = on ? "停止运镜" : "自动运镜";
    autoBtn.style.background = on ? "rgba(56, 189, 248, 0.28)" : "rgba(255,255,255,0.07)";
  });
  if (isAutopilotEnabled()) autoBtn.style.background = "rgba(56, 189, 248, 0.28)";
  const bmBtn = makeSmallBtn(`+ 机位 (${getCameraBookmarkCount()})`, () => {
    const n = captureCameraBookmark();
    bmBtn.textContent = `+ 机位 (${n})`;
  });
  const clrBmBtn = makeSmallBtn("清空", () => {
    clearCameraBookmarks();
    bmBtn.textContent = "+ 机位 (0)";
    autoBtn.textContent = "自动运镜";
    autoBtn.style.background = "rgba(255,255,255,0.07)";
  });
  camRow.appendChild(autoBtn);
  camRow.appendChild(bmBtn);
  camRow.appendChild(clrBmBtn);
  camBox.appendChild(camRow);
  panel.appendChild(camBox);

  // Mesh Drag-and-Drop Section
  if (handle.hasMesh) {
    const meshBox = document.createElement("div");
    Object.assign(meshBox.style, {
      marginTop: "8px",
      padding: "7px 8px",
      borderRadius: "8px",
      border: "1px dashed rgba(244, 114, 182, 0.55)",
      background: "rgba(236, 72, 153, 0.08)",
      fontSize: "11px",
      color: "#fbcfe8",
    });
    const meshStatus = document.createElement("div");
    meshStatus.style.marginBottom = "5px";
    meshStatus.textContent = `模型: ${handle.getMeshName() || "default"}`;
    meshBox.appendChild(meshStatus);

    const fileInput = document.createElement("input");
    fileInput.type = "file";
    fileInput.accept = ".glb,.gltf,.obj,.stl,.ply";
    fileInput.style.display = "none";
    fileInput.onchange = async () => {
      const f = fileInput.files && fileInput.files[0];
      if (!f) return;
      try {
        const labelText = await handle.replaceMeshFromFile(f);
        meshStatus.textContent = `模型: ${labelText}`;
      } catch (err) {
        meshStatus.textContent = `导入失败: ${err.message}`;
      }
    };
    const pickBtn = makeSmallBtn("导入 / 拖拽 .glb .gltf .obj .stl .ply", () => fileInput.click());
    pickBtn.style.width = "100%";
    meshBox.appendChild(fileInput);
    meshBox.appendChild(pickBtn);
    panel.appendChild(meshBox);

    ensureGlobalMeshDropListener((meshLabel, errMsg) => {
      if (errMsg) meshStatus.textContent = `导入失败: ${errMsg}`;
      else if (meshLabel) meshStatus.textContent = `模型: ${meshLabel}`;
    });
  }

  // Video Recording & PNG Snapshot Section
  const recBox = document.createElement("div");
  Object.assign(recBox.style, {
    marginTop: "8px",
    paddingTop: "8px",
    borderTop: "1px solid rgba(255, 255, 255, 0.12)",
  });
  const fmt = pickSupportedVideoFormat();
  const recStatus = document.createElement("div");
  Object.assign(recStatus.style, { fontSize: "11px", color: "#94a3b8", marginBottom: "5px" });
  const formatTime = (sec) =>
    `${String(Math.floor(sec / 60)).padStart(2, "0")}:${String(sec % 60).padStart(2, "0")}`;
  recStatus.textContent = fmt ? `视频导出 · ${fmt.label} · 60fps` : "浏览器不支持 MediaRecorder";
  recBox.appendChild(recStatus);

  const recRow = document.createElement("div");
  Object.assign(recRow.style, { display: "flex", gap: "5px" });
  const recBtn = makeSmallBtn(isRecording() ? "停止并下载" : "开始录制", () => {
    if (isRecording()) {
      stopCanvasRecording();
      recBtn.textContent = "开始录制";
      recBtn.style.background = "rgba(255,255,255,0.07)";
      recBtn.style.borderColor = "rgba(255,255,255,0.18)";
    } else {
      try {
        startCanvasRecording({
          fps: 60,
          bitrateMbps: 16,
          prefix: `lagopus-${activeTab}`,
          onTick: (sec) => {
            recStatus.textContent = `● 录制中 ${formatTime(sec)} · 16Mbps`;
            recStatus.style.color = "#fda4af";
          },
          onStop: (filename, bytes) => {
            const mb = (bytes / (1024 * 1024)).toFixed(2);
            recStatus.textContent = `已保存 ${filename} (${mb} MB)`;
            recStatus.style.color = "#86efac";
            recBtn.textContent = "开始录制";
            recBtn.style.background = "rgba(255,255,255,0.07)";
            recBtn.style.borderColor = "rgba(255,255,255,0.18)";
          },
        });
        recBtn.textContent = "停止并下载";
        recBtn.style.background = "rgba(225, 29, 72, 0.35)";
        recBtn.style.borderColor = "rgba(251, 113, 133, 0.85)";
      } catch (err) {
        recStatus.textContent = `录制失败: ${err.message}`;
        recStatus.style.color = "#fca5a5";
      }
    }
  });
  if (isRecording()) {
    recBtn.style.background = "rgba(225, 29, 72, 0.35)";
    recBtn.style.borderColor = "rgba(251, 113, 133, 0.85)";
  }
  const snapBtn = makeSmallBtn("截图 PNG", () => {
    captureCanvasPng(`lagopus-${activeTab}`);
    recStatus.textContent = "已导出 PNG 截图";
    recStatus.style.color = "#7dd3fc";
  });
  recRow.appendChild(recBtn);
  recRow.appendChild(snapBtn);
  recBox.appendChild(recRow);
  panel.appendChild(recBox);
}
