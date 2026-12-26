# MAC_BUILD_GUIDE.md — 借来的 Mac 首次构建与出包指南

> 文档版本：v1.0（2026-12-25，Phase 0–8 全部完成后整理）
> 目标：在借来的 Mac 上**一次性**完成 Xcode 构建、签名并导出可安装到 iPad 的 .ipa
> 诚实声明：本指南中的命令**尚未在 Mac 上实际执行**（R-17）；Windows 侧已完成 175 tests + 403 项结构校验

## 0. 最重要的一条：必须拷贝整个项目根目录

Xcode 工程使用**相对路径**引用本地 SwiftPM 包与数据目录（相对 `Platforms/iPadApp/StarCraftPad.xcodeproj` 所在目录）：

| 引用 | 相对路径 | 解析结果 |
|---|---|---|
| SharedCore 包 | `../../../SharedCore` | `<项目根>/SharedCore` |
| SharedPresentation 包 | `../../SharedPresentation` | `<项目根>/Platforms/SharedPresentation` |
| Data 资源目录 | `../../../Data` | `<项目根>/Data` |
| Info.plist | `StarCraftPad/Resources/Info.plist` | `Platforms/iPadApp/StarCraftPad/Resources/Info.plist` |

**只拷贝 `Platforms/iPadApp` 会导致本地包和数据目录丢失。** 请完整拷贝项目根目录（含 `SharedCore/`、`Platforms/`、`Data/`、`Documentation/`、`Tools/`）。

## 1. 环境要求

- macOS 13+ 与 Xcode 15+（工程 `compatibilityVersion = "Xcode 14.0"`，建议 Xcode 15/16）
- Apple ID（免费 ID 可侧载调试，7 天有效；付费 Developer 账号可 Ad Hoc / TestFlight）
- iPad 一台，iPadOS 16.0+（工程 `IPHONEOS_DEPLOYMENT_TARGET = 16.0`，`TARGETED_DEVICE_FAMILY = 2` 仅 iPad）
- 工程设置：`GENERATE_INFOPLIST_FILE = NO`，使用显式 `Resources/Info.plist`（横屏锁定、版本 `0.8.0`、Build `1`），已消除自动生成冲突（R-18）

## 2. Xcode 图形界面构建（推荐首次验证）

1. 打开 `<项目根>/Platforms/iPadApp/StarCraftPad.xcodeproj`。
2. 等待 Xcode 解析两个本地 SwiftPM 包（SharedCore、SharedPresentation）；若提示 "Missing package"，检查第 0 节目录完整性。
3. Scheme 选择 `StarCraftPad`，Destination 选择连接的 iPad 或 "Any iPad Device"。
4. `Signing & Capabilities` → 勾选 `Automatically manage signing`，选择 Team（个人 Apple ID 即可），Bundle Identifier 保持 `com.project.starcraftpad`（若被占用可改后缀）。
5. 按 `⌘B` 构建；成功后按 `⌘R` 安装到 iPad 运行。
6. 首次构建后确认 App Bundle 内含数据：在 Organizer 或 DerivedData 中检查 `StarCraftPad.app/Data/content/terran.json`、`Data/maps/`、`Data/campaigns/`。游戏内「版本信息」页会显示 `dataRoot` 路径，可用于现场核对。

## 3. 命令行构建与导出 .ipa

在 `<项目根>/Platforms/iPadApp` 目录执行：

### 3.1 无签名冒烟构建（不需要设备/账号，最快验证编译）
```bash
xcodebuild -project StarCraftPad.xcodeproj -scheme StarCraftPad \
  -configuration Release -sdk iphonesimulator \
  -destination 'generic/platform=iPadOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

### 3.2 真机 Archive + 导出 .ipa
```bash
xcodebuild -project StarCraftPad.xcodeproj -scheme StarCraftPad \
  -configuration Release -destination 'generic/platform=iPadOS' \
  -archivePath ~/Desktop/StarCraftPad.xcarchive archive

xcodebuild -exportArchive \
  -archivePath ~/Desktop/StarCraftPad.xcarchive \
  -exportOptionsPlist ExportOptions.plist \
  -exportPath ~/Desktop/StarCraftPadExport
```
- `ExportOptions.plist` 默认 `method = development` + `signingStyle = automatic`，适合免费 Apple ID 或付费账号的开发签名直装。
- 若导出时提示需要 Team ID，在 `ExportOptions.plist` 的 `<dict>` 中加一行：
  `<key>teamID</key><string>你的 Team ID</string>`。
- 若走 TestFlight，将 `method` 改为 `app-store` 并使用 App Store 连接上传；若走 Ad Hoc 指定设备，改为 `ad-hoc` 并添加 `provisioningProfiles`。

### 3.3 Mac 端核心回归测试（验证跨平台确定性向量）
```bash
cd <项目根>/SharedCore
swift test
```
应包含 `Phase8StressTests.testCrossPlatformVectorDeterminism`；锁定指纹为 `954fa0e28594b620`（FNV-1a 64 位，不依赖 CryptoKit），与 Windows 侧 `159 tests, 0 failures` 对齐。

## 4. 安装与验收

- 免费 Apple ID：用 Sideloadly / AltStore 侧载导出的 `.ipa`（7 天有效，到期重签，存档不丢）。
- 付费 Developer：Xcode Organizer 直装、Ad Hoc 分发或 TestFlight。
- 安装后按 `Documentation/IPAD_ACCEPTANCE_CHECKLIST.md` 逐项验收并回填结果。

## 5. 常见错误排查

| 现象 | 原因 | 处理 |
|---|---|---|
| `Missing package product 'SharedCore'` / `'SharedPresentation'` | 未拷贝整个项目根，或本地包路径被移动 | 恢复 `<项目根>/SharedCore` 与 `<项目根>/Platforms/SharedPresentation`，File → Packages → Resolve Package Versions |
| 启动后「版本信息」显示 `dataRoot` 不对 / 无法加载地图 | `Data` 文件夹未打包进 App Resources | 检查 `StarCraftPad.xcodeproj` 中 `Data` 的 `../../../Data` 文件夹引用与 Resources Build Phase |
| `Signing for "StarCraftPad" requires a development team` | 未选 Team | Signing & Capabilities 选择 Team，或命令行加 `DEVELOPMENT_TEAM=XXXXXXXXXX` |
| Info.plist 与自动生成设置冲突 | 旧版工程残留 `GENERATE_INFOPLIST_FILE = YES` | 当前已设为 `NO`；如自行改回，请二选一 |
| `No such module 'QuartzCore'` / `'UIKit'` | Xcode 未装或选错 SDK | 安装 Xcode 15+，选择 iPadOS SDK |
| AppIcon 空白告警 | 占位 `AppIcon.appiconset` 未放图 | 仅告警，不影响构建；可后续补自用图标（勿用原版版权素材） |
| 横屏未锁定 | 使用了错误构建配置 | 检查显式 `Info.plist` 的两个 `UISupportedInterfaceOrientations` 键均仅含 LandscapeLeft/Right |

## 6. 相关文档

- `IPAD_ACCEPTANCE_CHECKLIST.md`、`IPAD_DELIVERY_PIPELINE.md`、`BUILD_INSTRUCTIONS.md`、`RISK_REGISTER.md`（R-17/R-18）
