import XCTest
import GameCore
import Finance
import Businesses
import Ventures
@testable import Simulation

final class VentureTrustTests: XCTestCase {
    private let computer = OwnerRef.player("cp-NO-1")
    private let anna = OwnerRef.player("anna")

    private func game() throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 5)
        e.update { s, _, _ in
            Ledger.move(&s, 5_000_000, why: "Test funds")
            var market = s.marketWorld
            market.computerCash["cp-NO-1"] = 500_000
            s.marketWorld = market
        }
        return e
    }

    private func put(_ e: inout GameEngine, holders: [(OwnerRef, Int)]) {
        e.update { s, _, _ in
            var world = s.ventureWorld
            let table = VentureCapTable(holdings: holders.map { VentureHolding(owner: $0.0, shares: $0.1) })
            world.ventures.append(Venture(id: VentureID(rawValue: 1), name: "Test Ventures", homeCountry: "NO", cash: 100_000, capTable: table, foundedWeek: 0))
            world.nextID = 2
            world.seeded = true
            s.ventureWorld = world
        }
    }

    func testBuyingBelowBookAndSellingAboveBookIsRefused() throws {
        var e = try game()
        put(&e, holders: [(computer, 100_000)])
        let before = e.state.cash
        XCTAssertFalse(e.buyVentureShares(ventureID: 1, shares: 100_000, pricePerShare: 0.5).isDone)
        XCTAssertFalse(e.buyVentureShares(ventureID: 1, shares: 100_000, pricePerShare: 1.0).isDone)
        XCTAssertEqual(e.state.cash, before, accuracy: 0.01)
        XCTAssertTrue(e.buyVentureShares(ventureID: 1, shares: 100_000, pricePerShare: 1.05).isDone)
        XCTAssertFalse(e.sellVentureShares(ventureID: 1, shares: 100_000, pricePerShare: 2.0).isDone)
        XCTAssertFalse(e.sellVentureShares(ventureID: 1, shares: 100_000, pricePerShare: 1.0).isDone)
        XCTAssertTrue(e.sellVentureShares(ventureID: 1, shares: 100_000, pricePerShare: 0.95).isDone)
        XCTAssertEqual(e.state.cash, before - 10_000, accuracy: 0.01)
    }

    func testAMajorityHolderCannotSellAnAssetToItselfBelowBook() throws {
        let venture = VentureFixture.founded()
        let book = try XCTUnwrap(venture.holding(VentureFixture.building)).bookValue
        XCTAssertEqual(run(venture, .sellAsset(asset: VentureFixture.building, buyer: VentureFixture.anna, price: 0)).failureValue, .belowBookValue)
        let executed = unwrap(run(venture, .sellAsset(asset: VentureFixture.building, buyer: VentureFixture.anna, price: book)))
        XCTAssertEqual(executed.venture.cash, venture.cash + book, accuracy: 0.001)
    }

    private func run(_ venture: Venture, _ decision: VentureDecision) -> Result<VentureOutcome, VentureError> {
        switch VentureVoting.propose(venture: venture, by: VentureFixture.anna, decision: decision) {
        case .failure(let error): return .failure(error)
        case .success(let proposed): return VentureDecisions.execute(venture: proposed.venture, proposalID: proposed.venture.proposals.last?.id ?? 0)
        }
    }

    func testABusinessCannotLeaveForLessThanItsBookValue() throws {
        let venture = VentureFixture.founded()
        let business = VentureBusiness(id: 7, assets: [VentureAsset(ref: AssetRef(kind: .building, id: 7), bookValue: 20_000)])
        let moved = unwrap(run(venture, .moveBusinessIn(business: business, from: VentureFixture.anna)))
        XCTAssertEqual(run(moved.venture, .moveBusinessOut(businessID: 7, to: VentureFixture.anna, price: 0)).failureValue, .belowBookValue)
        XCTAssertNotNil(try? run(moved.venture, .moveBusinessOut(businessID: 7, to: VentureFixture.anna, price: 20_000)).get())
    }

    func testABusinessAtAnInflatedBookValueCannotDiluteThePartners() throws {
        let venture = VentureFixture.founded()
        let inflated = VentureBusiness(id: 99, assets: [VentureAsset(ref: AssetRef(kind: .building, id: 99), bookValue: 5_000_000)])
        XCTAssertEqual(run(venture, .moveBusinessIn(business: inflated, from: VentureFixture.anna)).failureValue, .issueTooLarge)
        XCTAssertGreaterThan(venture.capTable.fraction(of: VentureFixture.ben), 0.3)
    }
}

private extension Result {
    var failureValue: Failure? {
        if case .failure(let e) = self { return e }
        return nil
    }
}
