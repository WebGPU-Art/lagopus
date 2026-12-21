# Lagopus 文档索引

本目录维护 `lagopus` 向 **Calcit + WebGPU 光学与粒子艺术渲染框架** 演进的架构说明、Demo 手册与下一阶段施工蓝图。

## 文档列表

1. **[Calcit 公共 API 参考手册 (`calcit-api.md`)](./calcit-api.md)**  
   `lagopus.optics` 与 `lagopus.app` 的完整名义类型、声明式构造函数（`param-spec`、`optical-demo`、`mesh-demo`、`mount-optics-gallery!`）与 WGSL `#import optics::*` 入口约定。

2. **[光学混合管线现行架构 (`optics-architecture.md`)](./optics-architecture.md)**  
   当前已落地的 v0.1 混合渲染架构：Compute 粒子 + `rgba16float` HDR 离屏光栅化 + 全屏光学合成的 3-Pass 管线、无冲突 BindGroup 契约、圆锥透视相机精确互逆光线公式，以及 `#import optics::*` WGSL 基础库说明。

2. **[Demo 清单与运行指南 (`demo-guide.md`)](./demo-guide.md)**  
   本地类型检查、开发热重载与构建命令，已实现的 4 个光学粒子特征 Demo（散射水面、气旋球、丁达尔光束、折反万象腔）及原有 14 个经典 Demo 的索引与手柄控制说明。

3. **[下一代可扩展框架与 Mesh 导入施工蓝图 (`framework-v2-blueprint.md`)](./framework-v2-blueprint.md)**  
   面向后续开工的详细工程设计方案：
   * 跨仓库 Caps 模块可移植性（纯 Calcit WebGPU FFI 消除相对路径 JS 依赖）
   * 单一数据源 `DemoSpec` 注册表、GPU `init_main` 自初始化与实时调参面板自动派生
   * 5 阶段可选 Pass Graph、HDR Mipmap 粗糙折射链与显存 `dispose!` 生命周期管理
   * 零重型依赖的 glTF 2.0（`.glb`）与 `.obj` / `.stl` / `.ply` 解析规范（含 `byteStride`、节点矩阵烘焙、多材质光学标签）
   * 双面厚度 G-Buffer（前后表面双次折射 + Beer-Lambert 吸收 + 全内反射）与三角形面积 CDF 粒子撒点算法
   * 分里程碑（M1 ~ M4）施工清单与验收标准
