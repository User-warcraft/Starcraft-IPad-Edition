# CONTENT_GAP_AUDIT.md — 三族内容缺口审计（v0.8.1 整改产出）

> 文档版本：v1.0（2026-12-26，独立验收 P2 整改任务产出）
> 数据来源：`Data/content/{terran,protoss,zerg}.json` 逐条核对 + `SharedCore/Sources` 机制实现核查
> 基线：91 条单位/建筑记录（人族 32、神族 30、虫族 29）、升级 79 条、技能 25 条
> 原则：**只核对、分类，不虚构机制，不为凑数增加 JSON 记录**

## 1. 独立验收点名对象逐项分类

| 对象 | 分类 | 证据 |
|---|---|---|
| **Spawn Broodling（含 zerg_broodling 实体）** | ✅ 已实现 | `zerg_ability_spawn_broodling` + `zerg_broodling` 单位均在 JSON；`AbilitySystem` 有实现，`AllRacesSystemsTests` 有施放断言 |
| **Spider Mine** | ⚠️ 有接口但无真实效果 | 仅存在升级键 `terran_spider_mines`（`UpgradeKind.spiderMines` case + JSON 升级记录）；**无地雷实体、无布雷能力、无触发爆炸机制** |
| **Nuclear Missile / Nuke** | ⚠️ 有建筑壳但未实现 | `terran_nuclear_silo` 建筑与 `terran_ghost` 单位存在；**无核弹实体、无定位目标能力、无发射流程** |
| **Interceptor（拦截机）** | ❌ 未实现 | JSON 无记录、核心无机制；**连带后果：`protoss_carrier` 无任何武器**（忠实反映"航母伤害来自拦截机"，因此当前航母零输出） |
| **Scarab（甲虫）** | ❌ 未实现 | `protoss_reaver` 以直接地面武器替代（简化），无甲虫实体与弹射机制 |
| **Larva / Egg / Cocoon / Lurker Egg** | ❌ 未实现 | JSON 无记录；虫族单位**直接从孵化场/分种生产**，无幼虫产出限制、无孵化中间形态 |
| **单位变异（morph：Hydralisk→Lurker、Mutalisk→Guardian/Devourer）** | ❌ 未实现 | 全库 91 条记录**无任何 `morphFrom` 字段**；Lurker/Guardian/Devourer 作为独立单位直接生产（简化）。例外：攻城坦克 `siege_mode` 是唯一已实现的形态切换（有测试） |
| **建筑变异（Creep Colony → Sunken/Spore Colony）** | ❌ 未实现（简化） | 三种 colony 作为**独立建筑直接建造**（sunken requires 含 creep_colony 仅作前置门控），无变异流程 |

## 2. 审查中连带确认的其他缺口（与 RISK_REGISTER 对应）

| 机制 | 分类 | 说明 |
|---|---|---|
| Pylon 供能场 | ❌ 未实现（R-23 已登记） | 神族建筑放置不受水晶塔供能约束 |
| 菌毯动态生长 | ❌ 未实现（R-23 已登记） | 表现层有**静态**菌毯渲染；无逐 tick 蔓延机制 |
| 高低地视线阻挡 | ⚠️ 部分实现（R-23 已登记） | 已实现：高地视野加成、高地移动悬崖/坡道（Phase 4 测试）；未实现：高地对低地目标的视线遮挡 |
| Zerg 菌毯建筑前置 | ✅ 已实现 | Zerg 非基层建筑要求菌毯地基（creep col only 前置门控见上表，属简化） |

## 3. 不属于当前兼容范围（明确排除，不算缺口）

- 战役专属单位与变体（Infested Terran、Infested Command Center、Warrior/hero 单位等）——JSON 中无记录，按"对战版本"兼容范围排除。
- 原版地图 CHK 格式解析——当前使用自制无版权 JSON 地图格式（`Data/maps/`）。
- 战役剧情脚本与过场——当前战役为结构化关卡定义（`Data/campaigns/`）。

## 4. 结论与建议优先级

1. **影响种族玩法基础**（建议 Phase 9 优先）：Larva/孵化机制（虫族生产经济核心）、Pylon 供能（神族建造规则）、Interceptor（否则神族主力 Carrier 无输出）。
2. **影响对战深度**：单位/建筑变异、菌毯动态生长、高低地视线阻挡。
3. **战术补充**：Spider Mine 实体化、Nuke 完整流程、Scarab。
4. 本审计仅登记现状；**任何补齐都需要先扩展核心机制（Production/Morph 子系统），不能只加 JSON 记录**。

> 诚实声明：本文为静态核对 + 既有测试证据；"已实现"判定以 SharedCore 测试断言为准，未列出的机制不在本表范围。
