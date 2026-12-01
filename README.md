# Shell-Based Fur (Unity URP)

基于 **Unity Universal Render Pipeline (URP)** 实现的 **Shell-Based 毛发渲染方案**，同时支持**静态网格（Static Mesh）**与**蒙皮骨骼动画网格（Skinned Mesh）**，并内置了基于屏幕占比与 Overdraw 预算的**动态层数均衡器（`FurLayerBalancer`）**。

---

## 核心特性

- **双渲染路径支持**
  - **静态网格 (`StaticShellBasedFur`)**：通过 `Graphics.DrawMeshInstancedProcedural` 配合 `Aperture/InstancingShellBasedFur` Shader 一次性提交多层 Shell 实例渲染。
  - **蒙皮网格 (`SkinnedShellBasedFur`)**：直接开启 `SkinnedMeshRenderer` 的 `GraphicsBuffer.Target.Raw` 权限，在 GPU 侧直接读取蒙皮计算后的顶点缓冲（`VertexBuffer`）、索引缓冲（`IndexBuffer`）、UV 与顶点色缓冲，通过 `Graphics.DrawProcedural` + `SV_VertexID` 过程化渲染动态毛发，避免 CPU 回读或重复蒙皮开销。
- **动态 Overdraw 均衡 (`FurLayerBalancer`)**
  - 根据相机视锥、物体包围盒尺寸与距离计算屏幕相对高度，结合毛发长度与质量档位（`FurQuality`）估算每帧期望层数。
  - 在 `RenderPipelineManager.beginFrameRendering` 阶段统计每个相机下所有毛发对象的总预估 Overdraw，当超出 `MaxOverdraw` 预算时自动按比例动态缩减各物体渲染层数，兼顾近景细节与多毛发同屏性能。
- **移动端数据格式兼容 (`Procedural.hlsl`)**
  - 支持读取 16-bit 半精度压缩的 UV 数据（`f16tof32` 解包）与 8-bit 归一化的顶点色数据，适配移动平台顶点属性压缩。
- **URP 光照与毛发着色 (`FurLighting.hlsl`)**
  - 集成主光源阴影（Cascade / Screen Space / Soft Shadows）、多光源（逐顶点 / 逐像素）、球谐间接光（`SampleSH`）、镜面高光、菲涅尔边缘光（Rim Light）、背光透射（Back Light）、层级环境光遮蔽（AO）及 URP 雾效。
  - 支持利用顶点色 `RGB` 通道控制毛发倒伏/生长方向偏移，`Alpha` 通道控制局部毛发长度遮罩。

---

## 环境要求

| 依赖项 | 版本 / 要求 |
| :--- | :--- |
| **Unity** | `2021.3.6f1c1`（或兼容的 2021.3 LTS 版本） |
| **Render Pipeline** | Universal RP (`com.unity.render-pipelines.universal` `12.1.7`) |
| **Shader Model** | `4.5` (`#pragma target 4.5`) |
| **图形 API 能力** | `SystemInfo.supportsInstancing`、`SystemInfo.supportsComputeShaders`；蒙皮毛发额外需要 `SystemInfo.maxComputeBufferInputsVertex >= 3` 且支持 `GraphicsBuffer.Target.Raw` |

---

## 目录结构

```text
Assets/
├── Spawner.cs                                  # 示例场景定时生成 Prefab 脚本
└── Fur/
    ├── Shell-Based Fur.pdf                     # 技术原理参考文档
    ├── Runtime/                                # 运行时控制逻辑 (Assembly: Aperture.Fur.Runtime)
    │   ├── StaticShellBasedFur.cs              # 静态网格 Shell 毛发组件
    │   ├── SkinnedShellBasedFur.cs             # 蒙皮网格 Shell 毛发组件
    │   ├── FurLayerBalancer.cs                 # 全局毛发层数与 Overdraw 均衡器
    │   ├── IQuantifiableOverdraw.cs            # 可量化 Overdraw 接口与期望层数计算
    │   ├── FurQuality.cs                       # 毛发质量等级枚举 (VeryLow ~ Ultra)
    │   ├── ShaderProperties.cs                 # Shader 属性 ID 缓存
    │   └── FurOverdrawTest.cs                  # 运行时动态调整 MaxOverdraw 的测试组件
    ├── Shaders/                                # 着色器实现 (Assembly: Aperture.Fur.Shader)
    │   ├── InstancingShellBasedFur.shader      # 静态网格实例化毛发 Shader
    │   ├── ProceduralShellBasedFur.shader      # 蒙皮网格过程化拉取顶点 Shader
    │   └── Includes/
    │       ├── FurLighting.hlsl                # URP 毛发光照模型实现
    │       └── Procedural.hlsl                 # ByteAddressBuffer 顶点数据解包工具
    ├── Scenes/
    │   ├── ShellBasedFur.unity                 # Shell-Based Fur 主演示场景
    │   └── FinBasedFur.unity                   # 对比/扩展场景
    └── Resources/                              # 示例模型 (Cat, Fish, Ball, Cube)、材质、贴图与动画
```

---

## 快速上手

1. 使用 **Unity 2021.3.6f1c1** 打开本项目。
2. 打开示例场景 [ShellBasedFur.unity](Assets/Fur/Scenes/ShellBasedFur.unity)。
3. 点击 **Play** 运行场景：
   - 场景中的 `Spawner` 会依次实例化带毛发的测试对象（`Ball`、`Cube`、`Cat`、`Fish`）。
   - 可通过挂载了 `FurOverdrawTest` 的对象实时调整 `maxOverdraw` 参数，观察 `FurLayerBalancer` 对场景中各物体毛发层数的动态平衡效果。

---

## 使用指南

### 1. 为静态物体添加毛发
1. 确保目标 GameObject 拥有 `MeshFilter` 和 `MeshRenderer` 组件。
2. 创建使用 **`Aperture/InstancingShellBasedFur`** Shader 的材质，并配置基础贴图与毛发纹理。
3. 挂载 **`StaticShellBasedFur`** 组件，并将上述材质赋值给 `m_Material`。

### 2. 为蒙皮动画角色添加毛发
1. 确保目标 GameObject 拥有 `SkinnedMeshRenderer` 组件。
2. 创建使用 **`Aperture/ProceduralShellBasedFur`** Shader 的材质。
3. 挂载 **`SkinnedShellBasedFur`** 组件，并将材质赋值给 `m_Material`。

> [!NOTE]
> 在真机运行时，如果某些生命周期操作（如动态切换 Mesh 或特定平台图形上下文重建）导致从 `SkinnedMeshRenderer` 获取的 `VertexBuffer` 失效并出现毛发消失，可在对应时机调用 `SkinnedShellBasedFur.ReleaseVertexBuffer()` 触发重新获取。（编辑器模式下已自动每帧释放并重新绑定以方便调试材质与 Shader。）

### 3. 全局性能与质量控制
在业务初始化或画质设置中调用 `FurLayerBalancer` 静态接口：

```csharp
using Aperture.Fur.Runtime;

// 设置毛发质量档位 (VeryLow, Low, Medium, High, Ultra)
FurLayerBalancer.SetFurQuality(FurQuality.High);

// 设置单相机下所有毛发物体的总 Overdraw 预算（以 1.0 代表铺满一整个屏幕像素的绘制量）
FurLayerBalancer.SetMaxOverdraw(5.0f);
```

---

## 材质参数说明

`Aperture/InstancingShellBasedFur` 与 `Aperture/ProceduralShellBasedFur` 共用以下核心材质属性：

| 属性 | 显示名称 | 说明 |
| :--- | :--- | :--- |
| `_BaseMap` / `_BaseColor` | Base Color / Color | 毛发基础反照率贴图与颜色叠加 |
| `_SpecularColor` | Specular Color | 高光与背光透射颜色 |
| `_Smoothness` | Smoothness | 光滑度（控制高光指数范围） |
| `_FurPatternMap` | Fur Pattern | 毛发噪点/分布灰度图（`R` 通道决定毛发密度与裁剪阈值） |
| `_FurPatterScale` | Fur Pattern Scale | 毛发纹理 UV 平铺缩放倍数 |
| `_FurLength` | Fur Length | 毛发在模型空间下的最大生长长度 |
| `_Thickness` | Fur Thickness | 毛发随层数向发梢收细的衰减指数（`pow(layer, _Thickness)`） |
| `_BaseMove` | Fur Orientation | 配合顶点色 `RGB` 控制的毛发弯曲/倒伏方向偏移量 |
| `_Occlusion` | Occlusion | 毛发根部到底部的层级环境光遮蔽强度 |
| `_Cull` / `_ZWrite` | CullMode / ZWrite | 面剔除模式与深度写入开关 |

---

## 技术原理简述

1. **Shell Extrusion（壳层挤出）**：
   对于第 `i` 层（归一化层索引 $t = \frac{i + 1}{\text{LayerCount} + 1}$），顶点沿混合了顶点色方向偏移的法线向外挤出：
   $$\text{dir} = \text{normalize}(\text{normalOS} + \text{color.rgb} \cdot \text{\_BaseMove.xyz} \cdot t)$$
   $$\text{offset} = \text{dir} \cdot t \cdot \text{\_FurLength} \cdot \max(\text{color.a}, 0.01)$$
2. **Alpha 裁剪与渐细**：
   片元着色器采样 `_FurPatternMap.r` 并与当前层阈值 `pow(t, _Thickness)` 做差值饱和（`saturate(fur - threshold)`），越靠近发梢越细，形成自然的毛绒边缘。
3. **动态 Overdraw 量化**：
   每个组件实现 `IQuantifiableOverdraw`，依据物体包围盒最大边长、相机距离与 `FOV` 计算屏幕占比 `relativeHeight`，再结合像素高度与质量系数得出期望层数；`FurLayerBalancer` 在每帧渲染前汇总所有可见毛发的 `screenOccupancy * expectedLayerCount`，当总和超过 `s_MaxOverdraw` 时按 `s_MaxOverdraw / currentOverdraw` 等比缩放各物体实际绘制的层数。
