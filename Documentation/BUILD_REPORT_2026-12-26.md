# StarCraft iPad Edition 正式打包报告（2026-12-26）

## 1. 构建基准

| 项目 | 值 |
| --- | --- |
| 仓库 | `https://github.com/User-warcraft/Starcraft-IPad-Edition.git` |
| 分支 / 最新已推送提交 | `main` / `10dfc2c4a1400717b0250acb6de61d18fd70f2a5` |
| 构建环境 | GitHub Actions `macos-15-intel` |
| Xcode | 16.4（build `16F6`，`DTXcode=1640`） |
| macOS | 15.5（build `24H241`） |
| SDK | `iphonesimulator18.5`（`DTPlatformBuild=22F76`） |
| Deployment Target | `MinimumOSVersion = 16.0` |
| Bundle Identifier | `com.project.starcraftpad` |
| Scheme / 工程 | `StarCraftPad` / `Platforms/iPadApp/StarCraftPad.xcodeproj` |
| 参考 Actions Run | #15 `51919701305`（`success`，2026-12-26T08:08:15Z） |

本次打包使用当前 `main` 分支最新已推送提交的源码，未使用旧 ZIP 或旧提交；未修改游戏逻辑、资源或核心架构。

## 2. 已成功构建：iPad Simulator 版本

- Actions Run #15 使用 `xcodebuild -sdk iphonesimulator -configuration Debug -destination 'generic/platform=iOS Simulator'` 构建成功，生成完整 `StarCraftPad.app` Bundle（Artifact `StarCraft-iPad-Simulator-App`，17 个文件）。
- Bundle 校验：`Info.plist` 存在且 `CFBundleExecutable=StarCraftPad`、`CFBundlePackageType=APPL`、`CFBundleSupportedPlatforms=[iPhoneSimulator]`；`StarCraftPad` 可执行文件为 Mach-O universal 双切片（`x86_64` + `arm64` 模拟器切片）；`Data/` 12 个资源文件与仓库 `Data/` SHA-256 完全一致。
- 已基于该 Bundle 生成 Windows 友好 ZIP：`StarCraftPad-Simulator.zip`，保留 `StarCraftPad.app/` 目录结构。

| 产物 | 大小（字节） | SHA256 |
| --- | ---: | --- |
| `StarCraftPad-Simulator.zip` | 3,123,781 | `3f3c0467cc5ac11521852a52e11912fcfdfd5116d09be98af8da466b0685f52d` |
| `StarCraftPad.app/StarCraftPad.debug.dylib` | 11,850,984 | `b233449cdb1bc35f9ad65df9186639f483ef10665ba0562c9d2690eb5bd90675` |
| `StarCraftPad.app/StarCraftPad` | 72,240 | `5086052dd7e1565611af9e4016b8455c35d8a00c6fc6371261dec4f045e75947` |
| `StarCraftPad.app/Info.plist` | 1,005 | `94e5630974bf538df3e526cde398f661f60ea592cb9d78b15bf2918dabed665e` |
| `StarCraftPad.app` 全部 17 文件合计 | 12,040,473 | — |

## 3. 测试结果

- Windows Swift 6.4.3（本轮针对当前源码实测）：SharedCore `159 tests, 0 failures`；SharedPresentation `16 tests, 0 failures`；结构校验 `412 checks, 0 errors`。
- 日志：`Documentation/BuildReports/test_fix_contentview_sharedcore.log`、`test_fix_contentview_presentation.log`。
- 已更新 `build-ios.yml` 与 `build-ipa-free.yml`，在 macOS Runner 上也加入 `swift test` 步骤，后续由 Actions 输出 macOS 侧测试摘要。

## 4. 真机 IPA：尚未成功导出（阻塞原因明确）

**未生成 `StarCraftPad-Device.ipa`，未进行签名或导出，未伪造成功。**

阻塞原因（按依赖顺序）：
1. 本轮工作区中新增的 `.github/workflows/build-ipa-free.yml` 尚未推送到 `main`；远程 `main` 当前没有真机 IPA 构建 Workflow。
2. 免费 Apple Personal Team 开发签名需要配置 GitHub Secrets：`IOS_SIGNING_CERT_P12_BASE64`（Apple Development 证书+私钥 .p12）、`IOS_SIGNING_CERT_PASSWORD`、`IOS_DEV_PROVISION_PROFILE_BASE64`（含目标 iPad UDID 的 Development `.mobileprovision`），可选 `IOS_DEVICE_UDID`。当前未提供这些签名材料。
3. 本环境不具备 Apple ID 认证能力，且按要求不索取、保存 Apple ID 密码或 2FA 验证码；Workflow 设计中也不使用 Apple ID 密码。

`build-ipa-free.yml` 已实现：预检查列出缺失 Secrets 并安全失败 → 临时 Keychain 导入 → `xcodebuild archive`（Release、`generic/platform=iOS`、手动 Apple Development 签名）→ `xcodebuild -exportArchive`（`method: debugging`）→ IPA 的 `iPhoneOS` 平台 / `arm64` / `Apple Development` 签名 / `codesign --verify --deep --strict` / embedded profile 校验 → 仅在全部通过后上传 `StarCraftPad-Device.ipa`。

## 5. 工作流升级（本轮修改，待推送后生效）

- `.github/workflows/build-ios.yml`：新增 SwiftPM 单元测试、模拟器 Bundle 平台/Bundle ID 校验、`ditto -c -k --keepParent` 生成 `StarCraftPad-Simulator.zip`、`StarCraftPad-Simulator.zip` Artifact、构建报告与测试日志上传。
- `.github/workflows/build-ipa-free.yml`：新增 SwiftPM 单元测试、IPA 产物命名 `StarCraftPad-Device.ipa`、设备构建报告与日志上传。

## 6. 状态区分

| 状态项 | 结论 |
| --- | --- |
| 已成功构建 | iPad Simulator Debug `StarCraftPad.app`（Actions Run #15，提交 `10dfc2c`） |
| 已成功签名 | 否——模拟器构建未签名；真机 Apple Development 签名未执行 |
| 已成功导出 IPA | 否——`StarCraftPad-Device.ipa` 未生成 |
| 尚未进行 iPad 真机安装验收 | 是——需先配置签名 Secrets 并推送 `build-ipa-free.yml`，再在实体 iPad 上安装验收 |

## 7. 后续触发步骤（需用户操作）

1. 将本轮修改的两个 Workflow 推送到 `main`（或由你手动提交推送）。
2. 在 GitHub Actions 手动触发 `StarCraft iPad Build`，获取 `StarCraftPad-Simulator.zip` 与 `StarCraft-iPad-Build-Report`。
3. 若需真机 IPA：在仓库 Secrets 中配置上述 3 个必需签名材料，手动触发 `StarCraft iPad IPA (Free Apple Account)`；成功时获取 `StarCraftPad-Device.ipa`，失败时查看 `StarCraft-iPad-IPA-Build-Logs` 中的明确阻塞原因。
4. 注意：免费 Personal Team 签名有效期约 7 天，仅可安装到已注册设备，到期需重新构建安装。
