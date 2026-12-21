// Lagopus Optics v2 — 5-Stage Multi-Pass WebGPU Engine, Live Params HUD & Mesh Hot-Swap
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

let animRafId = null;
let animRunning = false;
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

// ============================================================================
// Shared Built-in Mipmap & Mesh G-Buffer Pipelines (cached per GPUDevice)
// ============================================================================
let cachedSharedDevice = null;
let sharedMipPipeline = null;
let sharedMipLayout = null;
let sharedMipSampler = null;
let sharedMeshFrontPipeline = null;
let sharedMeshBackPipeline = null;
let sharedMeshUniformLayout = null;
let sharedDummyTex = null;
let sharedDummyTriBuf = null;

function ensureSharedResources(device, mipShaderCode, meshGbufferShaderCode) {
  if (cachedSharedDevice === device && sharedMipPipeline && sharedMeshFrontPipeline) {
    return;
  }
  cachedSharedDevice = device;

  // 1x1 dummy zero texture & 64-byte dummy triangle buffer for non-mesh demos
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
    depthStencil: {
      format: "depth24plus",
      depthWriteEnabled: true,
      depthCompare: "greater",
    },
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
    depthStencil: {
      format: "depth24plus",
      depthWriteEnabled: true,
      depthCompare: "less",
    },
  });
}

// ============================================================================
// 5-Stage Optical Scene Factory (Declarative Spec -> Lagopus Render Object)
// ============================================================================
export function createOpticalSceneV2(options) {
  const {
    label = "optics-scene",
    shader,
    mipShader,
    meshGbufferShader,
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

  ensureSharedResources(device, mipShader, meshGbufferShader);

  const presentationFormat = window.navigator.gpu.getPreferredCanvasFormat();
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
  for (let i = 0; i < Math.min(paramsSpec.length, 32); i++) {
    paramsArray[i] = paramsSpec[i].default;
  }
  const paramsUniformBuffer = device.createBuffer({
    label: `${label}@params-uniform`,
    size: paramsArray.byteLength,
    usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
  });
  device.queue.writeBuffer(paramsUniformBuffer, 0, paramsArray);

  // Ping-Pong Particle Storage Buffers (8 floats = 32 bytes per particle; initialized on GPU by init_main!)
  const particleByteLength = Math.max(1, particleCount) * 32;
  const particleBuffers = [0, 1].map((idx) =>
    device.createBuffer({
      label: `${label}@particles-${idx}`,
      size: particleByteLength,
      usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST,
    })
  );

  // Mesh GPU Buffers (hot-swappable via drag & drop!)
  let meshVertexBuf = null;
  let meshIndexBuf = null;
  let meshIndexCount = 0;
  let meshTriBuf = null;
  let activeMeshName = hasMesh ? meshPreset : null;
  let meshTriBindGroup = null;

  // BindGroup Layouts (strictly following v2 Blueprint 4-Group Contract)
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

  const opticsPipeline = device.createRenderPipeline({
    label: `${label}@optics-pipeline`,
    layout: device.createPipelineLayout({
      bindGroupLayouts: [uniformLayout, readParticleLayout, sceneTexLayout, meshTriLayout],
    }),
    vertex: { module: shaderModule, entryPoint: "optics_vert" },
    fragment: {
      module: shaderModule,
      entryPoint: "optics_frag",
      targets: [{ format: presentationFormat }],
    },
    primitive: { topology: "triangle-list" },
    depthStencil: {
      depthWriteEnabled: false,
      depthCompare: "always",
      format: "depth24plus-stencil8",
    },
  });

  // Dynamic offscreen textures (auto-recreated on resize, destroyed cleanly on dispose!)
  let sceneTex = null;
  let sceneMipViews = [];
  let mipBindGroups = [];
  let meshFrontTex = null;
  let meshBackTex = null;
  let meshIdTex = null;
  let meshDepthTex = null;
  let sceneTexBindGroup = null;
  let texW = 0;
  let texH = 0;

  function destroyOffscreenTextures() {
    if (sceneTex) { sceneTex.destroy(); sceneTex = null; }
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
    getMeshName: () => activeMeshName,
    setParam: (slotIdx, val) => {
      if (disposed || slotIdx < 0 || slotIdx >= 32) return;
      paramsArray[slotIdx] = val;
      device.queue.writeBuffer(paramsUniformBuffer, slotIdx * 4, paramsArray.subarray(slotIdx, slotIdx + 1));
    },
    resetParams: () => {
      if (disposed) return;
      for (let i = 0; i < Math.min(paramsSpec.length, 32); i++) {
        paramsArray[i] = paramsSpec[i].default;
      }
      device.queue.writeBuffer(paramsUniformBuffer, 0, paramsArray);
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
      const now = performance.now();
      const timeSec = (now - startMs) * 0.001;
      const dtSec = Math.min(Math.max((now - lastMs) * 0.001, 0.001), 0.05);
      lastMs = now;

      const dpr = window.devicePixelRatio || 1;
      const canvasW = Math.max(16, Math.floor(window.innerWidth * dpr));
      const canvasH = Math.max(16, Math.floor(window.innerHeight * dpr));
      ensureOffscreenTextures(canvasW, canvasH);

      // Update FrameUniforms from shared Lagopus / Gamepad camera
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

      const workgroups = Math.ceil(particleCount / 64);

      // STAGE 0 (One-shot / Reset): GPU Particle Self-Initialization (init_main)
      if (needsParticleInit) {
        const initPass = commandEncoder.beginComputePass({ label: `${label}@init` });
        initPass.setPipeline(initPipeline);
        initPass.setBindGroup(0, uniformBindGroup);
        initPass.setBindGroup(1, computeParticleBindGroups[0]);
        initPass.setBindGroup(2, emptyGroup2BindGroup);
        initPass.setBindGroup(3, meshTriBindGroup);
        initPass.dispatchWorkgroups(workgroups);
        // Mirror initialized buffer into slot 0 as well so ping=0 reads valid particles
        initPass.setBindGroup(1, computeParticleBindGroups[1]);
        initPass.dispatchWorkgroups(workgroups);
        initPass.end();
        needsParticleInit = false;
      }

      const ping = stepIndex % 2;

      // STAGE 1: Compute Particle Simulation
      const computePass = commandEncoder.beginComputePass({ label: `${label}@compute` });
      computePass.setPipeline(computePipeline);
      computePass.setBindGroup(0, uniformBindGroup);
      computePass.setBindGroup(1, computeParticleBindGroups[ping]);
      computePass.setBindGroup(2, emptyGroup2BindGroup);
      computePass.setBindGroup(3, meshTriBindGroup);
      computePass.dispatchWorkgroups(workgroups);
      computePass.end();

      // STAGE 2 (Optional): Dual-Face Mesh G-Buffer (Back-Face + Front-Face)
      if (hasMesh && meshVertexBuf && meshIndexBuf && meshIndexCount > 0) {
        // 2A: Back Faces (farthest depth -> thickness)
        const backPass = commandEncoder.beginRenderPass({
          label: `${label}@mesh-back`,
          colorAttachments: [
            {
              view: meshBackTex.createView(),
              clearValue: { r: 0, g: 0, b: 0, a: 0 },
              loadOp: "clear",
              storeOp: "store",
            },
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

        // 2B: Front Faces (nearest depth + normal + material/roughness)
        const frontPass = commandEncoder.beginRenderPass({
          label: `${label}@mesh-front`,
          colorAttachments: [
            {
              view: meshFrontTex.createView(),
              clearValue: { r: 0, g: 0, b: 0, a: 0 },
              loadOp: "clear",
              storeOp: "store",
            },
            {
              view: meshIdTex.createView(),
              clearValue: { r: 0, g: 0, b: 0, a: 0 },
              loadOp: "clear",
              storeOp: "store",
            },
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

      // STAGE 3: Offscreen HDR Particle Rendering + 4-Level Mipchain Generation
      const particlePass = commandEncoder.beginRenderPass({
        label: `${label}@particles-hdr`,
        colorAttachments: [
          {
            view: sceneMipViews[0],
            clearValue: { r: 0, g: 0, b: 0, a: 0 },
            loadOp: "clear",
            storeOp: "store",
          },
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
            {
              view: sceneMipViews[m + 1],
              clearValue: { r: 0, g: 0, b: 0, a: 0 },
              loadOp: "clear",
              storeOp: "store",
            },
          ],
        });
        mipPass.setPipeline(sharedMipPipeline);
        mipPass.setBindGroup(0, mipBindGroups[m]);
        mipPass.draw(3, 1, 0, 0);
        mipPass.end();
      }

      // STAGE 4: Fullscreen Optics Composite -> Canvas
      const targetView = atomBloomEnabled.deref()
        ? atomCanvasTexture.deref().createView()
        : context.getCurrentTexture().createView();
      const depthTexture = atomDepthTexture.deref();

      const opticsPass = commandEncoder.beginRenderPass({
        label: `${label}@optics-composite`,
        colorAttachments: [
          {
            view: targetView,
            clearValue: { r: 0.01, g: 0.015, b: 0.03, a: 1.0 },
            loadOp: "clear",
            storeOp: "store",
          },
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
      opticsPass.setPipeline(opticsPipeline);
      opticsPass.setBindGroup(0, uniformBindGroup);
      opticsPass.setBindGroup(1, readParticleBindGroups[ping]);
      opticsPass.setBindGroup(2, sceneTexBindGroup);
      opticsPass.setBindGroup(3, meshTriBindGroup);
      opticsPass.draw(3, 1, 0, 0);
      opticsPass.end();

      atomBufferNeedClear.reset(false);
      stepIndex += 1;
    },
  };
}

// ============================================================================
// Auto-Derived Bottom Demo Switcher + Right-Side Live Params & Mesh Drop HUD
// ============================================================================
let activeDropHandle = null;
let dropBound = false;

function ensureGlobalMeshDropListener(onMeshUpdated) {
  if (dropBound) return;
  dropBound = true;
  window.addEventListener("dragover", (e) => {
    if (activeDropHandle && activeDropHandle.hasMesh) {
      e.preventDefault();
    }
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
      maxWidth: "min(820px, calc(100vw - 24px))",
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
    const isOptics = item.group === "optics" || isMesh;
    Object.assign(btn.style, {
      cursor: "pointer",
      border: isActive
        ? "1px solid rgba(125, 211, 252, 0.95)"
        : isMesh
          ? "1px solid rgba(244, 114, 182, 0.55)"
          : isOptics
            ? "1px solid rgba(94, 234, 212, 0.45)"
            : "1px solid rgba(255, 255, 255, 0.14)",
      borderRadius: "6px",
      padding: "4px 9px",
      fontSize: "12px",
      fontWeight: isOptics ? "600" : "400",
      color: isActive ? "#0b1120" : isMesh ? "#fbcfe8" : isOptics ? "#99f6e4" : "#cbd5e1",
      background: isActive
        ? "#7dd3fc"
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
        window.history.replaceState(null, "", url.toString());
      } catch (_e) {}
      onSelect(item.id);
    };
    navRoot.appendChild(btn);
  }

  // 2) Right-Side Live Parameter Sliders & Mesh Dropzone Panel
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
      width: "236px",
      padding: "12px 14px",
      borderRadius: "12px",
      background: "rgba(10, 14, 28, 0.76)",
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

  const header = document.createElement("div");
  Object.assign(header.style, {
    display: "flex",
    justifyContent: "space-between",
    alignItems: "center",
    marginBottom: "10px",
    fontWeight: "600",
    fontSize: "12px",
    color: "#7dd3fc",
  });
  header.textContent = `参数调控 · ${handle.label}`;
  panel.appendChild(header);

  const values = handle.getParamValues();
  const sliderRefs = [];

  handle.paramsSpec.forEach((spec, idx) => {
    const row = document.createElement("div");
    row.style.marginBottom = "8px";

    const labelRow = document.createElement("div");
    Object.assign(labelRow.style, {
      display: "flex",
      justifyContent: "space-between",
      marginBottom: "3px",
      fontSize: "11px",
      color: "#cbd5e1",
    });
    const nameEl = document.createElement("span");
    nameEl.textContent = spec.label;
    const valEl = document.createElement("span");
    valEl.style.fontFamily = "ui-monospace, monospace";
    valEl.style.color = "#99f6e4";
    valEl.textContent = Number(values[idx]).toFixed(2);
    labelRow.appendChild(nameEl);
    labelRow.appendChild(valEl);

    const input = document.createElement("input");
    input.type = "range";
    input.min = String(spec.min);
    input.max = String(spec.max);
    input.step = String(spec.step || 0.01);
    input.value = String(values[idx]);
    Object.assign(input.style, {
      width: "100%",
      accentColor: "#38bdf8",
      cursor: "pointer",
    });
    input.oninput = () => {
      const v = parseFloat(input.value);
      valEl.textContent = v.toFixed(2);
      handle.setParam(idx, v);
    };

    sliderRefs.push({ input, valEl, spec });
    row.appendChild(labelRow);
    row.appendChild(input);
    panel.appendChild(row);
  });

  // Action buttons: Reset Params + Reset Particles
  const btnRow = document.createElement("div");
  Object.assign(btnRow.style, { display: "flex", gap: "6px", marginTop: "8px" });

  const makeSmallBtn = (txt, fn) => {
    const b = document.createElement("button");
    b.textContent = txt;
    Object.assign(b.style, {
      flex: "1",
      cursor: "pointer",
      padding: "5px 6px",
      borderRadius: "6px",
      border: "1px solid rgba(255,255,255,0.18)",
      background: "rgba(255,255,255,0.07)",
      color: "#e2e8f0",
      fontSize: "11px",
    });
    b.onclick = fn;
    return b;
  };

  btnRow.appendChild(
    makeSmallBtn("重置参数", () => {
      handle.resetParams();
      sliderRefs.forEach(({ input, valEl, spec }) => {
        input.value = String(spec.default);
        valEl.textContent = Number(spec.default).toFixed(2);
      });
    })
  );
  btnRow.appendChild(
    makeSmallBtn("重置粒子", () => {
      handle.resetParticles();
    })
  );
  panel.appendChild(btnRow);

  // Mesh Drag-and-Drop / File Picker section for Mesh-Optics Demos
  if (handle.hasMesh) {
    const meshBox = document.createElement("div");
    Object.assign(meshBox.style, {
      marginTop: "10px",
      padding: "8px",
      borderRadius: "8px",
      border: "1px dashed rgba(244, 114, 182, 0.55)",
      background: "rgba(236, 72, 153, 0.08)",
      fontSize: "11px",
      color: "#fbcfe8",
    });

    const meshStatus = document.createElement("div");
    meshStatus.style.marginBottom = "6px";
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
    marginTop: "10px",
    paddingTop: "10px",
    borderTop: "1px solid rgba(255, 255, 255, 0.12)",
  });

  const fmt = pickSupportedVideoFormat();
  const recStatus = document.createElement("div");
  Object.assign(recStatus.style, {
    fontSize: "11px",
    color: "#94a3b8",
    marginBottom: "6px",
    display: "flex",
    justifyContent: "space-between",
  });
  const formatTime = (sec) => {
    const m = String(Math.floor(sec / 60)).padStart(2, "0");
    const s = String(sec % 60).padStart(2, "0");
    return `${m}:${s}`;
  };
  recStatus.textContent = fmt ? `视频导出 · ${fmt.label} · 60fps` : "浏览器不支持 MediaRecorder";
  recBox.appendChild(recStatus);

  const recRow = document.createElement("div");
  Object.assign(recRow.style, { display: "flex", gap: "6px" });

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
