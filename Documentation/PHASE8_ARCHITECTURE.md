# PHASE8_ARCHITECTURE.md — Phase 8 兼容性与优化架构

> 文档版本：v1.0（2026-12-25）
> 依据：说明书第十四章「Phase 8：兼容性与优化」、`RISK_REGISTER.md` R-20/R-22/R-24/R-26

## 1. 本阶段优化项

### 1.1 空间占格哈希索引（关闭 R-20）
- 新增 `SharedCore/World/SpatialHash.swift`：`OccupancyIndex` 以「格坐标 → 占位实体 ID 列表」建索引，并提供 `blockedCells`、`candidateIDs(for:)`、`collides(_:in:)`、`canPlace(_:in:)`；`SpatialSystem` 新增 `index:` 重载。
- `ProductionSystem.issueBuild` 新增 `occupancyIndex` 可选参数；`Simulation.issueBuild` 构建一次索引并传入，避免每次建造校验重复线性扫描。
- `Simulation.currentOccupancies` 补齐**建造中尚未落地**的建筑占位（来自 `productionStates.isBuilding`），修复同 tick 多个建造指令可能重叠的隐患。
- 等价性与性能基准见 `Phase8MechanismTests.testOccupancyIndexEquivalenceAndSpeedup`。

### 1.2 AI 迷雾信息遮蔽（关闭 R-26）
- `AIController` 新增 `aiCanSee(_:playerID:in:catalog:)`：当 `state.fogEnabled == true` 时，防守威胁检测与进攻目标筛选仅采纳 `FogOfWarSystem.isEntityVisible` 为真的敌方单位。
- `fogEnabled == false` 时保持 Phase 5 已验收行为完全不变，避免破坏既有无迷雾对局。
- 测试见 `Phase8MechanismTests.testAIFogOfWarInformationMasking`。

### 1.3 长时运行 / 大规模战斗 / 异常恢复
- `Phase8StressTests`：
  - 双 Hard AI 1200 tick（40 秒游戏时间）长时对局、存档往返与重复运行指纹一致；
  - 120 单位大规模战斗 300 tick，校验生命/护盾/能量均有限且非负、确定性一致；
  - 越界/未知类型/无效目标/NaN/负时间等异常输入不崩溃、不改变状态；
  - 损坏 JSON、不支持版本与空玩家存档的明确拒绝。

### 1.4 跨平台确定性测试向量
- `Tests/TestVectors/phase8_vector.json`：声明地图、玩家、单位、资源、按 tick 触发的命令与预期指纹；三平台共享同一输入与 `DeterministicFingerprint` 规范编码（FNV-1a 64 位，不依赖 CryptoKit），用于 Windows/macOS/iPadOS 一致性回归。

### 1.5 结构一致性自动校验
- `Tools/verify_structure.py`：检查核心/表现层零 Apple 框架依赖、Python 无第二套模拟引擎、Data JSON 合法、Xcode 工程对象引用与相对路径可达、Apple 源文件括号配平。

## 2. 已知未覆盖项（诚实边界）

- **R-23 机制缺口**：单位合并/建筑变异、菌毯动态生长、Pylon 供能场、蜘蛛雷/核弹实体、Larva/Egg 中间形态、高低地视线阻挡——属内容扩展，不在本阶段兼容性优化范围，继续登记。
- **R-24 AI 胜率标定**：已通过难度梯度测试，但未做大规模对战胜率统计标定，继续登记。
- **R-17 Mac 实机构建**：Windows 静态校验通过，仍需借 Mac 首次 xcodebuild 验证。

## 3. 相关文档

- `PHASE8_COMPLETION_REPORT.md`、`RISK_REGISTER.md`、`DEVELOPMENT_ROADMAP.md`
- `Tests/TestVectors/phase8_vector.json`、`Tools/verify_structure.py`
