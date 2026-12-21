# Lagopus Optics Calcit API 参考手册

本文档面向在 **Calcit** 中编写 WebGPU 多 Pass 光学粒子 Demo 或在外部独立仓库中复用 `lagopus` 光学框架的开发者。

---

## 1. 快速上手（5 分钟搭建独立光学画廊）

```cirru
ns my-art.main $ :require
  lagopus.optics :refer $ param-spec optical-demo mesh-demo
  lagopus.app :refer $ gallery-config mount-optics-gallery! reload-optics-gallery!
  my-art.$meta :refer $ calcit-dirname

; 外部仓库请通过自身 calcit-dirname 读取本地 WGSL（lagopus.config/inline-shader 仅用于 lagopus 内置着色器）
def wgsl-my-prism $ include-text (str calcit-dirname |/shaders/my-prism.wgsl)
def wgsl-my-crystal $ include-text (str calcit-dirname |/shaders/my-crystal.wgsl)

def my-demos $ []
  optical-demo :my-prism |我的棱镜 wgsl-my-prism 40000 $ []
    param-spec :ior |折射率 1.52 1.05 2.2 0.02
    param-spec :dispersion |色散 1.35 0.0 2.8 0.05
    param-spec :speed |流速 1.0 0.0 2.5 0.05
  mesh-demo :my-crystal |我的晶雕 wgsl-my-crystal 36000 140.0 $ []
    param-spec :ior |折射率 1.54 1.05 2.2 0.02
    param-spec :roughness |磨砂度 0.15 0.0 1.0 0.02

defn main! ()
  mount-optics-gallery! $ gallery-config my-demos :my-prism

defn reload! ()
  reload-optics-gallery!
```

上述代码自动提供：
* WebGPU 设备初始化、5 阶段混合管线、5 级游戏引擎物理 HDR 光晕与 4 级粒子 Mipmap
* Gamepad 手柄 + 鼠标点击/拖拽交互（已移除触摸屏摇杆覆盖层与 `remote-control`）
* 左上角 Canvas 渲染悬浮菜单（`DEMOS` / `PARAMS` / `FX & REC`）+ URL `?tab=` 路由同步
* 实时参数滑块与后处理光晕/配色调节（含重置参数 / 重置粒子 / 预设 JSON 导出）
* `.glb` / `.gltf` / `.obj` / `.stl` / `.ply` 模型导入与拖拽热替换（`mesh-demo` 自动启用）
* 60fps MP4/WebM 浏览器实时录制、原生 4K60 WebCodecs 离线成片与 PNG 截图

---

## 2. `lagopus.optics` 公共 API

### 2.1 名义类型（Nominal Structs）

| 类型 | 字段 | 说明 |
| --- | --- | --- |
| `ParamSpec` | `:key Tag`, `:label String`, `:default Number`, `:min Number`, `:max Number`, `:step Number` | 声明一个可实时调节的浮点参数，自动绑定至 Uniform 槽位并生成 WGSL 读取函数 `p_<key>()` |
| `OpticalDemoSpec` | `:id Tag`, `:title String`, `:group Tag`, `:shader String`, `:particle-count Number`, `:has-mesh? Bool`, `:mesh-scale Number`, `:params (List ParamSpec)` | 单个光学/粒子 Demo 的完整声明 |
| `HudTabItem` | `:id Tag`, `:label String`, `:group Tag` | HUD 导航栏按钮描述 |

### 2.2 声明式构造函数

* **`(param-spec key label default-val min-val max-val step-val) -> ParamSpec`**  
  构造参数定义。在 WGSL 中只需写 `#import optics::params`，即可直接调用 `p_<key>()`（例如 `:key :wave_amp` 对应 `p_wave_amp()`），最多支持 32 个浮点参数。
* **`(optical-demo id title shader particle-count params) -> OpticalDemoSpec`**  
  构造纯粒子 + 解析/SDF 光学 Demo（`:group :optics`, `:has-mesh? false`）。
* **`(mesh-demo id title shader particle-count mesh-scale params) -> OpticalDemoSpec`**  
  构造支持 Mesh 双面厚度 G-Buffer 与表面 CDF 粒子采样的 Demo（`:group :mesh-optics`, `:has-mesh? true`），默认加载程序化 `TorusKnot` 雕塑并自动开启文件拖拽替换。
* **`(demo-spec id title group shader particle-count has-mesh? mesh-scale params) -> OpticalDemoSpec`**  
  完整参数构造函数，供自定义分组或扩展场景使用。
* **`(hud-tab id label group) -> HudTabItem`**  
  构造 HUD 标签项（`:group` 可为 `:optics`、`:mesh-optics` 或 `:classic`）。
* **`(find-demo demos tab) -> (Option OpticalDemoSpec)`**  
  在 `OpticalDemoSpec` 列表中按 `:id` 查找匹配项。

### 2.3 Shader 注入与运行时控制

* **`(build-params-wgsl params) -> String`**  
  纯函数，根据 `(List ParamSpec)` 生成 `struct DemoParams { data: array<vec4f, 8> }` 声明与具名 `fn p_<key>() -> f32` 包装函数。
* **`(inject-optics-snippets code params) -> String`**  
  依次展开 `#import optics::params`、`#import optics::frame`、`#import optics::math`、`#import optics::sdf`、`#import optics::mesh` 及原有 `#import lagopus::*`。
* **`(create-optical-demo! spec) -> JsObject`**  
  根据 `OpticalDemoSpec` 编译全部 WebGPU Pipeline 与持久化 Buffer，返回兼容 `lagopus` 渲染树的节点对象。
* **`(start-animation!)` / `(stop-animation!)`**  
  启停 `requestAnimationFrame` 连续渲染循环。
* **`(dispose-all-scenes!)`**  
  确定性销毁所有活跃光学场景的 GPU Buffer 与离屏纹理（建议在 `reload!` 中调用防止 HMR 显存泄漏）。
* **`(read-url-tab! fallback valid-tabs) -> Tag`**  
  从当前 URL `?tab=` 读取并校验初始标签。
* **`(sync-showcase-hud! tabs active-tab active-obj on-select)`**  
  同步左下角导航 HUD、右上角实时参数滑块、Mesh 导入区与 60fps 录屏控件。

---

## 3. `lagopus.app` 公共 API

* **`GalleryConfig`** (`defstruct GalleryConfig (:demos (List OpticalDemoSpec)) (:default-tab Tag)`)
* **`(gallery-config demos default-tab) -> GalleryConfig`**  
  构造独立光学画廊配置。
* **`(mount-optics-gallery! config)`** *(async)*  
  一键初始化整个应用（WebGPU Device、Camera、Gamepad、Mouse/Touch、HUD、URL 路由与动画循环）。
* **`(reload-optics-gallery!)`**  
  热重载回调：清理缓存、销毁旧显存资源并重建当前场景。

---

## 4. `lagopus.dsl` — 声明式 WGSL 算子组合器

无需手写 200+ 行 `.wgsl` 样板，直接在 Calcit 中组合空间扭曲、粒子力场、光学介质与配色方案，自动生成完整的多入口 WGSL：

```cirru
ns my-art.dsl-demo $ :require
  lagopus.dsl :refer $ recipe dsl-demo

def my-kaleido-demo
  dsl-demo :my-kaleido |算子万花筒 40000 $ recipe
    , :kaleido-fold        ; 空间扭曲: :none | :helix-twist | :kaleido-fold | :mobius-4d
    , :apollonian-attract  ; 粒子力场: :swirl-vortex | :chladni-wave | :apollonian-attract
    , :dual-refract        ; 光学介质: :dual-refract | :passthrough
    , :prism-fire          ; 粒子配色: :spectral | :abyss | :prism-fire
```

* **`(recipe warp field optics palette) -> ShaderRecipe`**
* **`(compose-optical-wgsl recipe) -> String`**（纯函数，编译出完整的 `init_main` / `compute_main` / `particle_vert` / `particle_frag` / `optics_vert` / `optics_frag` WGSL）
* **`(dsl-demo id title particle-count recipe) -> OpticalDemoSpec`**

---

## 5. WGSL 入口点与 `#import` 约定

每个光学 Demo 的 `.wgsl` 源码只需包含以下 5 个入口函数：

```wgsl
#import optics::frame   // FrameUniforms, project_point(), compute_camera_ray(), world_to_uv()
#import optics::params  // 自动注入 DemoParams 与 fn p_<key>() -> f32
#import optics::math    // hash, ign_dither, hsl_to_rgb, fresnel_schlick, step_dielectric, mie_phase, aces_tonemap, swirl_field
#import optics::sdf     // sd_sphere, sd_octahedron, intersect_sphere, intersect_mirror_cavity, apollonian_aura
#import optics::mesh    // (仅 mesh-demo 需要) sample_mesh_surface(), shade_refractive_mesh()

@compute @workgroup_size(64) fn init_main(@builtin(global_invocation_id) gid: vec3u) { ... }
@compute @workgroup_size(64) fn compute_main(@builtin(global_invocation_id) gid: vec3u) { ... }
@vertex   fn particle_vert(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> ... { ... }
@fragment fn particle_frag(...) -> @location(0) vec4f { ... }
@vertex   fn optics_vert(@builtin(vertex_index) vid: u32) -> ... { ... }
@fragment fn optics_frag(...) -> @location(0) vec4f { ... }
```
