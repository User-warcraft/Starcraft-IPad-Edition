# Data/content/

- `terran.json`（32 单位/建筑、28 升级/科技、7 技能）、`protoss.json`（30/24/8）、`zerg.json`（29/27/7）：Brood War 三族数值表，来源与近似项见 `Documentation/PHASE3_DATA_SOURCES.md`。
- 加载入口：单族用 `ContentLoader.load(from: URL)`；三族对战用 `ContentLoader.loadAll(from: directory)` 合并为单一 `ContentCatalog`（按固定顺序 `terran.json` → `protoss.json` → `zerg.json` 加载，校验跨文件 key 冲突）。
- 加载器校验：唯一性、数值合法性、伤害类型/体型/效果枚举、producedAt/requires/abilities/building/requiredTech 引用完整性。
- 数据代码分离：`SharedCore` 不硬编码具体单位属性；实体通过 `typeKey` 关联本表。`dropoff` 标记交货建筑，`gasRefinery` 标记气体采集前置建筑。
- 时间单位：`tickHz = 30`（1 秒 = 30 tick）；成本/HP/护甲/射程均为整数，伤害与生命结算支持 0.5 点精度。
