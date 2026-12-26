# GitHub Actions `.app` Artifact 上传流程修复说明

## 1. 问题定位

### 1.1 xcodebuild 实际生成的 `.app` 完整路径

构建步骤使用：

```
xcodebuild -project Platforms/iPadApp/StarCraftPad.xcodeproj \
  -scheme StarCraftPad -sdk iphonesimulator -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$RUNNER_TEMP/StarCraftDerivedData" \
  CODE_SIGNING_ALLOWED=NO build
```

因此实际产物路径为：

```
$RUNNER_TEMP/StarCraftDerivedData/Build/Products/Debug-iphonesimulator/StarCraftPad.app
```

下载的 `StarCraft-iPad-Simulator-App` 内含 `Data/`、`Info.plist`、`PkgInfo`、`StarCraftPad`、`StarCraftPad.debug.dylib`、`__preview.dylib`，且 `Info.plist` 中 `CFBundleExecutable = StarCraftPad`、`CFBundlePackageType = APPL`、`CFBundleSupportedPlatforms = iPhoneSimulator`，确认这确实是 **StarCraftPad.app Bundle 内部文件**，Bundle 本身已正确生成。

### 1.2 upload-artifact 的 path 配置问题

原配置：

```yaml
path: ${{ runner.temp }}/StarCraftDerivedData/Build/Products/Debug-iphonesimulator/StarCraftPad.app
```

`actions/upload-artifact@v4` 在 `path` 指向单个目录时，会以该目录为 artifact 根目录并**剥离这层目录名**，上传的是目录内容。因此下载后的 `StarCraft-iPad-Simulator-App` 根目录直接是 Bundle 内部文件，缺少外层 `StarCraftPad.app/`。

## 2. 修改内容

仅修改 `.github/workflows/build-ios.yml`：

1. 新增 `Verify and stage simulator app bundle` 步骤（构建成功后执行）：
   - 打印 `Debug-iphonesimulator` 产物目录及实际生成的 `*.app`（核对 xcodebuild 完整路径）。
   - 上传前强制校验：`test -d "$APP_PATH"`、`test -f "$APP_PATH/Info.plist"`、`test -f "$APP_PATH/StarCraftPad"`。
   - 打印 Bundle 内容清单。
   - 用 macOS `ditto` 将整个 `StarCraftPad.app` 原样复制到 `$RUNNER_TEMP/StarCraftArtifactStage/StarCraftPad.app`，保留符号链接与扩展属性。
   - 对暂存副本再次校验 `.app` 目录、`Info.plist`、可执行文件。
2. 修改 `Upload simulator app` 步骤：
   - `path` 改为 `${{ runner.temp }}/StarCraftArtifactStage`（`.app` 的父目录），v4 剥离暂存根目录后，artifact 内保留完整的 `StarCraftPad.app/` 目录结构。
   - 增加 `include-hidden-files: true`，避免 v4 默认忽略 Bundle 内隐藏文件。
   - 保留 `if-no-files-found: error` 与 artifact 名称 `StarCraft-iPad-Simulator-App`。

## 3. 验证结果

| 项目 | 结果 |
| --- | --- |
| 工作流 YAML 缩进/步骤解析 | 通过（8 个步骤，无 Tab） |
| 新增 shell 脚本 `bash -n` 语法检查 | 通过 |
| 本地模拟（用已下载 Bundle 内容重建 `.app` 并运行暂存脚本） | 通过：暂存根目录为 `StarCraftPad.app/`，其下包含 `Data/`、`Info.plist`、`PkgInfo`、`StarCraftPad`、`StarCraftPad.debug.dylib`、`__preview.dylib` |
| GitHub Actions 实跑 | 未执行（本轮不 Push，待验收后再触发） |

## 4. 影响范围与验收预期

- 未修改游戏源码、`SharedCore`、`SharedPresentation`、Xcode 构建配置或冻结的 v0.8.1 交付包；未 Push。
- 附带确认：仓库提交 `54400c5`（上一轮 ContentView.swift 修复）对应的 Actions Run #12/#13 已 `success`，说明上一轮 3 处 Swift 编译错误已通过 macOS/Xcode 构建验证。
- 验收预期：Push 后重新运行 `StarCraft iPad Build`，下载 `StarCraft-iPad-Simulator-App` 解压后第一层应为 `StarCraftPad.app/`，其内部包含 `Info.plist`、`StarCraftPad` 可执行文件与 `Data/` 等资源。
