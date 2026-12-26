import XCTest
@testable import SharedCore

final class Phase3ContentTests: XCTestCase {
    func testLoadTerranCatalog() throws {
        let catalog = try Phase3TestSupport.catalog()
        XCTAssertEqual(catalog.units.count, 32)
        XCTAssertEqual(catalog.upgrades.count, 28)
        XCTAssertEqual(catalog.abilities.count, 9)

        let scv = try XCTUnwrap(catalog.unit("terran_scv"))
        XCTAssertEqual(scv.minerals, 50)
        XCTAssertEqual(scv.gas, 0)
        XCTAssertEqual(scv.hp, 60)
        XCTAssertTrue(scv.isWorker)

        let marine = try XCTUnwrap(catalog.unit("terran_marine"))
        XCTAssertEqual(marine.groundWeapon?.damage, 6)
        XCTAssertEqual(marine.groundWeapon?.type, .normal)
        XCTAssertEqual(marine.groundWeapon?.cooldownTicks, 15)
        XCTAssertEqual(marine.groundWeapon?.range, 4)

        let tank = try XCTUnwrap(catalog.unit("terran_siege_tank"))
        XCTAssertEqual(tank.groundWeapon?.type, .explosive)
        XCTAssertEqual(tank.groundWeapon?.damage, 30)

        let siege = try XCTUnwrap(catalog.unit("terran_siege_tank_siege"))
        XCTAssertEqual(siege.groundWeapon?.damage, 70)
        XCTAssertEqual(siege.groundWeapon?.range, 12)

        let cc = try XCTUnwrap(catalog.unit("terran_command_center"))
        XCTAssertEqual(cc.providesSupply, 10)
        let depot = try XCTUnwrap(catalog.unit("terran_supply_depot"))
        XCTAssertEqual(depot.providesSupply, 8)
    }

    func testContentLoaderRejectsMissingReference() {
        let json = """
        {"units":[{"key":"a","name":"A","hp":10,"producedAt":"ghost_builder"}]}
        """
        XCTAssertThrowsError(try ContentLoader.load(from: Data(json.utf8))) { error in
            guard case ContentError.missingReference = error else {
                return XCTFail("expected missingReference, got \(error)")
            }
        }
    }

    func testContentLoaderRejectsDuplicateKey() {
        let json = """
        {"units":[{"key":"a","name":"A","hp":10},{"key":"a","name":"A2","hp":20}]}
        """
        XCTAssertThrowsError(try ContentLoader.load(from: Data(json.utf8))) { error in
            guard case ContentError.duplicateKey = error else {
                return XCTFail("expected duplicateKey, got \(error)")
            }
        }
    }

    func testDamageTypeMatrix() {
        XCTAssertEqual(DamageType.concussive.multiplier(vs: .small), 1.0)
        XCTAssertEqual(DamageType.concussive.multiplier(vs: .medium), 0.5)
        XCTAssertEqual(DamageType.concussive.multiplier(vs: .large), 0.25)
        XCTAssertEqual(DamageType.explosive.multiplier(vs: .small), 0.5)
        XCTAssertEqual(DamageType.explosive.multiplier(vs: .medium), 0.75)
        XCTAssertEqual(DamageType.explosive.multiplier(vs: .large), 1.0)
        XCTAssertEqual(DamageType.normal.multiplier(vs: .small), 1.0)
        XCTAssertEqual(DamageType.normal.multiplier(vs: .large), 1.0)
    }

    func testDamageOrderArmorBeforeMultiplierAndMinimumHalf() {
        // Concussive 10 对 Large(0 护甲) = 2.5
        let r1 = DamageRules.apply(rawDamage: 10, type: .concussive,
                                   targetSize: .large, armor: 0, shields: 0)
        XCTAssertEqual(r1.hpLost, 2.5)
        // 先减护甲再乘倍率：(10-2)*0.25 = 2.0
        let r2 = DamageRules.apply(rawDamage: 10, type: .concussive,
                                   targetSize: .large, armor: 2, shields: 0)
        XCTAssertEqual(r2.hpLost, 2.0)
        // 半点伤害规则
        let r3 = DamageRules.apply(rawDamage: 1, type: .concussive,
                                   targetSize: .large, armor: 3, shields: 0)
        XCTAssertEqual(r3.hpLost, 0.5)
    }

    func testShieldsAlwaysTakeFullDamageAndMatrixFirst() {
        // 护盾无视体型倍率：Explosive 20 对 Small(护盾 25) = 20 全打护盾
        let r1 = DamageRules.apply(rawDamage: 20, type: .explosive,
                                   targetSize: .small, armor: 0, shields: 25)
        XCTAssertEqual(r1.shieldsAbsorbed, 20)
        XCTAssertEqual(r1.hpLost, 0)
        // 护盾不足时剩余打到 HP 并吃体型倍率：(20-10)*0.5 = 5
        let r2 = DamageRules.apply(rawDamage: 20, type: .explosive,
                                   targetSize: .small, armor: 0, shields: 10)
        XCTAssertEqual(r2.shieldsAbsorbed, 10)
        XCTAssertEqual(r2.hpLost, 5.0)
        // Defensive Matrix 优先吸收，全类型 100%
        let r3 = DamageRules.apply(rawDamage: 30, type: .concussive,
                                   targetSize: .large, armor: 5, shields: 50,
                                   matrixShield: 250)
        XCTAssertEqual(r3.matrixAbsorbed, 30)
        XCTAssertEqual(r3.shieldsAbsorbed, 0)
        XCTAssertEqual(r3.hpLost, 0)
    }
}
