# GAME_CORE_DECISION.md — 唯一正式游戏核心决策

> 文档版本：v1.1
> 生成日期：2026-12-13
> 状态：**决策已定；Windows 编译/测试已实测通过（2026-12-13）**
> 适用范围：本决策为项目唯一正式核心的最高约束，优先于此前"路线 A / 双实现"表述

---

## 1. 决策（唯一正式游戏核心）

**唯一正式游戏核心 = Swift SharedCore（单一实现）**

- 核心逻辑只写 **一份**，语言为 **Swift**，平台无关（不依赖 UIKit / SpriteKit / SwiftUI / 任何 Apple 框架）。
- Windows 端与 iPad 端**复用同一份 Swift 源码**，不再各写一套引擎。
- **不存在** Python 版 SharedCore 作为第二引擎；Python 若保留，仅作离线工具/数据分析，不参与游戏模拟。
- 这一条取代此前 `ENGINE_ARCHITECTURE.md` 中"路线 A：两端各一份实现（Swift / Python）、仅共享数据与测试向量"的表述。该旧表述**不再执行**。

## 2. 为什么是单一 Swift 核心（决策依据）

| 维度 | 单一 Swift 核心 | 原双实现（Swift + Python） |
|---|---|---|
| 与最终目标一致性 | iPad App 本就用 Swift，核心可直接复用 | Python 核心最终仍要重写成 Swift |
| 双端一致性风险 | 同一份代码，无"两套引擎行为不一致"问题 | 需长期维护对齐，是主要 bug 来源 |
| 测试可信度 | Windows 单测通过 = iPad 核心逻辑同样通过（同源码） | Python 测试通过不代表 Swift 端通过 |
| 开发工作量 | 一套核心 | 两套核心 + 对齐层 |
| 构建链 | Windows 用 Swift 编译核心；Mac/Xcode 编译同一份核心进 App | 需维护两套工具链的语义对齐 |

结论：在"Windows 开发、Mac 最终构建、iPad 只验收"的模式下，**Swift 单一核心是唯一不产生双引擎重复劳动的方案**。

## 3. 平台分工（核心唯一，平台层各异）

```
SharedCore/            Swift 单一实现（唯一正式核心）
  ├─ 在 Windows：Swift 工具链编译 + XCTest 单元测试（开发期全部逻辑验证）
  └─ 在 iPad/Xcode：同一份源码编入 App Target（最终构建在借来的 Mac 上）
Data/                  JSON 数据表（数据，不是"第二引擎"）
Platforms/iPadApp/     SwiftUI + SpriteKit 渲染/触控（平台层，不含游戏逻辑）
Verification/          编译/测试探针（一次性验证，非产品代码）
```

关键不变量：**游戏逻辑只在 SharedCore/ 里有一份实现**；平台层只做渲染与输入，不写规则。

## 4. 验证状态（已实测通过，2026-12-13）

### 4.1 结论
**Swift SharedCore 可在 Windows 上编译并通过单元测试。** 验证探针 `Verification/SwiftSharedCoreProbe/`（纯逻辑 Damage 模块 + 6 个 XCTest 用例，**零 Apple 框架依赖**）：
- `swift build` → `Build complete!`，退出码 0
- `swift test` → **Executed 6 tests, with 0 failures**，退出码 0

即：唯一核心的 Swift 源码在同一套工具链下既能编译又能跑逻辑测试，双端复用同一份代码的技术前提成立。

### 4.2 实测环境（真实数据）
| 项 | 值 |
|---|---|
| Swift | 6.4.3 (swift-6.4.3-RELEASE)，target `x86_64-unknown-windows-msvc` |
| 安装来源 | 用户从 swift.org 官网下载 `swift-6.4.3-RELEASE-windows10.exe`（约 2GB）本地安装 |
| IDE 工具链 | Visual Studio 2022 Community（MSVC 14.35.32215 + Windows SDK 10.0.22000/26100） |
| 安装布局 | `C:\Users\System32\AppData\Local\Programs\Swift\`（Toolchains / Platforms / Runtimes 分离） |

### 4.3 关键踩坑（复现必读，已固化进脚本）
Swift 6.4 on Windows 采用 **Toolchain / SDK 分离**布局，直接 `swift build` 会报 `unable to load standard library`。必须同时满足三点：
1. **SDKROOT** 指向 `...\Platforms\6.4.3\Windows.platform\Developer\SDKs\Windows.sdk`（编译器默认在 Toolchains 里找标准库，位置不对）。
2. **PATH** 加入运行库 DLL 目录 `...\Runtimes\6.4.3\usr\bin`（否则 manifest 编译产物无法运行，报 `Missing or empty JSON output`）。
3. **PATH** 加入 MSVC 链接器目录 `...\VC\Tools\MSVC\14.35.32215\bin\Hostx64\x64`（否则报 `could not find CLI tool 'link'`）。
4. 另需清除大小写重复的 `http_proxy`/`https_proxy`（Swift 在 Windows 对环境变量名大小写不敏感，重复键会直接崩溃）。

以上全部封装在 **`Verification/SwiftSharedCoreProbe/verify_sharedcore.ps1`** 中，可直接重复执行验证；脚本输出文案刻意使用 ASCII（PowerShell 5.1 会按 GBK 误读 UTF-8 中文）。

### 4.4 过程说明
- 曾尝试 winget 在线安装 Swift.Toolchain 6.4.3，下载约 2GB/30 分钟未完成且缓慢，已中止；残留临时包 SHA256 校验失败（残缺）。改用用户官网下载安装包后顺利完成验证。
- 保留结论：在线 winget 下载不可靠，Windows 工具链安装优先用官网安装包。

## 5. 对现有文档的影响（最小化）

- 本决策**不改动**其余 Phase 0 文档的主体内容。
- 唯一需要同步的是 `ENGINE_ARCHITECTURE.md` 中"路线 A 双实现"相关表述（见该文件第 2、9 节）——本次按用户"其余文档暂时不需要大改"的要求，**仅记录于此，暂不改该文件**，待用户确认后再统一同步。
- `DEVELOPMENT_ROADMAP.md` 中 D1（SharedCore 语言路线）可据本文收敛为"已定：单一 Swift 核心"，同样待用户确认后同步。

## 6. 明确不做

- 不写第二套引擎（无 Python SharedCore）。
- 不进入 Phase 1，不写游戏产品代码。
- 除本次一次性验证探针外，不写游戏产品代码（探针仅验证工具链，非引擎）。
- 不为绕开 Mac 引入未经验证的第三方编译工具（见 `IPAD_DELIVERY_PIPELINE.md`）。
