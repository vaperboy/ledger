import XCTest
import GameCore
@testable import Ventures

final class VentureFoundingTests: XCTestCase {
    func testSharesFollowContributedValueAndTotalIsExact() {
        let venture = VentureFixture.founded()
        XCTAssertEqual(venture.capTable.totalShares, 100_000)
        XCTAssertEqual(venture.capTable.shares(of: VentureFixture.anna), 60_000)
        XCTAssertEqual(venture.capTable.shares(of: VentureFixture.ben), 40_000)
        XCTAssertEqual(venture.cash, 70_000)
        XCTAssertEqual(venture.bookValue, 100_000)
        XCTAssertEqual(venture.bookValuePerShare, 1, accuracy: 1e-9)
        XCTAssertEqual(venture.status, .active)
        XCTAssertEqual(venture.foundedWeek, 3)
        XCTAssertEqual(venture.homeCountry, "NO")
    }

    func testFoundingMovesCashAndAssetsToTheVentureAccount() {
        let id = VentureFixture.id
        let outcome = unwrap(VentureFounding.found(id: id, name: "X", homeCountry: "NO", week: 1, contributions: [
            VentureContribution(owner: VentureFixture.anna, cash: 5_000),
            VentureContribution(owner: VentureFixture.ben, assets: [VentureAsset(ref: VentureFixture.machine, bookValue: 5_000)])
        ]))
        let moves = moneyMoves(outcome.effects)
        XCTAssertEqual(moves, [VentureMove(from: VentureFixture.anna, to: .venture(7), amount: 5_000, category: .capitalContribution)])
        XCTAssertTrue(outcome.effects.contains(.assetsTransferred(VentureAssetTransfer(assets: [VentureFixture.machine], from: VentureFixture.ben, to: .venture(7)))))
        XCTAssertEqual(outcome.venture.capTable.totalShares, VentureFounding.defaultShareCount)
        XCTAssertEqual(outcome.venture.capTable.shares(of: VentureFixture.anna), 500_000)
    }

    func testOddSplitStillSumsToTotalShares() {
        let outcome = unwrap(VentureFounding.found(id: VentureFixture.id, name: "Thirds", homeCountry: "SE", week: 1, contributions: [
            VentureContribution(owner: VentureFixture.anna, cash: 1_000),
            VentureContribution(owner: VentureFixture.ben, cash: 1_000),
            VentureContribution(owner: VentureFixture.cleo, cash: 1_000)
        ]))
        XCTAssertEqual(outcome.venture.capTable.totalShares, 1_000_000)
        XCTAssertEqual(Set(outcome.venture.capTable.holdings.map(\.shares)), [333_334, 333_333])
    }

    func testRejectsBadFoundings() {
        let id = VentureFixture.id
        let anna = VentureFixture.anna
        XCTAssertEqual(failure(VentureFounding.found(id: id, name: "", homeCountry: "NO", week: 1, contributions: [VentureContribution(owner: anna, cash: 1)])), .emptyName)
        XCTAssertEqual(failure(VentureFounding.found(id: id, name: "X", homeCountry: "NO", week: 1, contributions: [])), .noContributions)
        XCTAssertEqual(failure(VentureFounding.found(id: id, name: "X", homeCountry: "NO", week: 1, contributions: [VentureContribution(owner: anna)])), .invalidAmount)
        XCTAssertEqual(failure(VentureFounding.found(id: id, name: "X", homeCountry: "NO", week: 1, contributions: [VentureContribution(owner: anna, cash: 1), VentureContribution(owner: anna, cash: 1)])), .duplicateOwner)
        let shared = VentureAsset(ref: VentureFixture.building, bookValue: 10)
        XCTAssertEqual(failure(VentureFounding.found(id: id, name: "X", homeCountry: "NO", week: 1, contributions: [VentureContribution(owner: anna, assets: [shared]), VentureContribution(owner: VentureFixture.ben, assets: [shared])])), .duplicateAsset)
        XCTAssertEqual(failure(VentureFounding.found(id: id, name: "X", homeCountry: "NO", week: 1, contributions: [VentureContribution(owner: .venture(7), cash: 1)])), .selfDealing)
        XCTAssertEqual(failure(VentureFounding.found(id: id, name: "X", homeCountry: "NO", week: 1, contributions: [VentureContribution(owner: anna, cash: 1_000_000), VentureContribution(owner: VentureFixture.ben, cash: 0.01)], totalShares: 1_000)), .contributionTooSmall)
    }

    func testBusinessMovedInAtFoundingIsGroupedAndStaffContractsTravel() {
        let business = [VentureAsset(ref: VentureFixture.building, bookValue: 50_000), VentureAsset(ref: VentureFixture.contract, bookValue: 0)]
        let outcome = unwrap(VentureFounding.found(id: VentureFixture.id, name: "Cafe Co", homeCountry: "NO", week: 1, contributions: [VentureContribution(owner: VentureFixture.anna, assets: business, businessID: 9)]))
        XCTAssertEqual(outcome.venture.business(9).count, 2)
        XCTAssertTrue(outcome.venture.business(9).contains { $0.ref == VentureFixture.contract })
    }

    func testCapTableBasics() {
        var table = VentureCapTable(holdings: [VentureHolding(owner: VentureFixture.anna, shares: 10), VentureHolding(owner: VentureFixture.ben, shares: 10)])
        XCTAssertEqual(table.largestHolder, VentureFixture.anna)
        table.add(1, to: VentureFixture.ben)
        XCTAssertEqual(table.largestHolder, VentureFixture.ben)
        XCTAssertFalse(table.remove(50, from: VentureFixture.anna))
        XCTAssertTrue(table.remove(10, from: VentureFixture.anna))
        XCTAssertEqual(table.holdings.count, 1)
        XCTAssertEqual(table.fraction(of: VentureFixture.ben), 1, accuracy: 1e-9)
    }

    func testCentSplitIsExactAndHandlesHugeValues() {
        XCTAssertEqual(VentureCents.split(total: 100, weights: [1, 1, 1]), [34, 33, 33])
        let big = VentureCents.split(total: 9_000_000_000_000, weights: [7_000_000, 3_000_000, 1])
        XCTAssertEqual(big.reduce(0, +), 9_000_000_000_000)
        XCTAssertEqual(VentureCents.split(total: 5, weights: [0, 0]), [0, 0])
    }

    func testVentureRoundTripsThroughCodable() throws {
        let venture = VentureFixture.founded()
        let data = try JSONEncoder().encode(venture)
        XCTAssertEqual(try JSONDecoder().decode(Venture.self, from: data), venture)
    }
}
