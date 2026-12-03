import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Simulation

final class SupplyOffersTests: XCTestCase {
    private func listing(_ id: String, trade: String = "wholesale", line: String = "food") -> SupplyListing {
        SupplyListing(id: id, ownerID: "owner-\(id)", ownerName: "Name \(id)", profileCode: "P-\(id)", companyName: "Co \(id)", tradeID: trade, tradeName: trade.capitalized,
                      city: "Leeds", region: "North", lineID: line, lineName: "Stock", unitFactor: 1, capacityPerWeek: 300, leadDays: 2, minOrder: 10, termsDays: 14,
                      linkKey: "key-\(id)", record: DeliveryRecord(weeksTrading: 20, ordersTotal: 40, ordersOnTime: 39, unitsPromised: 800, unitsDelivered: 790, cleanWeeks: 12, lifetimeUnits: 790),
                      country: "UK")
    }

    private func engine() throws -> (GameEngine, Int) {
        var e = try ChainsTests.engine("UK", seed: 777)
        let id = ChainsTests.start(&e, "grocery")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            s.companies[i].set("lastW", .object(["cogs": .number(4000), "units": .number(100), "cap": .number(200)]))
        }
        return (e, id)
    }

    private func advance(_ e: inout GameEngine, weeks: Int) {
        e.update { s, _, _ in
            for _ in 0..<weeks { s.week += 1; SupplyOffers.weekly(&s) }
        }
    }

    func testOfferCounterAcceptThenTheContractIsSignedOnTheAgreedTerms() throws {
        var (e, id) = try engine()
        let l = listing("a")
        XCTAssertEqual(e.sendSupplyOffer(id: "req-1", companyID: id, listing: l, units: 30, unitFactor: 0.9, weeks: 8), .applied)
        XCTAssertEqual(e.supplyOffers(companyID: id).map { $0.status }, [.sent])
        XCTAssertNotNil(e.openSupplyOffer(companyID: id, lineID: "food", listingID: "a"))
        XCTAssertFalse(e.signAcceptedSupplyOffer(offerID: "req-1", contractID: "C1", listing: l, startDay: 0, weeklyMarketSpend: 100_000), "nothing is signed before the supplier answers")
        XCTAssertTrue(e.playerSupplyContracts.isEmpty)

        XCTAssertEqual(e.recordSupplyAnswer(id: "req-1", status: .countered, counter: SupplyOffers.Counter(unitFactor: 1.0, units: 20, weeks: 6)), .applied)
        let countered = try XCTUnwrap(e.supplyOffers(companyID: id).first)
        XCTAssertEqual(countered.status, .countered)
        XCTAssertEqual(countered.counter, SupplyOffers.Counter(unitFactor: 1.0, units: 20, weeks: 6))
        XCTAssertEqual(countered.units, 30, "the ask stays until the buyer takes the counter")
        XCTAssertNotNil(e.openSupplyOffer(companyID: id, lineID: "food", listingID: "a"))

        let accepted = try XCTUnwrap(e.acceptSupplyCounter(id: "req-1"))
        XCTAssertEqual(accepted.status, .accepted)
        XCTAssertEqual(accepted.units, 20)
        XCTAssertEqual(accepted.weeks, 6)
        XCTAssertEqual(accepted.unitFactor, 1.0)
        XCTAssertNil(accepted.counter)
        XCTAssertNil(e.openSupplyOffer(companyID: id, lineID: "food", listingID: "a"))

        let today = e.state.week * 7
        XCTAssertTrue(e.signAcceptedSupplyOffer(offerID: "req-1", contractID: "C1", listing: l, startDay: today, weeklyMarketSpend: 100_000))
        let c = try XCTUnwrap(PlayerSupply.contract(e.state, buyer: id, line: "food"))
        XCTAssertEqual(c.base.unitsPerWeek, 20)
        XCTAssertEqual(c.base.unitFactor, 1.0)
        XCTAssertEqual(c.base.endDay, today + 6 * 7)
        XCTAssertEqual(c.base.supplierName, "Co a")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testAnAcceptedOfferWithoutACounterKeepsTheAsk() throws {
        var (e, id) = try engine()
        let l = listing("a")
        XCTAssertEqual(e.sendSupplyOffer(id: "req-1", companyID: id, listing: l, units: 40, unitFactor: 1.1, weeks: 12), .applied)
        XCTAssertEqual(e.recordSupplyAnswer(id: "req-1", status: .accepted), .applied)
        XCTAssertTrue(e.signAcceptedSupplyOffer(offerID: "req-1", contractID: "C1", listing: l, startDay: 0, weeklyMarketSpend: 100_000))
        let c = try XCTUnwrap(PlayerSupply.contract(e.state, buyer: id, line: "food"))
        XCTAssertEqual(c.base.unitsPerWeek, 40)
        XCTAssertEqual(c.base.unitFactor, 1.1)
        XCTAssertEqual(c.base.endDay, 12 * 7)
    }

    func testADeclinedOfferOrDeclinedCounterSignsNothingAndFreesTheSlot() throws {
        var (e, id) = try engine()
        let l = listing("a")
        XCTAssertEqual(e.sendSupplyOffer(id: "req-1", companyID: id, listing: l, units: 30, unitFactor: 1, weeks: 8), .applied)
        XCTAssertEqual(e.recordSupplyAnswer(id: "req-1", status: .declined), .applied)
        XCTAssertEqual(e.supplyOffers(companyID: id).first?.status, .declined)
        XCTAssertEqual(e.recordSupplyAnswer(id: "req-1", status: .accepted), .unchanged, "an answered offer cannot be answered again")
        XCTAssertFalse(e.signAcceptedSupplyOffer(offerID: "req-1", contractID: "C1", listing: l, startDay: 0, weeklyMarketSpend: 100_000))
        XCTAssertEqual(e.sendSupplyOffer(id: "req-2", companyID: id, listing: l, units: 30, unitFactor: 1, weeks: 8), .applied)
        XCTAssertEqual(e.recordSupplyAnswer(id: "req-2", status: .countered, counter: SupplyOffers.Counter(unitFactor: 1.3, units: 30, weeks: 8)), .applied)
        XCTAssertEqual(e.declineSupplyCounter(id: "req-2"), .applied)
        XCTAssertEqual(e.supplyOffers(companyID: id).map { $0.status }, [.declined, .declined])
        XCTAssertNil(e.acceptSupplyCounter(id: "req-2"))
        XCTAssertTrue(e.playerSupplyContracts.isEmpty)
    }

    func testOnlyOneOpenOfferPerLineAndSupplier() throws {
        var (e, id) = try engine()
        XCTAssertEqual(e.sendSupplyOffer(id: "req-1", companyID: id, listing: listing("a"), units: 30, unitFactor: 1, weeks: 8), .applied)
        XCTAssertEqual(e.sendSupplyOffer(id: "req-2", companyID: id, listing: listing("a"), units: 40, unitFactor: 1, weeks: 8), .refused("This supplier already has an open offer for that line."))
        XCTAssertEqual(e.sendSupplyOffer(id: "req-1", companyID: id, listing: listing("b"), units: 30, unitFactor: 1, weeks: 8), .refused("That offer was already sent."))
        XCTAssertEqual(e.sendSupplyOffer(id: "req-3", companyID: id, listing: listing("b"), units: 30, unitFactor: 1, weeks: 8), .applied, "another supplier is a separate offer")
        XCTAssertEqual(e.supplyOffers(companyID: id).count, 2)
    }

    func testPriceUnitsAndWeeksStayInBounds() throws {
        var (e, id) = try engine()
        let l = listing("a")
        XCTAssertTrue(e.sendSupplyOffer(id: "r1", companyID: id, listing: l, units: 30, unitFactor: 0.4, weeks: 8).isRefused)
        XCTAssertTrue(e.sendSupplyOffer(id: "r2", companyID: id, listing: l, units: 30, unitFactor: 2.1, weeks: 8).isRefused)
        XCTAssertTrue(e.sendSupplyOffer(id: "r3", companyID: id, listing: l, units: 30, unitFactor: .nan, weeks: 8).isRefused)
        XCTAssertTrue(e.sendSupplyOffer(id: "r4", companyID: id, listing: l, units: 30, unitFactor: 1, weeks: 0).isRefused)
        XCTAssertTrue(e.sendSupplyOffer(id: "r5", companyID: id, listing: l, units: 30, unitFactor: 1, weeks: 53).isRefused)
        XCTAssertTrue(e.sendSupplyOffer(id: "r6", companyID: id, listing: l, units: 5, unitFactor: 1, weeks: 8).isRefused, "below the supplier's minimum order")
        XCTAssertTrue(e.sendSupplyOffer(id: "r7", companyID: id, listing: l, units: 501, unitFactor: 1, weeks: 8).isRefused)
        XCTAssertTrue(e.supplyOffers(companyID: id).isEmpty)
        XCTAssertEqual(e.sendSupplyOffer(id: "r8", companyID: id, listing: l, units: 30, unitFactor: 0.5, weeks: 52), .applied)
        XCTAssertEqual(e.recordSupplyAnswer(id: "r8", status: .countered, counter: SupplyOffers.Counter(unitFactor: 3, units: 30, weeks: 8)), .unchanged)
        XCTAssertEqual(e.recordSupplyAnswer(id: "r8", status: .countered), .unchanged)
    }

    func testAnOfferNeedsAnOpenBuyerAndAListingThatCanSupplyIt() throws {
        var (e, id) = try engine()
        XCTAssertTrue(e.sendSupplyOffer(id: "r1", companyID: id, listing: listing("w", trade: "carrepair", line: "food"), units: 30, unitFactor: 1, weeks: 8).isRefused)
        var stopped = listing("s")
        stopped.stopped = true
        XCTAssertTrue(e.sendSupplyOffer(id: "r2", companyID: id, listing: stopped, units: 30, unitFactor: 1, weeks: 8).isRefused)
        var paused = listing("p")
        paused.paused = true
        XCTAssertTrue(e.sendSupplyOffer(id: "r3", companyID: id, listing: paused, units: 30, unitFactor: 1, weeks: 8).isRefused)
        XCTAssertTrue(e.sendSupplyOffer(id: "r4", companyID: 99_999, listing: listing("a"), units: 30, unitFactor: 1, weeks: 8).isRefused)
        XCTAssertTrue(e.supplyOffers(companyID: id).isEmpty)
    }

    func testUnansweredOffersExpireAndOldOnesAreForgotten() throws {
        var (e, id) = try engine()
        XCTAssertEqual(e.sendSupplyOffer(id: "r1", companyID: id, listing: listing("a"), units: 30, unitFactor: 1, weeks: 8), .applied)
        advance(&e, weeks: SupplyOffers.offerWeeks - 1)
        XCTAssertEqual(e.supplyOffers(companyID: id).first?.status, .sent)
        advance(&e, weeks: 1)
        XCTAssertEqual(e.supplyOffers(companyID: id).first?.status, .expired)
        XCTAssertNil(e.openSupplyOffer(companyID: id, lineID: "food", listingID: "a"))
        XCTAssertEqual(e.recordSupplyAnswer(id: "r1", status: .accepted), .unchanged, "a late answer to an expired offer changes nothing")
        XCTAssertEqual(e.sendSupplyOffer(id: "r2", companyID: id, listing: listing("a"), units: 30, unitFactor: 1, weeks: 8), .applied, "an expired offer no longer blocks the supplier")
        advance(&e, weeks: SupplyOffers.keepWeeks + SupplyOffers.offerWeeks + 1)
        XCTAssertTrue(e.supplyOffers(companyID: id).isEmpty)
        XCTAssertNil(e.state.rest["sofr"])
    }

    func testACounteredOfferAlsoExpiresIfTheBuyerNeverTakesIt() throws {
        var (e, id) = try engine()
        XCTAssertEqual(e.sendSupplyOffer(id: "r1", companyID: id, listing: listing("a"), units: 30, unitFactor: 1, weeks: 8), .applied)
        XCTAssertEqual(e.recordSupplyAnswer(id: "r1", status: .countered, counter: SupplyOffers.Counter(unitFactor: 1.2, units: 30, weeks: 8)), .applied)
        advance(&e, weeks: SupplyOffers.offerWeeks)
        XCTAssertEqual(e.supplyOffers(companyID: id).first?.status, .expired)
        XCTAssertNil(e.acceptSupplyCounter(id: "r1"))
    }

    func testWantsArePostedOneOpenPerLineWithdrawnAndFilledWhenASupplierIsSigned() throws {
        var (e, id) = try engine()
        XCTAssertEqual(e.postSupplyWant(id: "w1", companyID: id, lineID: "food", units: 50, weeks: 12), .applied)
        XCTAssertEqual(e.postSupplyWant(id: "w2", companyID: id, lineID: "food", units: 60, weeks: 12), .refused("This line already has an open request."))
        XCTAssertEqual(e.postSupplyWant(id: "w3", companyID: id, lineID: "power", units: 60, weeks: 12), .refused("That company does not buy this."))
        XCTAssertTrue(e.postSupplyWant(id: "w4", companyID: id, lineID: "food", units: 0, weeks: 12).isRefused)
        XCTAssertEqual(e.supplyWants(companyID: id).map { $0.status }, [.open])
        XCTAssertEqual(e.withdrawSupplyWant(id: "w1"), .applied)
        XCTAssertEqual(e.supplyWants(companyID: id).first?.status, .withdrawn)
        XCTAssertEqual(e.withdrawSupplyWant(id: "w1"), .unchanged)
        XCTAssertEqual(e.postSupplyWant(id: "w5", companyID: id, lineID: "food", units: 50, weeks: 12), .applied)

        let l = listing("a")
        XCTAssertEqual(e.sendSupplyOffer(id: "r1", companyID: id, listing: l, units: 30, unitFactor: 1, weeks: 8), .applied)
        XCTAssertEqual(e.recordSupplyAnswer(id: "r1", status: .accepted), .applied)
        XCTAssertTrue(e.signAcceptedSupplyOffer(offerID: "r1", contractID: "C1", listing: l, startDay: 0, weeklyMarketSpend: 100_000))
        XCTAssertEqual(e.supplyWants(companyID: id).map { $0.status }, [.withdrawn, .filled], "the open request closes once the line has its supplier")
    }

    func testWantsExpire() throws {
        var (e, id) = try engine()
        XCTAssertEqual(e.postSupplyWant(id: "w1", companyID: id, lineID: "food", units: 50, weeks: 12), .applied)
        advance(&e, weeks: SupplyOffers.wantWeeks - 1)
        XCTAssertEqual(e.supplyWants(companyID: id).first?.status, .open)
        advance(&e, weeks: 1)
        XCTAssertEqual(e.supplyWants(companyID: id).first?.status, .expired)
        XCTAssertEqual(e.postSupplyWant(id: "w2", companyID: id, lineID: "food", units: 50, weeks: 12), .applied)
    }

    func testOffersAndWantsSurviveTheSaveAndGoWithTheirCompany() throws {
        var (e, id) = try engine()
        XCTAssertEqual(e.sendSupplyOffer(id: "r1", companyID: id, listing: listing("a"), units: 30, unitFactor: 0.9, weeks: 8), .applied)
        XCTAssertEqual(e.recordSupplyAnswer(id: "r1", status: .countered, counter: SupplyOffers.Counter(unitFactor: 1, units: 25, weeks: 6)), .applied)
        XCTAssertEqual(e.postSupplyWant(id: "w1", companyID: id, lineID: "food", units: 50, weeks: 12), .applied)
        let back = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        XCTAssertEqual(SupplyOffers.offers(back), SupplyOffers.offers(e.state))
        XCTAssertEqual(SupplyOffers.wants(back), SupplyOffers.wants(e.state))
        XCTAssertEqual(SupplyOffers.offers(back).first?.counter, SupplyOffers.Counter(unitFactor: 1, units: 25, weeks: 6))
        e.update { s, _, _ in
            if let i = s.companyIndex(id) { s.companies[i].status = .bust }
            SupplyOffers.weekly(&s)
        }
        XCTAssertTrue(e.supplyOffers(companyID: id).isEmpty)
        XCTAssertTrue(e.supplyWants(companyID: id).isEmpty)
    }

    func testAContractEndsWhenItsLengthIsUpAndTheLineFallsBack() throws {
        var (e, id) = try engine()
        let l = listing("a")
        XCTAssertEqual(e.sendSupplyOffer(id: "r1", companyID: id, listing: l, units: 30, unitFactor: 1, weeks: 3), .applied)
        XCTAssertEqual(e.recordSupplyAnswer(id: "r1", status: .accepted), .applied)
        XCTAssertTrue(e.signAcceptedSupplyOffer(offerID: "r1", contractID: "C1", listing: l, startDay: e.state.week * 7, weeklyMarketSpend: 100_000))
        e.update { s, _, _ in s.week += 2; PlayerSupply.weekly(&s) }
        XCTAssertEqual(e.playerSupplyContracts.count, 1, "still running before the last week")
        e.update { s, _, _ in s.week += 1; PlayerSupply.weekly(&s) }
        XCTAssertTrue(e.playerSupplyContracts.isEmpty)
        XCTAssertTrue(e.state.feedLines.contains { $0.companyID == id && $0.text == "Supply ended" })
    }
}
