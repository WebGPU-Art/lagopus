# Lagopus Optics 架构与设计文档

> 基于 **Calcit + WebGPU WGSL** 演进的多 Pass 光学粒子艺术渲染框架。  
> 在完整保留原有 `lagopus` 声明式几何树、14 个经典 Demo 与 Gamepad/Touch 相机控制的前提下，扩展出面向**折射、多重反射、丁达尔体积光、高维分形与海量 GPU 粒子**的混合渲染管线。

---

## 1. 设计目标与核心演进

传统单 Pass 光栅化（`lagopus` 原生 `object`）中，每个物体直接绘制到 Canvas，物体之间无法读取彼此的画面，导致无法实现跨物体的折射、镜面反射与体积光束；而纯全屏 Raymarching（如 `soluble`）在粒子数量上万时会遇到 `O(Pixels × Bounces × N)` 的性能瓶颈。

`lagopus.optics` 采用 **Hybrid Multi-Pass（Compute 粒子 + HDR 离屏光栅化 + 全屏解析/SDF 光学追踪）** 混合架构：

| 维度 | 原有 Lagopus (`lagopus.alias`) | 演进后的 Lagopus Optics (`lagopus.optics`) |
| --- | --- | --- |
| **渲染模型** | 单 Pass 直出画布 | 3-Pass 混合管线（Compute → HDR 粒子 → 光学合成） |
| **粒子规模** | CPU 顶点生成（千级） | GPU Ping-Pong Storage Buffer（3 万 ~ 10 万+） |
| **光学交互** | 物体互相不可见 | 光学 Pass 可读取离屏 HDR 场景与实时粒子状态 |
| **Buffer 管理** | 每帧重建 Uniform/BindGroup | 持久化 Buffer + `queue.writeBuffer` 零每帧分配 |
| **相机与手柄** | `@triadica/lagopus` 圆锥透视 + Gamepad | **完全共享**同一套相机原子状态与手柄控制模块 |
| **Shader 复用** | `#import lagopus::*` | 新增 `#import optics::frame / math / sdf` 模块库 |

---

## 2. 渲染管线与 BindGroup 契约

每一帧在 `lagopus` 共享的 `GPUCommandEncoder` 中依次执行三个 Pass，最后由原有的 `comp-tabs` 3D 按钮叠加渲染在顶层：

```
┌────────────────────────────────────────────────────────────────────┐
│ Pass 1: Compute Sim (compute_main)                                 │
│   @group(0): FrameUniforms + DemoParams                            │
│   @group(1): particles_in (read) -> particles_out (read_write)     │
├────────────────────────────────────────────────────────────────────┤
│ Pass 2: Offscreen HDR Particle Raster (particle_vert / frag)       │
│   Output: rgba16float 离屏 HDR 纹理 (additive blend)                │
│   @group(0): FrameUniforms + DemoParams                            │
│   @group(1): particles_in (read-only storage)                      │
├────────────────────────────────────────────────────────────────────┤
│ Pass 3: Optics Composite (optics_vert / frag)                      │
│   Output: Swapchain Canvas (清除背景与深度)                         │
│   @group(0): FrameUniforms + DemoParams                            │
│   @group(1): particles_in (read-only storage)                      │
│   @group(2): scene_sampler + scene_tex (Pass 2 产出的 HDR 纹理)     │
└────────────────────────────────────────────────────────────────────┘
                                  │
                                  ▼
                原有 Lagopus 树 (comp-tabs 等) loadOp="load" 叠加绘制
```

### 2.1 统一 BindGroup 规范（无槽位冲突）

单份 `.wgsl` 文件即可同时包含 3 个阶段的入口函数，无需任何 `mockedBindGroups`：

* `@group(0) @binding(0)`：`var<uniform> frame: FrameUniforms;`（由 `#import optics::frame` 自动注入，96 bytes std140 对齐）
* `@group(0) @binding(1)`：`var<uniform> params: DemoParams;`（4 × `vec4f` = 16 个自定义浮点参数）
* `@group(1) @binding(0)`：`var<storage, read> particles_in: array<Particle>;`
* `@group(1) @binding(1)`：`var<storage, read_write> particles_out: array<Particle>;`（仅 Compute Pass 绑定）
* `@group(2) @binding(0)`：`var scene_sampler: sampler;`（仅 Optics Pass 绑定）
* `@group(2) @binding(1)`：`var scene_tex: texture_2d<f32>;`（仅 Optics Pass 绑定）

> **WGSL 编写注意**：在 `if` / `for` 等非均匀控制流（如命中水面、命中晶体或多次反弹循环内）采样 `scene_tex` 时，必须使用 `textureSampleLevel(scene_tex, scene_sampler, uv, 0.0)`，避免触发 `textureSample must only be called from uniform control flow` 编译错误。

---

## 3. 圆锥透视相机精确对齐数学

Lagopus 使用独特的圆锥透视投影（`cone_back_scale`）。为了让 **Pass 2 光栅化的海量粒子**与 **Pass 3 光线步进/解析追踪的光学表面**在 3D 空间像素级精确重合，[optics-frame.wgsl](../shaders/optics-frame.wgsl) 实现了严格互逆的两个函数：

* `project_point(p: vec3f) -> ProjectedPoint`：将世界坐标投影到 NDC；
* `compute_camera_ray(ndc: vec2f) -> CameraRay`：由屏幕 NDC 反推等效针孔光线：
  * 虚拟光心：`origin = camera_position - cone_back_scale * look_distance * forward`
  * 光线方向：`dir = normalize((ndc.x / k) * rightward + (ndc.y * viewport_ratio / k) * upward + look_distance * forward)`，其中 `k = 0.002 * scale * (cone_back_scale + 1.0)`。

这样无论使用鼠标拖拽、触控还是 Gamepad 手柄旋转/缩放/平移，粒子与光学镜面、折射晶体、体积光束始终严丝合缝。

---

## 4. Calcit API 与模块结构

### 4.1 文件布局

* `calcit.cirru`
  * `lagopus.optics`：光学框架核心 API（WGSL 片段注入、场景创建、动画循环、URL `?tab=` 路由与 HUD 同步）
  * `lagopus.comp.optics-demos`：内置特征光学 Demo 组件
  * `lagopus.comp.container`：统一场景树（同时挂载新光学 Demo 与原有 14 个经典 Demo）
* `optics-host.mjs`：极薄的纯 ESM WebGPU 多 Pass 执行宿主（无 TypeScript 编译步骤）
* `shaders/optics-frame.wgsl`：帧 Uniform、透视投影与相机光线
* `shaders/optics-math.wgsl`：噪声、蓝噪声抖动、旋转、HSL、Fresnel、色散折射/全反射、Mie 散射、ACES 色调映射
* `shaders/optics-sdf.wgsl`：基础 SDF、球/平面/多面体镜面求交、4D Apollonian 折叠场

### 4.2 在 Calcit 中定义一个新光学 Demo

```cirru
ns my-art.demo $ :require
  lagopus.config :refer $ inline-shader
  lagopus.optics :refer $ create-optical-scene!

def wgsl-my-scene $ inline-shader |my-scene

defn comp-my-scene ()
  create-optical-scene!
    , |my-scene        ; label
    , wgsl-my-scene    ; 含 compute_main / particle_vert / particle_frag / optics_vert / optics_frag
    , 40000            ; GPU 粒子数量
    , |cyclone         ; 初始分布模式 ("water" | "cyclone" | "tyndall" | "chamber")
    [] 1.0 1.35 1.0 8.0 ; 传入 params.v0 的参数列表（最多 16 个浮点数）
```

---

## 5. 后续演进方向

关于零样板接入新 Demo（`DemoSpec` 注册表 + GPU `init_main` + 实时调参面板）、跨仓库 Caps 模块可移植性，以及 **glTF 2.0 (`.glb`) / `.obj` / `.stl` / `.ply` 导入与双面厚度 G-Buffer 水晶折射 / 表面粒子撒点**的完整施工方案，请参阅：

* **[Lagopus Framework v2：可扩展 Demo 框架与 Mesh 光学融合施工蓝图](./framework-v2-blueprint.md)**

