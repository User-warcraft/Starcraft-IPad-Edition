# PHASE3_DATA_SOURCES.md — 三族数据表来源与核对说明

> 版本：v2.0　日期：2026-12-25
> 数据表：`Data/content/terran.json`（32 单位/建筑、28 升级、7 技能）、`protoss.json`（30、24、8）、`zerg.json`（29、27、7）
> 合计：**91 单位/建筑、79 升级/科技、22 技能**

## 1. 数值来源（均为 Brood War 公开资料，多源交叉核对）

| 内容 | 来源 | 核对情况 |
|---|---|---|
| 三族单位 HP/护甲/护盾/成本/人口/建造时间/攻击/冷却/射程/视野/体型/武器升级增量 | `unitstatistics.com/starcraft`（HTML 表格精确解析，与 `geocities.ws/deadlyasasins/tstats.html`、`sheet.shiar.nl/sc/bw` 交叉一致） | Dropship 100矿/100气经 3 源确认；Protoss/Zerg 全部 27 行逐列解析 |
| 建筑 HP/护甲/护盾/成本/建造时间/前置/生产列表 | `broodwar.live/wiki/buildings/*`，Terran 侧与 `ggdb.ru/starcraft/db/buildings/terrans` 交叉 | 个别建筑在同站与 ggdb 存在版本差异（如 Cybernetics Core 200 vs 250、Forge 150 vs 200），统一取 `broodwar.live` 以与升级/技能同源 |
| 伤害类型 × 体型倍率矩阵与计算顺序 | `GAME_COMPATIBILITY.md` 4.2（StarCraft Wiki / broodwar.live / starcraftai.com / SCRMaps 四处一致） | 已实测单元测试覆盖 |
| 升级/科技成本与研究时间 | `broodwar.live/wiki/upgrades/*`、`starcraft.wikia.com` | 分级升级研究时间 266/298/330 游戏秒；`researchTicks = 秒 × 30`，与 Terran 表口径一致 |
| 技能能量/射程/范围/持续/伤害 | `broodwar.live/wiki/abilities/*` | Psionic Storm 112（8×14）、Maelstrom 11.7s、Stasis 69.9s、Plague 300/40s、Feedback 等逐项核实 |

## 2. 明确标注的近似与占位（不得当作原版精确值）

1. **移动速度**：`speed` 单位为「格/tick」（Phase 2 约定），按 0.04~0.10 给出节奏近似值，速度升级统一按 1.5 倍近似；待 Phase 4 精细校准。
2. **采集与交货耗时**：每趟载量 8 单位（与原版一致）；采集 30 tick、交货 10 tick 为节奏近似。
3. **能量回复**：0.035/tick（约 1.05 能量/秒）为近似值。
4. **建造时间换算**：`buildTicks = 游戏秒 × 30`；Terran 表早期个别单位曾按其它口径微调（如 Marine 720、Tank 1200），Phase 4 统一校准。
5. **溅射伤害**：半径内其它敌方单位造成主武器 50% 伤害，为近似规则；原版溅射按距离/形状衰减，留待 Phase 4。
6. **Zergling / Scourge 人口**：原版为 0.5 人口；本阶段按 1 人口整数近似，以保持 EconomySystem 整数确定性与既有测试兼容，Phase 4 细化。
7. **建筑变形与单位合并**：Lair/Hive/Greater Spire 由对应建筑直接建造或升级、Archon/Dark Archon 由 Gateway 直接训练、Lurker/Guardian/Devourer 由 Hatchery 直接孵化；原版的变异/合并/寄生链留待 Phase 4。
8. **Transport / 空投 / 幼虫**：运输装载与空投、Larva/Egg 中间形态、Zerg 菌毯与 Protoss 能量场未实现（Phase 4）。
9. **技能简化规则**：Disruption Web 以受影响单位无法攻击实现；Dark Swarm 以 range>1 远程攻击无效实现；Burrow 以攻击方存在存活探测器判定可见性；Hallucination 生成 2 个无攻击、双倍受伤的临时幻象；Recall 将范围内己方单位移至施法者附近空格；Parasite 以视野标记实现。
10. **Terran 既有近似**（沿用 v1.0）：Stim Pack 60 tick、Irradiate 900 tick 均匀扣完 250 HP、箭塔/地雷特殊机制未实现。

## 3. 本批次未纳入（按阶段边界，非遗漏）

- Spider Mine / Nuclear Missile 实体与爆炸行为（Phase 4 特殊机制）
- 建筑起飞/降落、附属建筑动态挂接、Protoss Pylon 供能范围、Zerg 菌毯（Phase 4）
- 完整技能数值逐项复核（Medic 的 Restoration / Optical Flare 等仍未实现）
- 高低地命中/视野、战争迷雾、复杂寻路（Phase 4）
