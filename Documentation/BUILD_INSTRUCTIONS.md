# BUILD_INSTRUCTIONS.md — 构建与测试说明

> 更新：2026-12-25（Phase 8）
> 适用：Windows 10/11 + Swift 6.4.3（已实测），以及后期借来的 Mac + Xcode。

## 一、Windows（日常开发/测试环境）

### 环境检查
```powershell
powershell -ExecutionPolicy Bypass -File Tools\check_environment.ps1
```
应输出 `=== ENV CHECK PASSED ===`。它会验证 swift.exe、运行库 DLL、Windows SDK、MSVC link.exe 与代理变量清理。

### 编译 SharedCore
```powershell
powershell -ExecutionPolicy Bypass -File Tools\build.ps1
```
应输出 `=== BUILD PASSED ===`。产物在 `SharedCore\.build\`。

### 运行 XCTest
```powershell
powershell -ExecutionPolicy Bypass -File Tools\test.ps1
```
应输出 `=== TEST PASSED ===`（159 tests, 0 failures）。若 Windows 残留测试进程锁定 `SharedCoreTests.dll`，脚本会自动回退到隔离目录 `.build_verify` 重跑。

### 编译与测试表现层 SharedPresentation
```powershell
powershell -ExecutionPolicy Bypass -File Tools\build_presentation.ps1
powershell -ExecutionPolicy Bypass -File Tools\test_presentation.ps1
```
应输出 `=== BUILD PASSED ===` 与 `=== TEST PASSED ===`（16 tests, 0 failures）。两包合计 **175 tests, 0 failures**。

### 结构一致性校验与真实画面导出（Phase 8）
```powershell
python Tools\verify_structure.py
powershell -ExecutionPolicy Bypass -File Tools\export_frames.ps1
python Tools\make_phase7_preview.py
```
- `verify_structure.py` 应输出 `=== STRUCTURE CHECK: 403 checks, 0 errors ===`（检查 Apple 框架依赖隔离、无第二套 Python 模拟引擎、Data JSON、Xcode 对象/路径、源文件括号配平、显式 Info.plist/ExportOptions.plist 与版本一致、SwiftUI `Identifiable` 合规）。
- `export_frames.ps1` 驱动真实 `SharedCore + SharedPresentation` 导出 6 帧到 `Documentation\BuildReports\phase7_frames.json`，`make_phase7_preview.py` 生成 `Documentation\PHASE7_VISUAL_PREVIEW.html`。
- 跨平台确定性向量位于 `SharedCore\Tests\TestVectors\phase8_vector.json`（锁定指纹 `954fa0e28594b620`，FNV-1a 64 位，不依赖 CryptoKit），Windows/macOS/iPadOS 共用同一输入与规范编码。

### 环境变量说明
脚本通过 `Tools\swift_env.ps1` 自动完成全部配置（SDKROOT、PATH、代理变量清理），**无需手动设置**。
若迁移到别的机器，只需修改 `swift_env.ps1` 顶部的路径常量。

### 常见问题
- `unable to load standard library`：SDKROOT 未设置 → 检查 swift_env.ps1 的 SDKRoot。
- `could not find CLI tool 'link'`：MSVC link.exe 未在 PATH → 检查 MSVCDir。
- `Duplicate values for key 'HTTP_PROXY'`：代理变量大小写重复 → Initialize-SwiftEnv 已清理，勿在调用前手动 export。
- `permission denied` 写 .build：构建缓存损坏 → 删除 `SharedCore\.build` 后重新 build。
- PowerShell 5.1 按 GBK 读取 UTF-8 中文导致脚本语法错误 → 所有 .ps1 脚本保持纯 ASCII（含注释）。

## 二、Mac（最终 Apple 平台构建，Phase 2+ 后期）

1. 在借来的 Mac 上安装 Xcode 15+。
2. 打开 `Platforms/iPadApp/StarCraftPad.xcodeproj`。
3. 工程通过本地 SwiftPM 包引用 `../../../SharedCore` 与 `../../SharedPresentation`（相对 `StarCraftPad.xcodeproj` 目录），并把 `../../../Data` 打包进 App Resources，Xcode 会自动解析。
4. 选择 iPadOS 目标与开发团队（签名），Build/Run。
5. Phase 7 已实现完整 SwiftUI 菜单/HUD/设置/存档、SpriteKit 渲染器、纯触控手势与 AVFoundation 程序化音效；Mac 首次实机构建尚待验证（R-17）。

> 注意：Windows 上不生成 IPA，也不引入第三方 Apple 构建工具。真正的出包与 iPad 验收在后期借 Mac 完成。

## 三、数据与代码分离
- 所有配置数据在 `Data/*.json`，SharedCore 通过 `DataLoader` 读取。
- 禁止把单位/建筑属性硬编码进模拟器。
- 新增数据文件需配套 Codable DTO、校验规则与 XCTest 用例。
