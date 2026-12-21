# Lagopus Framework v2：可扩展 Demo 框架与 Mesh 光学融合施工蓝图

> **定位**：本文档是后续迭代的直接施工规范（Engineering Blueprint）。目标是在**纯 Calcit + WebGPU WGSL** 技术栈下，让 `lagopus`既能零样板接入任意新光学/粒子 Demo（本仓库或外部独立仓库），又能将导入的 **glTF 2.0 (`.glb`) / `.obj` / `.stl` / `.ply` 网格**转化为色散折射水晶、多面体镜面、丁达尔遮挡体与 GPU 粒子发射表面。

---

## 1. 核心工程约束与关键改进点（相比 v0.1 原型）

在对下游消费者仓库（如 `lutra-crafts`、`lagopus-workflow`）及现有 v0.1 原型审视后，必须在框架化阶段解决以下 **5 个工程关键点**：

1. **跨仓库 Caps 模块可移植性（消除相对路径 `.mjs` 陷阱）**
   * **问题**：下游仓库通过 `deps.cirru` 引入 `|WebGPU-Art/lagopus` 时，源码下载到 `.calcit/modules/lagopus/`，但编译产物统一输出到消费者自己的 `js-out/`。若 `lagopus.optics` 引用了相对路径 `|../optics-host.mjs`，消费者在构建时会找不到该文件。
   * **方案**：核心 WebGPU 引擎已完全迁入纯 Calcit `lagopus.core.*`（已移除 `@triadica/lagopus` 与 `@triadica/touch-control`）。外部仓库若复用 `optics-host.mjs` / `camera-rig.mjs` / `video-recorder.mjs`，需在消费者 `vite.config.mjs` 的 `resolve.alias` 中同时将宿主模块路径及 `./js-out/lagopus.core.*` 指向消费者自身的 `js-out/` 目录，以确保宿主与 Calcit 应用共享同一份 `lagopus.core.*` 模块实例。
2. **彻底解耦宿主与具体 Demo（GPU `init_main` 初始化）**
   * **问题**：v0.1 在 JS 侧按 `"water" | "cyclone" | "chamber"` 硬编码生成粒子初始 Buffer，外部仓库无法在不改框架的情况下发明新粒子拓扑。
   * **方案**：粒子初始化统一交由 WGSL 的 `@compute fn init_main(@builtin(global_invocation_id) gid: vec3u)` 在场景创建或点击 Reset 时在 GPU 上执行一次；同时保留可选的 CPU 自定义 `Float32Array` 注入接口作为兜底。
3. **复杂 Mesh 折射的“立体厚度感”（双面 Front/Back G-Buffer）**
   * **问题**：如果导入 glTF 模型只渲染正面法线，薄边缘与厚躯干折射偏移相同，看起来像扁平贴纸。
   * **方案**：Mesh G-Buffer 采用极轻量的**背面 + 正面双 Pass**，同时拿到入射法线 `N_front`、出射法线 `N_back` 与真实几何厚度 `thickness = max(0.0, depth_back - depth_front)`，从而支持**双界面折射、Beer-Lambert 体积色吸收、内部全反射（TIR）与厚度关联磨砂模糊**。
4. **HDR 场景 Mipmap 链支持（粗糙折射与散景）**
   * **问题**：目前 `scene_tex` 只有 `mip 0`，采样粒子折射时永远是锐利点，无法表现毛玻璃/磨砂水晶与景深感。
   * **方案**：Pass 2 结束后自动执行一次轻量 4 级下采样生成 `mip 0..3`（耗时 `< 0.1ms`），`optics_frag` 直接通过 `textureSampleLevel(scene_tex, scene_sampler, uv, roughness * 3.0)` 实现连续可调的磨砂水晶质感。
5. **显存生命周期与确定性销毁（`dispose!` 机制）**
   * **问题**：热重载（HMR `reload!`）或拖拽替换 `.glb` 文件时，旧的 `GPUBuffer` 和 `GPUTexture` 若仅靠 JS GC 回收会导致显存堆积。
   * **方案**：每个编译后的场景实例返回显式 `SceneRuntimeHandle`（含 `paint!`、`update-params!`、`reset-particles!`、`dispose!`），框架维护活跃句柄表，在切换淘汰、热重载或替换模型时立即调用 `.destroy()`。

---

## 2. 模块与命名空间规划

全部核心代码收敛在 `calcit.cirru` 与 `shaders/` 下，清晰切分为 **框架内核层** 与 **Demo 展示层**：

```
lagopus/
├── shaders/
│   ├── optics-frame.wgsl        # FrameUniforms + 圆锥透视正反投影
│   ├── optics-math.wgsl         # 噪声/抖动/色散/Dielectric TIR/Mie/ACES
│   ├── optics-sdf.wgsl          # SDF 原语/多面体镜面腔/分形折叠场
│   ├── optics-mesh-gbuffer.wgsl # 内置 glTF/OBJ 前后双面 G-Buffer 着色器
│   ├── optics-mipmap.wgsl       # 内置 HDR 场景纹理快速下采样着色器
│   └── demo-*.wgsl              # 本仓库自带的标杆光学 Demo 着色器
└── calcit.cirru
    ├── [框架内核层 — 供本仓库及外部仓库复用]
    │   ├── lagopus.webgpu       # 纯 Calcit WebGPU FFI 封装 (Buffer/Texture/Pipeline/Pass)
    │   ├── lagopus.schema       # DemoSpec / ParamSpec / MeshSource / PassConfig 名义类型
    │   ├── lagopus.optics       # 5-Stage Pass Graph 调度器、WGSL 片段注入与参数自动打包
    │   ├── lagopus.mesh         # Mesh 归一化、法线补全、面积 CDF 构建与拖拽热替换
    │   ├── lagopus.mesh.gltf    # 零依赖 glTF 2.0 (.glb / .gltf) 二进制与层级解析器
    │   ├── lagopus.mesh.obj     # 零依赖 .obj / .stl / .ply 解析器
    │   └── lagopus.hud          # 自动派生的场景导航栏 + 右侧实时参数滑块 + 文件拖拽区
    └── [本仓库应用展示层]
        ├── lagopus.comp.optics-demos # 标杆 Demo Spec 注册表
        ├── lagopus.comp.container    # 兼容新光学 Demo 与 14 个经典 Demo
        └── lagopus.main              # 本仓库网页入口
```

---

## 3. 声明式 `DemoSpec` 与自动参数系统设计

### 3.1 名义类型 Schema（严格通过 `calcit --check-only --all-defs`）

在 `lagopus.schema` 中使用 `defstruct` / `defenum` 封闭定义，杜绝 `Dynamic` 扩散：

```cirru
defstruct ParamSpec
  :key Tag
  :label String
  :default Number
  :min Number
  :max Number
  :step Number

defenum MeshSource
  :none
  :url String
  :procedural Tag          ; 如内置超环面结 :torus-knot / 十二面体 :dodecahedron
  :droppable String        ; 默认 URL，同时允许用户拖拽本地 .glb/.obj 覆盖

defstruct ParticleSpec
  :count Number
  :stride-floats Number    ; 默认 8 (pos: vec4f, vel: vec4f)，允许扩展到 12 或 16
  :has-init-pass? Bool     ; true 则首次运行调用 WGSL 的 init_main

defstruct DemoSpec
  :id Tag
  :title String
  :group Tag               ; :optics | :mesh-optics | :classic
  :animated? Bool
  :shader String           ; Demo 主 WGSL 源码
  :particles (Option ParticleSpec)
  :mesh MeshSource
  :mesh-scale Number       ; 归一化目标半径，默认 130.0
  :params (List ParamSpec) ; 最多 32 个浮点槽位 (8 × vec4f)
```

### 3.2 参数单一数据源（UI ↔ Uniform ↔ WGSL 零错位）

1. **固定 Uniform 布局**：统一约定 `@group(0) @binding(1)` 为 `struct DemoParams { data: array<vec4f, 8> };`（固定 128 字节）。
2. **WGSL 具名读取生成**：`inject-optics-snippets` 根据 `:params` 列表顺序（索引 `i` 对应 `data[i / 4][i % 4]`），在编译 Shader 前自动注入具名内联读取函数！
   * 例如声明了 `:key :ior`（第 0 项）和 `:key :dispersion`（第 1 项），自动在 Shader 顶部生成：
     ```wgsl
     struct DemoParams { data: array<vec4f, 8> };
     @group(0) @binding(1) var<uniform> params: DemoParams;
     fn p_ior() -> f32 { return params.data[0].x; }
     fn p_dispersion() -> f32 { return params.data[0].y; }
     ```
   * Demo WGSL 里直接写 `let ior = p_ior();`，彻底告别难读易错的 `params.v0.y`！
3. **实时滑块 HUD**：`lagopus.hud` 根据同一份 `:params` 自动渲染右侧可折叠毛玻璃调参面板 + `Reset Params` / `Reset Particles` 按钮；拖动滑块只调用 `device.queue.writeBuffer(paramsUniformBuffer, ...)`，**零 Pipeline 重编译、零卡顿**。

### 3.3 外部仓库接入契约

外部仓库只需两步即可启动独立作品集：

```cirru
ns my-gallery.main $ :require
  lagopus.app :refer $ mount-lagopus-app!
  my-gallery.demos :refer $ my-demos

defn main! ()
  mount-lagopus-app! $ {}
    :demos my-demos
    :default-tab :crystal-jellyfish
    :show-hud? true
```

---

## 4. 5 阶段可选混合渲染图（5-Stage Pass Graph）与 BindGroup 规范

框架根据 `DemoSpec` 中 `:particles` 与 `:mesh` 是否存在，自动裁剪并调度以下 5 个阶段：

```
[首次/重置] ──► Stage 0: Compute Init (init_main) / Mesh CDF 上传
                   │
[每帧循环]  ──► Stage 1: Compute Sim (compute_main)
                   │      可读取 @group(3) MeshTriangleCDF 在网格表面吸附/发射粒子
                   ▼
               Stage 2: Mesh Dual-Face G-Buffer Pass (仅当 :mesh != :none 时开启)
                   │      2A: Back-Face Pass  -> mesh_back_tex  (rgba16float: N_back.xyz,  r_back)
                   │      2B: Front-Face Pass -> mesh_front_tex (rgba16float: N_front.xyz, r_front)
                   │                          -> mesh_id_tex    (rgba8unorm:  mat_id, rough, fresnel, hit)
                   ▼
               Stage 3: Particle HDR Pass + 4-Level Mipchain
                   │      输出 -> scene_tex (rgba16float, mip 0..3)
                   ▼
               Stage 4: Optics Composite Pass (optics_vert / optics_frag)
                   │      融合折射/多次反射/丁达尔体积光/Mesh 双界面玻璃色散 -> Swapchain Canvas
                   ▼
               Stage 5: Lagopus Overlay Pass (3D Tabs / 空间交互拖拽点 comp-drag-point)
```

### 全局统一 BindGroup 槽位表（永不冲突）

| Group | Binding | 类型 | 内容说明 | 可见阶段 |
| --- | --- | --- | --- | --- |
| `@group(0)` | `0` | `uniform` | `FrameUniforms`（圆锥透视相机、时间、屏幕分辨率） | 全部阶段 |
| `@group(0)` | `1` | `uniform` | `DemoParams`（`array<vec4f, 8>`，自动生成 `p_<key>()`） | 全部阶段 |
| `@group(1)` | `0` | `read-only-storage` | `particles_in: array<Particle>` | Compute / Particle / Optics |
| `@group(1)` | `1` | `storage` | `particles_out: array<Particle>` | 仅 Compute (`init_main` / `compute_main`) |
| `@group(2)` | `0` | `sampler` | `scene_sampler`（线性三线性过滤，支持 Mipmap 采样） | Optics |
| `@group(2)` | `1` | `texture_2d<f32>` | `scene_tex`（含 4 级 Mipmap 的 HDR 粒子场景图） | Optics |
| `@group(2)` | `2` | `texture_2d<f32>` | `mesh_front_tex`（正面世界法线 `.xyz` + 线性深度 `.w`；无 Mesh 时绑定 1×1 空纹理） | Optics |
| `@group(2)` | `3` | `texture_2d<f32>` | `mesh_back_tex`（背面世界法线 `.xyz` + 线性深度 `.w`；无 Mesh 时绑定 1×1 空纹理） | Optics |
| `@group(2)` | `4` | `texture_2d<f32>` | `mesh_id_tex`（材质 ID、粗糙度、边缘因子、命中掩码） | Optics |
| `@group(3)` | `0` | `read-only-storage` | `mesh_triangles: array<MeshTri>`（含面积 CDF；无 Mesh 时绑定 1 元素占位 Buffer） | Compute / Optics |

> **工程技巧**：无 Mesh 的纯粒子/SDF Demo 自动绑定全局共享的 `1×1` 零值占位纹理和 `64-byte` 占位 Buffer，保证所有 Shader 共享完全一致的 PipelineLayout，无需动态拼接 Layout 分支。

---

## 5. Mesh 导入器规范（glTF 2.0 / OBJ / STL / PLY）

### 5.1 支持范围与边界（v2 第一版明确限定，避免过度工程）

* **glTF 2.0（重点支持 `.glb` 单文件二进制，兼顾嵌入式 `.gltf`）**：
  * **必做细节**：
    1. 校验 `.glb` 12 字节 Header（Magic `0x46546C67`、Version `2`），顺序解析 JSON Chunk（`0x4E4F534A`）与 BIN Chunk（`0x004E4942`）。
    2. **递归烘焙 Node 层级变换**：将 `node.matrix` 或 `translation / rotation (四元数) / scale` 累乘为世界矩阵，直接把顶点变换到模型根空间，法线乘以逆转置矩阵 `transpose(inverse(mat3(M)))` 并归一化。
    3. **严格遵守 `bufferView.byteStride`**：Blender 等工具导出的 `.glb` 经常使用交错顶点缓冲（`byteStride` 为 32 或 48 而非紧密排列的 12），读取 `Accessor` 时必须按 `byteOffset + i * actualStride` 步进！
    4. 支持 `indices` 的三种整数宽度：`UNSIGNED_BYTE (5121)`、`UNSIGNED_SHORT (5123)`、`UNSIGNED_INT (5125)`，统一转为 `Uint32Array`；若无 `indices` 则自动按三角形序列生成。
    5. **保留多材质光学标签**：提取每个 `Primitive` 的 `material` 索引（`0, 1, 2...`）以及 `pbrMetallicRoughness` 的 `roughnessFactor` / `metallicFactor`（或 `KHR_materials_transmission` 标记），打包进顶点属性，使同一个 glTF 的不同部件可以分别表现为**折射水晶、完美镜面或发光核心**！
  * **明确不做（v2 非目标）**：骨骼蒙皮动画（Skinning）、Draco/Meshopt WASM 压缩解码（导出时取消勾选压缩即可）、复杂 PBR 贴图材质系统（我们的目标是艺术光学材质而非写实贴图渲染）。
* **常见几何/点云格式补充**：
  * **`.obj`**：解析 `v`、`vn`、`vt`、`f`（支持三边形与多边形扇形三角化 `fan triangulation` 及负数相对索引）。
  * **`.stl`**：自动识别 ASCII / Binary STL（80 字节头 + `uint32` 面数 + 每面 50 字节）。
  * **`.ply`**：支持顶点点云或三角网格（非常适合从 Houdini / Python 导出奇异分形点云直接作为粒子吸引靶点）。

### 5.2 统一归一化与 GPU 数据结构（`LagopusMeshAsset`）

所有格式解析后统一经过 `normalize-mesh-asset` 管线处理：

1. **AABB 居中与尺度归一化**：计算包围盒 `[min, max]`，将中心移至 `(0, 0, 0)`，按最大半轴缩放到 `DemoSpec.mesh-scale`（默认 `130.0`），确保任何外部导入模型一进来就正好处于圆锥透视相机的最佳观赏视野。
2. **法线自动补全**：若源数据无 `NORMAL`，按顶点焊接阈值计算面积加权平滑法线（或支持可选 `:flat-shading? true` 保留宝石切面折痕感！）。
3. **产出两份 GPU Buffer**：
   * **光栅化 Vertex/Index Buffer**（供 Stage 2 双面 G-Buffer 使用）：每顶点 `8 × f32`（`pos: vec3f, mat_id: f32, normal: vec3f, roughness: f32`）。
   * **计算/光追 Storage Buffer `array<MeshTri>`**（供 Stage 1 粒子表面撒点 & 低面数精确镜面反射使用）：
     ```wgsl
     struct MeshTri {
       a: vec4f,          // xyz: 顶点 A, w: mat_id
       b: vec4f,          // xyz: 顶点 B, w: tri_area
       c: vec4f,          // xyz: 顶点 C, w: roughness
       normal_cdf: vec4f, // xyz: 面法线, w: 归一化累积面积前缀和 CDF in (0, 1]
     };
     ```
     * **性能保护**：若导入模型超过 `50,000` 个三角面，光栅化 Buffer 保留全精度，而 `MeshTri` Storage Buffer 自动按均匀步长下采样到 `32,768` 个代表性三角形构建 CDF，兼顾高模折射精度与粒子采样速度。

### 5.3 基于双面 G-Buffer 的任意复杂 Mesh 水晶折射标准函数

在 `shaders/optics-sdf.wgsl`（或新 `optics-mesh.wgsl`）中内置开箱即用的 `shade_refractive_mesh(...)`，Demo 作者只需一行调用即可把任意 glTF 模型渲染成带厚度吸收与全内反射的色散水晶：

1. 读取当前像素 `mesh_id_tex`；若 `hit > 0.5`：
2. 读取 `N_front, r_front = mesh_front_tex` 与 `N_back, r_back = mesh_back_tex`，计算真实穿行厚度 `thickness = max(4.0, (r_back - r_front) * frame.look_distance)`；
3. 对 R / G / B 三波长分别执行：
   * 第一次界面折射：`dir_in = refract(ray.dir, N_front, 1.0 / ior_rgb)`；
   * 内部推演至背面：`p_exit = p_entry + dir_in * thickness`；
   * 第二次界面折射（含 TIR 检测）：调用 `step_dielectric(dir_in, -N_back, ior_rgb)`；若触发全内反射则沿内部反射方向采样环境/分形光晕，否则沿出射方向投影 `world_to_uv(p_exit + dir_out * 180.0)`；
   * 按 `roughness * sqrt(thickness) * 0.15` 选择 `scene_tex` 的 Mip 层级采样背景海量粒子，并乘以 Beer-Lambert 吸收系数 `exp(-absorb_rgb * thickness)`！

### 5.4 基于 `MeshTri` CDF 的 GPU 表面粒子均匀采样函数

在 WGSL 中内置 16 步二分查找函数 `sample_mesh_surface(u_cdf: f32, u1: f32, u2: f32)`：
* 对 `mesh_triangles` 的 `normal_cdf.w` 二分查找定位目标三角形（10 万面仅需 17 次比较）；
* 用重心坐标公式 `su = sqrt(u1); p = (1 - su)*A + (su*(1 - u2))*B + (su*u2)*C` 均匀取点并返回表面点 + 法线；
* Demo 的 `compute_main` 可以让粒子**持续从 glTF 雕塑表面生长、沿表面切向旋度场（`cross(tri_normal, swirl_field(p))`）流淌、或受光束加热向上升腾消散**！

---

## 6. 分阶段开工路线图（Milestones & Status）

### Milestone 1：声明式 `DemoSpec`、5 阶段管线、GPU `init_main` 与实时调参面板
- [x] 在 `lagopus.optics` 定义封闭名义类型 `ParamSpec` / `OpticalDemoSpec` / `HudTabItem`，所有光学 Demo 收口至单一注册表 `lagopus.comp.optics-demos/optical-demos`。
- [x] 实现 `DemoRuntimeHandle` 显存 `dispose!` 生命周期管理与 4 级 HDR `scene_tex` Mipmap 自动生成 Pass（`shaders/optics-mipmap.wgsl`）。
- [x] 实现 `#import optics::params` 自动生成具名 WGSL `p_<key>()` 访问函数 + 右侧毛玻璃实时参数滑块 HUD（含重置参数 / 重置粒子 / 60fps 视频录制与 PNG 截图）。
- [x] 支持 WGSL `@compute fn init_main` GPU 端粒子自初始化，已有 4 个光学 Demo（`water-scatter`、`cyclone-sphere`、`tyndall-beams`、`prism-chamber`）全部迁移完成。
- [ ] *可选后续纯化*：外部仓库复用相对路径 ESM 宿主（`optics-host.mjs` / `camera-rig.mjs` / `video-recorder.mjs`）时，在 `vite.config.mjs` 的 `resolve.alias` 中将 `.calcit/modules/lagopus/js-out` 映射到消费者自身的 `js-out` 目录，确保共享同一份 `lagopus.core.*` 状态实例；后续可进一步将宿主迁入纯 Calcit。

### Milestone 2：零依赖 Mesh 加载器（`.glb` / `.gltf` / `.obj` / `.stl` / `.ply`）与单测
- [x] 实现零依赖解析器 `mesh-loader.mjs`：覆盖 `.glb`（`byteStride` 交错读取、Node 层级矩阵烘焙、多材质索引）、嵌入式 `.gltf`（base64）、`.obj`（n-gon 扇形三角化与负索引）、`.stl`（Binary/ASCII）与 `.ply`（ASCII/Binary LE）。
- [x] 实现统一归一化管线（AABB 居中缩放、平滑法线自动补全、`MeshTri` 面积前缀和 CDF 构建）、内置程序化 `TorusKnot` 与拖拽/选文件热替换。
- [x] 新增单元测试 `tests/mesh-loader.test.mjs`（6 组格式与边界测试全通过）。

### Milestone 3：双面厚度 G-Buffer 与两个 Mesh 光学/粒子标杆 Demo
- [x] 在 5 阶段管线中接入可选 Stage 2（Front/Back 双面 Mesh G-Buffer Pass：`shaders/optics-mesh-gbuffer.wgsl`）与 `@group(2)` / `@group(3)` 占位资源自动绑定。
- [x] 在 `shaders/optics-mesh.wgsl` 实现 `shade_refractive_mesh` 与 `sample_mesh_surface`。
- [x] 新增标杆 Demo 5 **「晶雕色散 (`:crystal-sculpture`)」** 与 Demo 6 **「雕塑星云流 (`:mesh-nebula`)」**，浏览器实机 0 报错验证通过。

### Milestone 4：跨仓库公共入口 `lagopus.app`
- [x] 新增 `lagopus.app` 命名空间，导出 `GalleryConfig`、`mount-optics-gallery!` 与 `reload-optics-gallery!`，外部仓库只需声明自己的 `OpticalDemoSpec` 列表并调用一行挂载函数即可获得全套 WebGPU 渲染、Gamepad 手柄、实时调参、拖拽 Mesh 与 60fps 录屏能力：
  ```cirru
  ns my-art.main $ :require
    lagopus.app :refer $ GalleryConfig mount-optics-gallery! reload-optics-gallery!
    my-art.demos :refer $ my-demos

  defn main! ()
    mount-optics-gallery! $ GalleryConfig :demos my-demos :default-tab :my-first-demo
  ```
- [ ] 待发布新版 `lagopus` 后在 `lagopus-workflow` 中做一次外部仓库端到端拉取验证。
