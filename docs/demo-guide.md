# Lagopus 光学粒子 Demo 清单与调试指南

## 1. 开发与预览命令

```bash
cd /Users/chenyong/repo/webgpu-art/lagopus

# 严格类型检查（全部 280+ 定义）
calcit --check-only --all-defs --summary-only

# 编译 Calcit 并启动 Vite 热更新预览
yarn dev

# 监听 Calcit 源码变化（另开终端）
yarn watch

# 生产构建
yarn build
```

访问页面时可通过左上角 Canvas 悬浮菜单（`DEMOS` 分栏，按 `M` 或手柄 `Start` 开关）、或直接通过 URL 参数 `?tab=<id>` 切换场景。

---

## 2. 光学粒子特征 Demo

| Tab ID | 名称 | 粒子数 | 核心光学与艺术机制 | Shader 文件 |
| --- | --- | --- | --- | --- |
| `water-scatter` | **散射水面** | 32,768 | 多层波动水面与水下粒子同源交互（触面反弹）、RGB 三通道色散折射、Fresnel 天空与粒子倒影、水面焦散光网 | [demo-water-scatter.wgsl](../shaders/demo-water-scatter.wgsl) |
| `cyclone-sphere` | **气旋球** | 48,000 | 内外双层气旋粒子（核心 4D 涡旋 + 外层高速拉伸气旋臂）、中心色散水晶球 + 3 颗环绕选择性镜面卫星（镜中显现 4D Apollonian 光晕） | [demo-cyclone-sphere.wgsl](../shaders/demo-cyclone-sphere.wgsl) |
| `tyndall-beams` | **丁达尔光束** | 40,000 | 克拉尼驻波微尘粒子（粒子实时感知光锥并触发 Mie 前向散射提亮）、3 束带程序化 Gobo 缝隙阴影的体积光锥 + 中心折射/遮挡八面体棱镜 | [demo-tyndall-beams.wgsl](../shaders/demo-tyndall-beams.wgsl) |
| `prism-chamber` | **折反万象腔** | 40,000 | **最高 10 次连续折射 + 全内反射（TIR）+ 镜面反弹**：外层 14 面镜面腔包裹内部 6 颗嵌套折射晶体与发光粒子轨，支持三波长独立色散追踪与深层反弹（`bounce >= 2`）解锁分形镜像世界 | [demo-prism-chamber.wgsl](../shaders/demo-prism-chamber.wgsl) |
| `crystal-sculpture` | **晶雕色散** | 36,000 | **双面厚度 G-Buffer 水晶折射**：支持默认程序化 `TorusKnot` 与拖拽/导入任意 `.glb`/`.gltf`/`.obj`/`.stl`/`.ply` 雕塑，呈现双界面三波长色散、Beer-Lambert 厚度色吸收、内部全反射与 4 级 HDR Mipmap 连续磨砂度调控 | [demo-crystal-sculpture.wgsl](../shaders/demo-crystal-sculpture.wgsl) |
| `mesh-nebula` | **雕塑星云流** | 48,000 | **GPU 表面面积 CDF 粒子撒点**：48,000 颗粒子通过 16 步二分查找均匀锚定在导入/程序化雕塑表面，沿切向旋度场流淌并周期性剥离成带 Mipmap 辉光的星云，支持拖拽模型实时重吸附 | [demo-mesh-nebula.wgsl](../shaders/demo-mesh-nebula.wgsl) |
| `dsl-kaleido-prism` | **算子万花筒** | 40,000 | **纯 Calcit DSL 零手写 WGSL 组合生成**：由 `lagopus.dsl/dsl-demo` 组合 `:kaleido-fold` + `:apollonian-attract` + `:dual-refract` + `:prism-fire` 实时编译生成 | `lagopus.dsl` (动态生成) |
| `ribbon-prism` | **立体光丝** | 49,152 (2048×24) | **3D 历史轨迹丝带 + `64³` 3D Radiance Volume 全向反射**：2,048 条连续 3D 发光丝带环绕中心晶体球，光线折射/反射直接采样 3D 辐射体素场，镜头背面粒子也可清晰映射 | [demo-ribbon-prism.wgsl](../shaders/demo-ribbon-prism.wgsl) |
| `lorenz-attractor` | **Lorenz 穿梭** | 49,152 (2048×24) | **GPU 实时 RK2 Lorenz 奇异吸引子双翼丝带 + 6 关键帧 Catmull-Rom 闭环多视角穿梭**：2,048 条连续 3D 丝带沿混沌流形演化，自动触发 12 秒慢节奏无缝多角度穿行轨迹，支持一键 WebCodecs 4K 离线成片 | [demo-lorenz-attractor.wgsl](../shaders/demo-lorenz-attractor.wgsl) |
| `fractal-zoom` | **无限 3D 分形** | 16,384 | **对数周期尺度重归一化真无限缩放 + 4 种 3D 分形族**：支持 Menger 晶雕圣殿（`3^n` 无缝无限缩放）、Apollonian 镜面球阵（`2^n` 无限球面反演）、Mandelbox 递归尖塔、Mandelbulb 八次球，配二次光学镜面反射、轨道陷阱多色相着色与鼠标滚轮 / `+`/`-` / 手柄 L2-R2 实时无限深潜 | [demo-fractal-zoom.wgsl](../shaders/demo-fractal-zoom.wgsl) |

---

## 3. 原有经典 Demo（全部保留）

`axis`、`mountains`、`city`、`cube`、`ribbon`、`necklace`、`sphere`、`plate`、`control`、`stitch`、`bubbles`、`triangles`、`image`、`kaleidoscope`。

> 切换到经典静态 Demo 时，光学动画循环会自动停止以节省 GPU 功耗；切回光学 Demo 时自动恢复 60fps 驱动。

---

## 4. 控制方式与 Canvas 悬浮菜单（支持鼠标、手柄与键盘）

页面采用全 **Canvas 渲染的悬浮菜单（`canvas-ui.mjs` / `#lagopus-ui-canvas`）**，无 DOM 按钮遮挡，画布录制时保持画面纯净：

* **菜单开关**：点击左上角 `[-] MENU` 胶囊、按键盘 `M`、或按手柄 **`Start` / `Select`** 键展开/收起；按 `Esc` 或手柄 **`B`** 键快速收起。
* **三个功能分栏**（鼠标点击顶部分栏、键盘 `[` / `]`、或手柄 **`L1` / `R1`** 切换）：
  1. **`DEMOS`**：10 个光学/Mesh/DSL/吸引子/无限分形 Demo + 14 个经典 3D Demo（支持滚轮或 `D-Pad Up/Down` 滚动切换，`A` / `Enter` 确认）。
  2. **`PARAMS`**：当前 Demo 的实时 Canvas 滑块（鼠标直接拖拽或 `D-Pad Left/Right` / 左摇杆微调），以及 `[ MUTATE PARAMS ]`、`[ RESET PARAMS ]`、`[ RESET PARTICLES ]`、`[ COPY SHARE URL ]`、`[ EXPORT PRESET JSON ]`、`[ IMPORT MESH ]`。
  3. **`FX & REC`**：游戏引擎级 5 级物理光晕控制（`BLOOM GLOW` 强度、`BLOOM THRESH` 高光阈值、`ANAMORPHIC` 宽银幕水平眩光）、`FEEDBACK`（尾迹反馈）、`LENS CA`、`FILM GRAIN`、`VIGNETTE`、`PALETTE` 配色切换、`[ START AUTOPILOT ]` / `[ + CAM BOOKMARK ]` 相机巡航，以及 `[ REC MP4 60FPS ]`、`[ OFFLINE 4K60 10S (WEBCODECS) ]` 与 `[ SNAPSHOT PNG ]`。
* **3D 相机漫游（原样保留）**：
  * **Gamepad 手柄**：左摇杆前后/偏航、右摇杆平移、方向键俯仰/滚转、L1/R1 加速、L2/R2 缩放（菜单收起时专注相机漫游，展开时可操作菜单）。
  * **触控 / 鼠标**：在悬浮菜单外拖拽直接操控 3D 视角与原有 3D 按钮。

---

## 5. 视频录制与压制导出

框架同时提供**浏览器直出录制**与 **Node.js + FFmpeg 高画质二次压制**两种方案：

### 5.1 浏览器直接录制与截图（推荐日常使用）
* **浏览器实时录制**：在 Canvas 菜单 `FX & REC` 中点击 `[ REC MP4 60FPS ]`（自动优选 MP4 H.264 / WebM VP9，16Mbps），点击 `[ SNAPSHOT PNG ]` 导出高清帧。
* **浏览器 WebCodecs 离线零掉帧 4K60 渲染**：在 `FX & REC` 中点击 `[ OFFLINE 4K60 10S (WEBCODECS) ]`，自动将 WebGPU 渲染管线临时切换至原生 **4K UHD (`3840×2160 @ 60fps`)**，每帧结合 `onSubmittedWorkDone()` GPU 同步栅栏与 `0.1ms` 高精度 EBML 时间基（`webm-muxer.mjs`）直接封装导出零掉帧 VP9 4K60 `.webm`（完成后自动恢复窗口分辨率）。
* 控制台 / 自动化脚本也可直接调用全局钩子 `window.__lagopusRecorder.start({ fps: 60, bitrateMbps: 20, prefix: "my-art" })`、`stop()` 与 `snapshot()`。

### 5.2 Node.js + FFmpeg 高画质压制（适合发布/转码/导出 GIF）
若浏览器导出为 `.webm`，或需要针对社交媒体压制成兼容性最佳的 `H.264 yuv420p + faststart` MP4 或高画质调色板 GIF，可直接使用内置脚本：

```bash
# 压制为高画质 H.264 MP4 (默认 60fps, CRF 16)
node scripts/encode-video.mjs ~/Downloads/lagopus-prism-chamber-*.webm

# 指定分辨率与码率质量，并同时导出高画质 2-Pass GIF
node scripts/encode-video.mjs ~/Downloads/lagopus-prism-chamber-*.webm out.mp4 --crf 15 --scale 1920:-2 --gif
```
