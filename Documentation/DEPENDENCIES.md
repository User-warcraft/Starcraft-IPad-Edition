# DEPENDENCIES.md — 依赖与版本记录

> 更新：2026-12-13（Phase 1）
> 原则：记录确切版本，确保任何环境可复现。

## 核心工具链（已实测）

| 组件 | 版本 | 用途 | 状态 |
|---|---|---|---|
| Swift | 6.4.3 (swift-6.4.3-RELEASE) | SharedCore 编译与 XCTest | ✅ 已装并实测通过 |
| 目标三元组 | x86_64-unknown-windows-msvc | Windows 原生编译目标 | ✅ |
| Visual Studio | 2022 Community (MSVC 14.35.32215) | 提供 link.exe 链接器 | ✅ 已装 |
| Windows SDK | 10.0.22000.0 / 10.0.26100.0 | Swift Windows SDK | ✅ 已装 |
| Python | 3.13.14 | 离线工具/校验脚本（非第二引擎） | ✅ 已装 |
| Git | 2.55 | 版本控制 | ✅ 已装 |

## 安装位置（本机实际路径）
```
Swift:   C:\Users\System32\AppData\Local\Programs\Swift\
  Toolchains\6.4.3+Asserts\usr\bin\swift.exe
  Runtimes\6.4.3\usr\bin               (运行库 DLL)
  Platforms\6.4.3\Windows.platform\Developer\SDKs\Windows.sdk
MSVC:    C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Tools\MSVC\14.35.32215\
```

## Swift 依赖
- SharedCore 为纯 SwiftPM 库，**无第三方 Swift 依赖**（Package.swift 无 dependencies）。
- 仅用 Foundation（Swift 跨平台基础库，用于 JSON 加载与文件 IO），非 Apple 专有框架。

## 环境变量要求（Windows Swift 6.4.3）
- `SDKROOT` = Windows.sdk 路径（Toolchain/SDK 分离布局必需）。
- `PATH` 需包含：Runtimes DLL 目录、MSVC link.exe 目录。
- 必须清除大小写重复的 `http_proxy`/`https_proxy`（Swift 在 Windows 对变量名大小写不敏感，重复键会崩）。
- 全部封装在 `Tools/swift_env.ps1`，无需手动设置。

## 未安装/不需要
- SDL3：未安装，本阶段不需要（核心为纯逻辑，无渲染）。
- KXBuild 等第三方 Apple 构建工具：不安装、非强制依赖（用户决定）。
- 任何原版游戏素材：不使用。
