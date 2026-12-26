# Data/ — 游戏数据（数据与代码分离）

本目录存放所有游戏配置数据。SharedCore 通过 `DataLoader` 从 JSON 读取，**禁止把单位属性硬编码进模拟器**。

## 当前文件（Phase 1）
- `game_config.json` — 模拟配置：tickHz（固定步长基准）、地图尺寸。字段与 `GameConfiguration` 对应。
- `players.json` — 玩家/阵营初始定义。字段与 `Player` 对应。

## 约定
- 字段命名使用 camelCase，与 Swift Codable 属性一致。
- 新增数据文件必须配套：① SharedCore 中的 Codable DTO；② 校验规则；③ XCTest 加载与错误用例。
- Phase 2+ 将在此增加 units.json / buildings.json / weapons.json 等（用 typeKey 外键关联实体）。
- 本目录**不含任何原版游戏素材或数据**，全部为占位/自造数据。
