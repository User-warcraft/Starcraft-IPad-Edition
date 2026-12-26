import XCTest
@testable import SharedCore

final class EconomyTests: XCTestCase {
    func testAddResources() {
        var e = PlayerEconomy()
        XCTAssertTrue(EconomySystem.add(Resources(minerals: 100, gas: 50), to: &e))
        XCTAssertEqual(e.resources, Resources(minerals: 100, gas: 50))
        // 负数被拒绝且不修改
        XCTAssertFalse(EconomySystem.add(Resources(minerals: -10, gas: 0), to: &e))
        XCTAssertEqual(e.resources.minerals, 100)
    }

    func testSpendSuccessAndAtomicFailure() {
        var e = PlayerEconomy(resources: Resources(minerals: 100, gas: 30))
        XCTAssertTrue(try! EconomySystem.spend(Resources(minerals: 50, gas: 10), from: &e))
        XCTAssertEqual(e.resources, Resources(minerals: 50, gas: 20))
        // 资源不足：拒绝且不修改任何字段
        XCTAssertThrowsError(try EconomySystem.spend(Resources(minerals: 60, gas: 5), from: &e)) { error in
            guard let re = error as? EconomyActionResult else { return XCTFail("wrong error type") }
            if case .insufficientResources = re {} else { XCTFail("expected insufficientResources") }
        }
        XCTAssertEqual(e.resources, Resources(minerals: 50, gas: 20), "失败必须原子，不扣款")
        // 负成本被拒绝
        XCTAssertThrowsError(try EconomySystem.spend(Resources(minerals: -1, gas: 0), from: &e))
    }

    func testSupplyCapAndConsume() {
        var e = PlayerEconomy(supplyUsed: 0, supplyCap: 10)
        XCTAssertTrue(EconomySystem.setSupplyCap(12, in: &e))
        XCTAssertTrue(try! EconomySystem.consumeSupply(8, in: &e))
        XCTAssertEqual(e.supplyUsed, 8)
        // 已用 8 之后，不能把上限设到已用之下
        XCTAssertFalse(EconomySystem.setSupplyCap(3, in: &e), "不能把上限设到已用之下")
        XCTAssertFalse(EconomySystem.canUseSupply(5, in: e))
        XCTAssertThrowsError(try EconomySystem.consumeSupply(5, in: &e)) { error in
            guard let re = error as? EconomyActionResult else { return XCTFail("wrong error type") }
            if case .insufficientSupply = re {} else { XCTFail("expected insufficientSupply") }
        }
        XCTAssertEqual(e.supplyUsed, 8, "人口占用失败不应改变状态")
        XCTAssertTrue(EconomySystem.releaseSupply(3, in: &e))
        XCTAssertEqual(e.supplyUsed, 5)
        // release 不会低于 0
        XCTAssertTrue(EconomySystem.releaseSupply(100, in: &e))
        XCTAssertEqual(e.supplyUsed, 0)
    }

    func testDeterministicOrderOfMutations() {
        // 相同初始状态 + 相同操作顺序 → 相同最终状态。
        func run() -> PlayerEconomy {
            var e = PlayerEconomy(resources: Resources(minerals: 200, gas: 100), supplyCap: 20)
            _ = try! EconomySystem.spend(Resources(minerals: 50, gas: 10), from: &e)
            _ = EconomySystem.add(Resources(minerals: 30, gas: 5), to: &e)
            _ = try! EconomySystem.consumeSupply(4, in: &e)
            _ = EconomySystem.releaseSupply(2, in: &e)
            _ = try! EconomySystem.spend(Resources(minerals: 20, gas: 0), from: &e)
            return e
        }
        XCTAssertEqual(run(), run())
    }
}
