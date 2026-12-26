import Foundation

// MARK: - 内容 JSON 传输对象（字段可选，缺省取合理默认值）

private struct WeaponDTO: Codable {
    let damage: Int
    let type: String
    let cooldownTicks: Int
    let range: Int
    let splashRadius: Int?
    let upgradeStep: Int?
}

private struct UnitDTO: Codable {
    let key: String
    let name: String
    let race: String?
    let isBuilding: Bool?
    let isWorker: Bool?
    let isMechanical: Bool?
    let isFlying: Bool?
    let isDetector: Bool?
    let permanentCloak: Bool?
    let supply: Int?
    let providesSupply: Int?
    let minerals: Int?
    let gas: Int?
    let buildTicks: Int?
    let hp: Int
    let armor: Int?
    let shields: Int?
    let size: String?
    let footprint: [Int]?
    let speed: Double?
    let sight: Int?
    let groundWeapon: WeaponDTO?
    let airWeapon: WeaponDTO?
    let producedAt: String?
    let requires: [String]?
    let abilities: [String]?
    let energyMax: Int?
    let cargoSlots: Int?
    let dropoff: Bool?
    let gasRefinery: Bool?
}

private struct UpgradeDTO: Codable {
    let key: String
    let name: String
    let race: String?
    let minerals: Int
    let gas: Int
    let researchTicks: Int
    let building: String
    let requires: [String]?
    let maxLevel: Int?
    let effect: String
}

private struct AbilityDTO: Codable {
    let key: String
    let name: String
    let energy: Int?
    let cooldownTicks: Int?
    let range: Int?
    let radius: Int?
    let durationTicks: Int?
    let requiredTech: String?
    let effect: String
    let hpCost: Int?
    let damage: Int?
}

private struct ContentFileDTO: Codable {
    let version: String?
    let source: String?
    let units: [UnitDTO]
    let upgrades: [UpgradeDTO]?
    let abilities: [AbilityDTO]?
}

/// 内容加载器：从 JSON 读取单位/建筑/升级/技能定义并做完整性与引用校验。
public enum ContentLoader {
    public static func load(from url: URL) throws -> ContentCatalog {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw DataError.fileNotFound(url.path)
        }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw DataError.readFailed(url.path)
        }
        return try load(from: data, sourceName: url.lastPathComponent)
    }

    /// 加载三族内容目录并合并为单一目录。各文件内部通过引用完整性校验，
    /// 合并时再检查跨文件 key 冲突。按固定文件名顺序加载以保证确定性。
    public static func loadAll(from directory: URL) throws -> ContentCatalog {
        let files = ["terran.json", "protoss.json", "zerg.json"]
        var units: [String: UnitDefinition] = [:]
        var upgrades: [String: UpgradeDefinition] = [:]
        var abilities: [String: AbilityDefinition] = [:]
        for file in files {
            let cat = try load(from: directory.appendingPathComponent(file))
            for (k, v) in cat.units {
                guard units[k] == nil else { throw ContentError.duplicateKey(k) }
                units[k] = v
            }
            for (k, v) in cat.upgrades {
                guard upgrades[k] == nil else { throw ContentError.duplicateKey(k) }
                upgrades[k] = v
            }
            for (k, v) in cat.abilities {
                guard abilities[k] == nil else { throw ContentError.duplicateKey(k) }
                abilities[k] = v
            }
        }
        return ContentCatalog(units: units, upgrades: upgrades, abilities: abilities)
    }

    public static func load(from data: Data, sourceName: String = "content") throws -> ContentCatalog {
        let dto: ContentFileDTO
        do {
            dto = try JSONDecoder().decode(ContentFileDTO.self, from: data)
        } catch {
            throw DataError.decodeFailed("\(sourceName): \(error)")
        }

        var units: [String: UnitDefinition] = [:]
        for u in dto.units {
            guard units[u.key] == nil else { throw ContentError.duplicateKey(u.key) }
            guard let race = Race(rawValue: u.race ?? "terran") else {
                throw ContentError.validationFailed("\(u.key) 未知种族: \(u.race ?? "")")
            }
            guard u.hp > 0 else { throw ContentError.invalidNumber("\(u.key).hp", u.hp) }
            let minerals = u.minerals ?? 0
            let gas = u.gas ?? 0
            let buildTicks = u.buildTicks ?? 0
            let armor = u.armor ?? 0
            let shields = u.shields ?? 0
            let supply = u.supply ?? 0
            let providesSupply = u.providesSupply ?? 0
            let sight = u.sight ?? 0
            let speed = u.speed ?? 0
            guard minerals >= 0, gas >= 0, buildTicks >= 0, armor >= 0, shields >= 0,
                  supply >= 0, providesSupply >= 0, sight >= 0, speed >= 0, speed.isFinite else {
                throw ContentError.validationFailed("\(u.key) 存在负数或非有限数值")
            }
            guard let size = UnitSize(rawValue: u.size ?? "small") else {
                throw ContentError.validationFailed("\(u.key) 未知体型: \(u.size ?? "")")
            }
            let fp = u.footprint ?? [1, 1]
            guard fp.count == 2, fp[0] > 0, fp[1] > 0 else {
                throw ContentError.validationFailed("\(u.key) footprint 非法")
            }
            let gw = try parseWeapon(u.groundWeapon, owner: u.key)
            let aw = try parseWeapon(u.airWeapon, owner: u.key)
            units[u.key] = UnitDefinition(
                key: u.key, race: race, name: u.name,
                isBuilding: u.isBuilding ?? false, isWorker: u.isWorker ?? false,
                isMechanical: u.isMechanical ?? false, isFlying: u.isFlying ?? false,
                isDetector: u.isDetector ?? false,
                isPermanentCloak: u.permanentCloak ?? false,
                supply: supply, providesSupply: providesSupply,
                minerals: minerals, gas: gas, buildTicks: buildTicks,
                hp: u.hp, armor: armor, shields: shields,
                size: size, footprint: Footprint(width: fp[0], height: fp[1]),
                speed: speed, sight: sight,
                groundWeapon: gw, airWeapon: aw,
                producedAt: u.producedAt,
                requires: u.requires ?? [], abilities: u.abilities ?? [],
                energyMax: u.energyMax ?? 0, cargoSlots: u.cargoSlots ?? 0,
                isResourceDropoff: u.dropoff ?? false,
                isGasRefinery: u.gasRefinery ?? false
            )
        }

        var upgrades: [String: UpgradeDefinition] = [:]
        for up in dto.upgrades ?? [] {
            guard upgrades[up.key] == nil else { throw ContentError.duplicateKey(up.key) }
            guard let race = Race(rawValue: up.race ?? "terran") else {
                throw ContentError.validationFailed("\(up.key) 未知种族")
            }
            guard let effect = UpgradeEffect(rawValue: up.effect) else {
                throw ContentError.validationFailed("\(up.key) 未知升级效果: \(up.effect)")
            }
            guard up.minerals >= 0, up.gas >= 0, up.researchTicks >= 0 else {
                throw ContentError.validationFailed("\(up.key) 研究成本非法")
            }
            let maxLevel = up.maxLevel ?? 1
            guard maxLevel > 0 else { throw ContentError.invalidNumber("\(up.key).maxLevel", maxLevel) }
            upgrades[up.key] = UpgradeDefinition(
                key: up.key, name: up.name, race: race,
                minerals: up.minerals, gas: up.gas, researchTicks: up.researchTicks,
                building: up.building, requires: up.requires ?? [],
                maxLevel: maxLevel, effect: effect
            )
        }

        var abilities: [String: AbilityDefinition] = [:]
        for ab in dto.abilities ?? [] {
            guard abilities[ab.key] == nil else { throw ContentError.duplicateKey(ab.key) }
            guard let effect = AbilityEffect(rawValue: ab.effect) else {
                throw ContentError.validationFailed("\(ab.key) 未知技能效果: \(ab.effect)")
            }
            let energy = ab.energy ?? 0
            let cooldown = ab.cooldownTicks ?? 0
            let range = ab.range ?? 0
            let radius = ab.radius ?? 0
            let duration = ab.durationTicks ?? 0
            let hpCost = ab.hpCost ?? 0
            let damage = ab.damage ?? 0
            guard energy >= 0, cooldown >= 0, range >= 0, radius >= 0,
                  duration >= 0, hpCost >= 0, damage >= 0 else {
                throw ContentError.validationFailed("\(ab.key) 技能数值非法")
            }
            abilities[ab.key] = AbilityDefinition(
                key: ab.key, name: ab.name, energy: energy, cooldownTicks: cooldown,
                range: range, radius: radius, durationTicks: duration,
                requiredTech: ab.requiredTech, effect: effect,
                hpCost: hpCost, damage: damage
            )
        }

        // 引用完整性校验
        for u in units.values {
            if let producer = u.producedAt, units[producer] == nil {
                throw ContentError.missingReference(u.key, producer)
            }
            for req in u.requires where units[req] == nil && upgrades[req] == nil {
                throw ContentError.missingReference(u.key, req)
            }
            for ab in u.abilities where abilities[ab] == nil {
                throw ContentError.missingReference(u.key, ab)
            }
        }
        for up in upgrades.values {
            guard units[up.building] != nil else {
                throw ContentError.missingReference(up.key, up.building)
            }
            for req in up.requires where units[req] == nil && upgrades[req] == nil {
                throw ContentError.missingReference(up.key, req)
            }
        }
        for ab in abilities.values {
            if let tech = ab.requiredTech, upgrades[tech] == nil {
                throw ContentError.missingReference(ab.key, tech)
            }
        }

        return ContentCatalog(units: units, upgrades: upgrades, abilities: abilities)
    }

    private static func parseWeapon(_ dto: WeaponDTO?, owner: String) throws -> WeaponSpec? {
        guard let dto = dto else { return nil }
        guard let type = DamageType(rawValue: dto.type) else {
            throw ContentError.validationFailed("\(owner) 未知伤害类型: \(dto.type)")
        }
        guard dto.damage > 0, dto.cooldownTicks > 0, dto.range > 0 else {
            throw ContentError.validationFailed("\(owner) 武器数值非法")
        }
        return WeaponSpec(damage: dto.damage, type: type,
                          cooldownTicks: dto.cooldownTicks, range: dto.range,
                          splashRadius: dto.splashRadius ?? 0,
                          upgradeStep: dto.upgradeStep ?? 1)
    }
}
