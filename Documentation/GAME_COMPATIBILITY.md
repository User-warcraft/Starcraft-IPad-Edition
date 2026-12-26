# GAME_COMPATIBILITY.md — Brood War 内容兼容性清单与机制核对

> 文档版本：v0.1（Phase 0）
> 生成日期：2026-12-13
> 状态：**研究完成**；清单为"开发检查表起点"，非"完整已核实列表"
> 重要声明：说明书 3 末尾要求"Hy4 必须核对完整清单，不得把示例清单当作完整列表"。本文对**能从公开资料交叉验证的部分标注了来源**，对**无法确认的标注为【待研究】**。任何未标注来源的项都不应被视为已确认兼容。

## 1. 核对方法与来源

- 主要来源：Liquipedia StarCraft: Brood War Wiki（Zerg/Terran/Protoss 单位与建筑页、Unit Statistics）、StarCraft Wiki (Fandom)、broodwar.live/wiki、starcraftai.com、staredit.net wiki、scm-js / SCRMaps 文档。
- 说明书第三章的清单用于**交叉比对**，不作为权威来源。
- 倍率、公式、地图 section 等数值取自多个来源一致处；单一来源或存在分歧处标为【待研究】。

## 2. 三大种族单位/建筑清单核对

### 2.1 Terran（人族）

说明书列出的单位（SCV、Marine、Firebat、Ghost、Vulture、Siege Tank、Goliath、Wraith、Dropship、Science Vessel、Valkyrie、Battlecruiser、Spider Mine、Nuclear Missile）与公开资料一致。补充需纳入检查表的遗漏/特殊对象：
- 【待研究/需确认】Medic（Brood War 有对应单位数据但原版对战不可生产，是否纳入取决于兼容范围）
- 【待研究/需确认】Civilian（中立平民）、Newton / Alan Schezar 等战役专属单位——仅当覆盖战役时纳入
- 建筑附属：Comsat Station、Nuclear Silo、Machine Shop、Covert Ops、Physics Lab（说明书已列）✅
- 建筑起飞/降落（Command Center / Factory / Starport）机制：说明书已列 ✅，实现细节【待研究】

### 2.2 Zerg（虫族）

Liquipedia "Zerg Units" 页确认说明书清单基本完整：
- 地面：Drone、Zergling、Hydralisk、Lurker、Ultralisk、Defiler、Infested Terran、Broodling ✅
- 空中：Overlord、Mutalisk、Scourge、Queen、Guardian、Devourer ✅
- 建筑：Hatchery/Lair/Hive、Creep Colony（Sunken/Spore）、Extractor、Spawning Pool、Evolution Chamber、Hydralisk Den、Spire/Greater Spire、Queen's Nest、Ultralisk Cavern、Defiler Mound、Nydus Canal ✅（来源：Liquipedia Zerg Units）
- 【待研究】Larva / Egg / Cocoon / Lurker Egg 等特殊对象（Liquipedia 明确列出）——是否作为独立实体建模需在设计 ECS 时决定
- 【待研究】Infested Command Center（说明书已列，公开资料显示由 Infested Terran 相关机制产生）

### 2.3 Protoss（神族）

说明书列出的单位（Probe、Zealot、Dragoon、High Templar、Dark Templar、Archon、Dark Archon、Reaver、Observer、Shuttle、Scout、Corsair、Carrier、Arbiter、Interceptor、Scarab）需在 Phase 1 用 Liquipedia Protoss Units 页逐项复核（本次抓取该页被反爬拦截，标注为【待研究/部分未核实】）。
- 建筑：Nexus、Pylon、Assimilator、Gateway、Forge、Photon Cannon、Cybernetics Core、Robotics Facility/Support Bay、Observatory、Stargate、Fleet Beacon、Citadel of Adun、Templar Archives、Arbiter Tribunal（说明书已列，待与公开资料逐项核对）
- 【待研究】Shield Battery（部分版本/资料提及，说明书清单未列，需确认 Brood War 对战中的准确状态）

> **结论**：说明书清单是可靠的起点，但**不是完整列表**；特殊对象（Larva/Egg/Cocoon/Interceptor/Scarab 等已列，但如 Medic/Civilian/Shield Battery 等存疑）与战役专属单位需逐项确认。Phase 3 前必须完成一次完整清单核对。

## 3. 经济、人口、建造、生产、科技

- 说明书 4.1~4.5 的全部要求（真实采集流程、人口边界、建造队列、生产成本、科技前置、升级真实影响）均为**逻辑规则**，无技术障碍；**具体数值以数据表形式落地**，来源优先 Liquipedia Unit/Building Statistics。
- 【待研究】各资源节点储量、采集往返路径细节、虫族 Drone 变形与建筑进化（说明书 3.2 已列）的精确规则需建表时逐项验证。
- 人口：Protoss Pylon 供能、Zerg Overlord 供人口、Terran Supply Depot——说明书 4.2 已描述，机制名称与公开资料一致 ✅；数值与边界条件【待研究】。

## 4. 战斗系统（关键：已核实机制）

### 4.1 状态系统
说明书 5.4 列出的状态（Cloaked、Burrowed、Stasised、Irradiated、Lockdown、Maelstrom、Plagued、Ensnared、Stimmed、Hallucinated、Under Attack、Loaded/Unloaded、Lifted、Disabled）为公开资料中的标准状态集合，可用统一状态系统管理 ✅。

### 4.2 伤害类型 × 单位体型（多源一致，已核实）

| 目标 \ 伤害类型 | Concussive（震荡） | Normal（普通） | Explosive（爆炸） |
|---|---|---|---|
| Small（小型） | 100% | 100% | 50% |
| Medium（中型） | 50% | 100% | 75% |
| Large（大型） | 25% | 100% | 100% |
| Buildings（建筑，视为 Large） | 25% | 100% | 100% |
| Protoss Shields（护盾） | 100% | 100% | 100% |

来源：StarCraft Wiki、broodwar.live/wiki、starcraftai.com、SCRMaps（四处一致）。

**伤害计算顺序（来源：starcraftai.com、SCRMaps，两处一致）：**
1. 若目标有护盾：先按"护盾护甲升级"减免，伤害作用于护盾；护盾**始终承受 100% 伤害，无视体型倍率**。
2. 剩余伤害打到 HP：先减去单位基础护甲；
3. 若为 Explosive/Concussive，再乘上体型倍率；
4. 若剩余伤害 ≤ 0.5，按 0.5 点计（半点伤害规则）。

**技能伤害特例（来源：starcraftai.com）：** 除 Yamato Cannon（260 爆炸伤害）与 Nuke 外，绝大多数技能伤害无视护甲；Plague 无视护盾与护甲，直接扣 HP。

**使用上述类型的单位（部分，来源：broodwar.live / StarCraft Wiki）：**
- Concussive：Vulture、Ghost、Firebat（仅此三者）✅
- Explosive：Siege Tank（两模式）、Hydralisk、Dragoon、Goliath/Wraith/Scout 对空、Valkyrie、Corsair、Arbiter、Devourer、Missile Turret、Sunken Colony、Spider Mine、Infested Terran、Yamato Cannon ✅
- Normal：其余大多数（Marine、Zealot、Zergling、Mutalisk、Ultralisk、Lurker、Archon、Reaver、Guardian、工人、Battlecruiser 主炮等）✅
- 【待研究】Splash（溅射）与 Independent（无视体型，独立伤害）类型：SCRMaps 提到存在 Independent 类型（对单位 0%，对特定目标有效），说明书未覆盖。需在数据表设计时确认是否纳入。

### 4.3 特殊技能清单
说明书 5.3 列出的三族技能（如 Ghost 的 Stim/Lockdown/Nuke、Science Vessel 的 Irradiate/EMP/Shield Restore/Defensive Matrix、Queen 的 Spawn Broodling/Ensnare、Defiler 的 Dark Swarm/Plague/Consume、High Templar 的 Psionic Storm/Hallucination、Arbiter 的 Stasis/Recall 等）需逐项与 Liquipedia 技能页核对并补齐数值（能量消耗、射程、持续时间、冷却）【待研究：数值未在本阶段逐项抓取】。

## 5. 地图、地形、寻路、迷雾

- 地图系统要求（说明书 6.1）与寻路（6.2：A*/碰撞/避让/动态障碍/窄路/坡道）均为标准 RTS 技术，无根本障碍；**数值与地图尺寸**【待研究】。
- 高低地（6.3）：说明书明确要求"不能只做视觉上的高度差"。公开资料确认原版存在视野遮挡与高地攻击机制；**精确命中率/视野规则**【待研究】。
- 战争迷雾（6.4）：未探索/已探索不可见/当前可见三态 + 隐形 + 探测 + 视野共享——机制清单与公开资料一致 ✅；实现细节【待研究】。

## 6. 地图文件格式（已核实，可用于 MapSystem）

来源：scm-js 文档、staredit.net wiki、SCRMaps、fileformat.info 类资料。

- `.scm` / `.scx` 文件是 **MPQ 归档**；场景文件固定为 `staredit\scenario.chk`。
- `scenario.chk` = 若干 section 的扁平序列，每节 = 4 字符名 + 长度 + 数据。
- 关键 section：`MTXM`（地形）、`UNIT`（放置的单位）、`TRIG`（触发器）、`STR `（字符串表）、`MRGN`（地点）、`VER`（版本）、`TYPE`、`VCOD`（校验码）等。
- 地图版本 `VER`：59(1.00)/63(Hybrid)/64(Remastered 无 BW)/205(Brood War)/206(Remastered+BW)，不同版本读取不同 section。
- `TRIG` 每条 **2400 字节** = 16 条条件（每条 20 字节）+ 64 条动作（每条 32 字节）+ 玩家执行标志。
- MPQ 压缩：PKWARE（StarEdit 默认，所有版本可读）、zlib（仅 Remastered）、None、Encrypt（轻量加密）。
- 受保护地图通过重复 section、删除文件列表、剥离 VCOD/ISOM 等手段使朴素编辑器误读；游戏本身按自己的规则读取。解析器应"按游戏语义"容错读取。
- **结论**：格式公开、有开源实现可参考，MapSystem 可行。但**是否支持读取原版地图文件仍取决于版权评估**（见 ASSET_PIPELINE.md），且需先研究授权边界（说明书 8.2）。

## 7. AI、战役、触发器、存档、多人

- AI（说明书第七章）：经济/建造/军事/难度四层决策结构合理；难度差异必须来自真实行为而非作弊（说明书 7.4）✅ 是设计约束。
- 战役（8.1）：剧情文本/配音/CG 受版权保护，未经许可不得复制——说明书已明确，先做通用框架 ✅。
- 触发器（8.3）：条件/动作/计时器/胜负等需独立解释器；CHK 格式已确认 TRIG 结构，可先实现自制触发器格式，再研究原版 TRIG 兼容【待研究】。
- 存档（第十二章）：含完整模拟状态与版本迁移——架构上可行（见 ENGINE_ARCHITECTURE.md）。
- 多人（第十一章）：仅预留确定性架构，不实现 Battle.net 兼容。

## 8. 待研究清单（汇总）

1. Protoss 单位/建筑清单逐项复核（本次抓取被反爬拦截）。
2. Medic / Civilian / Shield Battery 等存疑单位在 Brood War 对战中的准确状态。
3. 各特殊技能的能量/射程/持续/冷却数值。
4. Independent / Splash 伤害类型的完整规则。
5. 高低地视野遮挡与攻击的精确规则。
6. 原版地图文件的授权边界（与 ASSET_PIPELINE.md 联动）。
7. 地图资源储量、采集路径、虫族变形/进化的精确数值。

## 9. 相关文档

- ENGINE_ARCHITECTURE.md（机制如何落到组件与数据表）
- ASSET_PIPELINE.md（地图/素材合法使用）
- RISK_REGISTER.md（机制不确定风险）
