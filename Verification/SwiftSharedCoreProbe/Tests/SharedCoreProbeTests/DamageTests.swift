import XCTest
@testable import SharedCoreProbe

final class DamageTests: XCTestCase {
    func testNormalIsFullDamageAgainstAllSizes() {
        XCTAssertEqual(damage(base: 20, armor: 0, type: .normal, size: .small), 20)
        XCTAssertEqual(damage(base: 20, armor: 0, type: .normal, size: .large), 20)
    }

    func testExplosiveVsSmallIsHalf() {
        XCTAssertEqual(damage(base: 20, armor: 0, type: .explosive, size: .small), 10)
    }

    func testConcussiveVsLargeIsQuarter() {
        XCTAssertEqual(damage(base: 20, armor: 0, type: .concussive, size: .large), 5)
    }

    func testArmorAppliedBeforeSizeMultiplier() {
        // (20 - 10) * 50% = 5，若顺序颠倒则得 10，可验证公式顺序
        XCTAssertEqual(damage(base: 20, armor: 10, type: .explosive, size: .small), 5)
    }

    func testMinimumDamageIsHalf() {
        XCTAssertEqual(damage(base: 2, armor: 100, type: .normal, size: .small), 0.5)
    }

    func testDeterminism() {
        let a = damage(base: 13, armor: 3, type: .concussive, size: .medium)
        let b = damage(base: 13, armor: 3, type: .concussive, size: .medium)
        XCTAssertEqual(a, b)
    }
}
