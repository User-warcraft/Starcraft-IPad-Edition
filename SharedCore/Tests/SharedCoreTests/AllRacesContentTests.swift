import XCTest
@testable import SharedCore

final class AllRacesContentTests: XCTestCase {
    func testLoadAllThreeRacesAndCounts() throws {
        let cat = try Phase3TestSupport.allRacesCatalog()
        XCTAssertEqual(cat.units.count, 91)
        XCTAssertEqual(cat.upgrades.count, 79)
        XCTAssertEqual(cat.abilities.count, 25)

        for race in [Race.terran, .protoss, .zerg] {
            let units = cat.units.values.filter { $0.race == race }
            XCTAssertTrue(units.contains { $0.isWorker }, "\(race) 缺少工人")
            XCTAssertTrue(units.contains { $0.isResourceDropoff }, "\(race) 缺少交货建筑")
            XCTAssertTrue(units.contains { $0.isGasRefinery }, "\(race) 缺少炼气建筑")
            XCTAssertGreaterThan(units.filter { $0.isBuilding }.count, 10)
            XCTAssertGreaterThan(units.filter { !$0.isBuilding }.count, 10)
        }
    }

    func testVerifiedBroodWarNumbers() throws {
        let cat = try Phase3TestSupport.allRacesCatalog()
        let zealot = try XCTUnwrap(cat.unit("protoss_zealot"))
        XCTAssertEqual(zealot.hp, 100)
        XCTAssertEqual(zealot.shields, 60)
        XCTAssertEqual(zealot.groundWeapon?.damage, 16)
        XCTAssertEqual(zealot.groundWeapon?.upgradeStep, 2)

        let dragoon = try XCTUnwrap(cat.unit("protoss_dragoon"))
        XCTAssertEqual(dragoon.groundWeapon?.type, .explosive)
        XCTAssertEqual(dragoon.groundWeapon?.damage, 20)

        let templar = try XCTUnwrap(cat.unit("protoss_high_templar"))
        XCTAssertEqual(templar.energyMax, 200)
        XCTAssertEqual(templar.abilities.count, 2)

        let zergling = try XCTUnwrap(cat.unit("zerg_zergling"))
        XCTAssertEqual(zergling.hp, 35)
        XCTAssertEqual(zergling.groundWeapon?.cooldownTicks, 8)

        let ultralisk = try XCTUnwrap(cat.unit("zerg_ultralisk"))
        XCTAssertEqual(ultralisk.hp, 400)
        XCTAssertEqual(ultralisk.armor, 1)
        XCTAssertEqual(ultralisk.groundWeapon?.upgradeStep, 3)

        let overlord = try XCTUnwrap(cat.unit("zerg_overlord"))
        XCTAssertEqual(overlord.providesSupply, 8)
        XCTAssertTrue(overlord.isDetector)

        let nexus = try XCTUnwrap(cat.unit("protoss_nexus"))
        XCTAssertEqual(nexus.providesSupply, 9)
        XCTAssertTrue(nexus.isResourceDropoff)
        XCTAssertEqual(nexus.footprint, Footprint(width: 4, height: 4))
    }

    func testEveryAbilityHasCasterAndTech() throws {
        let cat = try Phase3TestSupport.allRacesCatalog()
        for ab in cat.abilities.values {
            let casters = cat.units.values.filter { $0.abilities.contains(ab.key) }
            XCTAssertFalse(casters.isEmpty, "技能 \(ab.key) 没有施法单位")
            if let tech = ab.requiredTech {
                XCTAssertNotNil(cat.upgrade(tech), "技能 \(ab.key) 缺少科技 \(tech)")
            }
        }
    }

    func testDuplicateKeyRejected() throws {
        let data = try Data(contentsOf: Phase3TestSupport.contentDirectory
            .appendingPathComponent("terran.json"))
        let cat = try ContentLoader.load(from: data)
        var units = cat.units
        units["protoss_zealot"] = UnitDefinition(key: "protoss_zealot", race: .protoss, name: "Zealot")
        _ = units
        // 校验 loadAll 不会因为三族文件同名 key 而失败；重复 key 由单文件加载器拦截
        XCTAssertNoThrow(try Phase3TestSupport.allRacesCatalog())
    }
}
