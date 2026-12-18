# Shell-Based Fur (Unity URP)

> **[点击查看在线交互式图文技术分享 (GitHub Pages) →](https://overflowu.github.io/Shell-Based-Fur/)**  
> 内含：**壳层挤出截面模拟器** · **ByteAddressBuffer 移动端位解包图解** · **FurLayerBalancer Overdraw 预算模拟器**

基于 **Unity Universal Render Pipeline (URP)** 实现的 **Shell-Based 毛发渲染方案**，同时支持**静态网格（Static Mesh）**与**蒙皮骨骼动画网格（Skinned Mesh）**，并内置了基于屏幕占比与 Overdraw 预算的**动态层数均衡器（`FurLayerBalancer`）**。

---

## 核心特性

- **双渲染路径支持**
  - **静态网格 (`StaticShellBasedFur`)**：通过 `Graphics.DrawMeshInstancedProcedural` 配合 `Aperture/InstancingShellBasedFur` Shader，单 SubMesh 仅需 **1 次 DrawCall** 即可提交全部壳层。
  - **蒙皮网格 (`SkinnedShellBasedFur`)**：开启 `SkinnedMeshRenderer` 的 `GraphicsBuffer.Target.Raw` 权限，在 GPU 侧直接复用蒙皮计算后的 `VertexBuffer`、`IndexBuffer`、UV 与顶点色缓冲，通过 `Graphics.DrawProcedural` + `SV_VertexID` 过程化渲染动态毛发，**零 CPU 回读、零重复蒙皮**。
- **动态 Overdraw 均衡与逐相机视锥剔除 (`FurLayerBalancer`)**
  - 在 `RenderPipelineManager.beginFrameRendering` 阶段复用 `Plane[6]` 数组执行零 GC 逐相机视锥剔除（`GeometryUtility.TestPlanesAABB` + `cullingMask`）。
  - 结合物体包围盒尺寸、相机距离、`FOV`、毛发世界长度与画质档位（`FurQuality`）估算期望层数（带可配置单物体最大层数上限 `s_MaxLayerCount`，默认 `64`），当单相机总预估 Overdraw 超出 `s_MaxOverdraw` 预算时自动按比例动态降层。
- **移动端顶点属性压缩兼容 (`Procedural.hlsl`)**
  - 支持读取 16-bit 半精度压缩 UV（`f16tof32` 位解包）与 8-bit 归一化顶点色，适配移动平台顶点压缩。
- **URP 轻量毛发光照 (`FurLighting.hlsl` & `ShellBasedFurPass.hlsl`)**
  - 静态与蒙皮 Shader 共享 `ShellBasedFurPass.hlsl` 渲染逻辑，集成主光源阴影（Cascade / Screen Space / Soft Shadows）、多光源（逐顶点 / 逐像素）、球谐间接光（`SampleSH`）、镜面高光、背光透射（Back Light）、菲涅尔边缘光（Rim Light）、层级环境光遮蔽（AO）与 URP 雾效。
  - 利用顶点色 `RGB` 通道控制毛发倒伏/梳理方向，`Alpha` 通道控制局部毛长遮罩。

---

## 整体架构与渲染时序

```mermaid
flowchart LR
    subgraph URP["URP RenderPipelineManager"]
        BF["beginFrameRendering"]
        BC["beginCameraRendering"]
    end

    subgraph Runtime["Aperture.Fur.Runtime (C#)"]
        BL["FurLayerBalancer\n视锥剔除 + Overdraw 均衡"]
        ST["StaticShellBasedFur\nDrawMeshInstancedProcedural"]
        SK["SkinnedShellBasedFur\nRaw GraphicsBuffer + DrawProcedural"]
    end

    subgraph Shader["Aperture.Fur.Shader (GPU)"]
        PASS["ShellBasedFurPass.hlsl\n(静态 / 蒙皮共享挤出与片元)"]
        PROC["Procedural.hlsl\nByteAddressBuffer 解包"]
        LIT["FurLighting.hlsl\nURP 轻量毛发光照"]
    end

    BF --> BL
    BF --> SK
    BC --> ST
    BC --> SK
    BL -.均衡层数.-> ST
    BL -.均衡层数.-> SK
    ST --> PASS
    SK --> PROC --> PASS
    PASS --> LIT
```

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
├── docs/
│   └── index.html                              # 交互式图文技术分享页 (GitHub Pages)
└── Assets/
    ├── Spawner.cs                              # 示例场景定时生成 Prefab 脚本
    └── Fur/
        ├── Shell-Based Fur.pdf                 # 技术原理参考文档
        ├── Runtime/                            # 运行时控制逻辑 (Assembly: Aperture.Fur.Runtime)
        │   ├── StaticShellBasedFur.cs          # 静态网格 Shell 毛发组件
        │   ├── SkinnedShellBasedFur.cs         # 蒙皮网格 Shell 毛发组件
        │   ├── FurLayerBalancer.cs             # 全局视锥剔除与 Overdraw 层数均衡器
        │   ├── IQuantifiableOverdraw.cs        # 可量化 Overdraw 接口与期望层数计算
        │   ├── FurQuality.cs                   # 毛发质量等级枚举 (VeryLow ~ Ultra)
        │   ├── ShaderProperties.cs             # Shader 属性 ID 缓存
        │   └── FurOverdrawTest.cs              # 运行时动态调整 MaxOverdraw 的测试组件
        ├── Shaders/                            # 着色器实现 (Assembly: Aperture.Fur.Shader)
        │   ├── InstancingShellBasedFur.shader  # 静态网格实例化毛发 Shader
        │   ├── ProceduralShellBasedFur.shader  # 蒙皮网格过程化拉取顶点 Shader
        │   └── Includes/
        │       ├── ShellBasedFurPass.hlsl      # 静态/蒙皮共享 ForwardLit 挤出与着色逻辑
        │       ├── FurLighting.hlsl            # URP 毛发光照模型实现
        │       └── Procedural.hlsl             # ByteAddressBuffer 顶点数据解包工具
        ├── Scenes/
        │   ├── ShellBasedFur.unity             # Shell-Based Fur 主演示场景
        │   └── FinBasedFur.unity               # 对比/扩展场景
        └── Resources/                          # 示例模型 (Cat, Fish, Ball, Cube)、材质、贴图与动画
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
> 在真机运行时，如果动态切换 Mesh 或图形上下文重建导致从 `SkinnedMeshRenderer` 获取的 `VertexBuffer` 失效，可在对应时机调用 `SkinnedShellBasedFur.ReleaseVertexBuffer()` 触发重新获取。（编辑器模式下已自动每帧释放并重新绑定以方便调试材质与 Shader。）

### 3. 全局性能与质量控制
在业务初始化或画质设置中调用 `FurLayerBalancer` 静态接口：

```csharp
using Aperture.Fur.Runtime;

// 设置毛发质量档位 (VeryLow, Low, Medium, High, Ultra)
FurLayerBalancer.SetFurQuality(FurQuality.High);

// 设置单相机下所有毛发物体的总 Overdraw 预算（1.0 代表铺满一整个屏幕像素的绘制量）
FurLayerBalancer.SetMaxOverdraw(5.0f);

// 设置单个毛发物体允许的最大壳层数上限（默认 64）
FurLayerBalancer.SetMaxLayerCount(64);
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
   对于第 $i$ 层（归一化层索引 $t = \dfrac{i + 1}{\text{LayerCount} + 1}$），顶点沿混合了顶点色方向偏移的法线向外挤出：
   $$\mathbf{d} = \text{normalize}(\mathbf{N}_{OS} + \mathbf{C}_{rgb} \cdot \text{\_BaseMove}_{xyz} \cdot t)$$
   $$\text{offset} = \mathbf{d} \cdot t \cdot \text{\_FurLength} \cdot \max(C_a, 0.01)$$
2. **Alpha 裁剪与渐细**：
   片元着色器采样 `_FurPatternMap.r` 并与当前层阈值 $\text{pow}(t, \text{\_Thickness})$ 做差值饱和（`saturate(fur - threshold)`），越靠近发梢越细，形成自然的毛绒边缘。
3. **动态 Overdraw 量化与均衡**：
   每个组件实现 `IQuantifiableOverdraw`，依据包围盒最大边长、相机距离与 `FOV` 计算屏幕占比 `relativeHeight`，再结合世界毛发长度、屏幕像素高度与质量系数得出期望层数（并受 `s_MaxLayerCount` 限制）；`FurLayerBalancer` 汇总单相机内所有视锥可见毛发的 `screenOccupancy * expectedLayerCount`，当总和超过 `s_MaxOverdraw` 时按 `s_MaxOverdraw / currentOverdraw` 等比缩放各物体实际绘制层数。
