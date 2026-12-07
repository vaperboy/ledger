import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Simulation

final class SupplyOffersTests: XCTestCase {
    private func listing(_ id: String, trade: String = "wholesale", line: String = "food", factor: Double = 1, capacity: Int = 300, minOrder: Int = 1) -> SupplyListing {
        SupplyListing(id: id, ownerID: "owner-\(id)", ownerName: "Name \(id)", profileCode: "P-\(id)", companyName: "Co \(id)", tradeID: trade, tradeName: trade.capitalized,
                      city: "Leeds", region: "North", lineID: line, lineName: "Stock", unitFactor: factor, capacityPerWeek: capacity, leadDays: 2, minOrder: minOrder, termsDays: 14,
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
            s.companies[i].set("scw", .object(["food": .array([.number(40_000), .number(40_000)])]))
        }
        return (e, id)
    }

    private func advance(_ e: inout GameEngine, weeks: Int) {
        e.update { s, _, _ in
            for _ in 0..<weeks { s.week += 1; SupplyOffers.weekly(&s) }
        }
    }

    private func sign(_ e: inout GameEngine, _ id: Int, _ l: SupplyListing, _ g: SupplyGenerosity, offer: String = "r1", contract: String = "C1") -> Bool {
        guard e.sendSupplyOffer(id: offer, companyID: id, listing: l, generosity: g) == .applied, e.recordSupplyAnswer(id: offer, status: .accepted) == .applied else { return false }
        return e.signAcceptedSupplyOffer(offerID: offer, contractID: contract, listing: l, startDay: e.state.week * 7, weeklyMarketSpend: 100_000)
    }

    func testGenerosityLevelsOrderNinetyHundredAndOneHundredTwentyPercentOfTheNeed() {
        XCTAssertEqual(SupplyGenerosity.allCases.map { $0.share }, [0.9, 1, 1.2])
        XCTAssertEqual(SupplyGenerosity.allCases.map { $0.title }, ["Lean", "Normal", "Generous"])
        XCTAssertEqual(SupplyGenerosity.lean.units(need: 20), 18)
        XCTAssertEqual(SupplyGenerosity.normal.units(need: 20), 20)
        XCTAssertEqual(SupplyGenerosity.generous.units(need: 20), 24)
        XCTAssertEqual(SupplyGenerosity.lean.units(need: 0), 1, "at least one unit a week")
        XCTAssertEqual(SupplyGenerosity.generous.units(need: 10_000), SalesDesk.maxWeeklyUnits)
        XCTAssertEqual(SupplyGenerosity.of("nonsense"), .normal)
        XCTAssertEqual(SupplyGenerosity(level: 0), .lean)
        XCTAssertEqual(SupplyGenerosity(level: 7), .generous)
    }

    func testTheOfferAsksForTheAutomaticNeedTimesTheGenerosity() throws {
        var (e, id) = try engine()
        let need = e.playerSupplyNeed(companyID: id, lineID: "food")
        XCTAssertGreaterThan(need, 5)
        XCTAssertEqual(e.supplyOrderUnits(companyID: id, lineID: "food", generosity: .generous), SupplyGenerosity.generous.units(need: need))
        XCTAssertEqual(e.sendSupplyOffer(id: "r1", companyID: id, listing: listing("a"), generosity: .generous), .applied)
        let o = try XCTUnwrap(e.supplyOffers(companyID: id).first)
        XCTAssertEqual(o.generosity, .generous)
        XCTAssertEqual(o.units, SupplyGenerosity.generous.units(need: need))
        XCTAssertEqual(e.sendSupplyOffer(id: "r2", companyID: id, listing: listing("b"), generosity: .lean), .applied)
        XCTAssertEqual(e.supplyOffers(companyID: id).last?.units, SupplyGenerosity.lean.units(need: need))
        XCTAssertLessThan(SupplyGenerosity.lean.units(need: need), SupplyGenerosity.generous.units(need: need))
    }

    func testTheContractTakesTheSuppliersOwnPriceAndHasNoEndDate() throws {
        var (e, id) = try engine()
        let l = listing("a", factor: 1.25)
        XCTAssertFalse(e.signAcceptedSupplyOffer(offerID: "r1", contractID: "C1", listing: l, startDay: 0, weeklyMarketSpend: 100_000), "nothing is signed before an offer")
        XCTAssertTrue(sign(&e, id, l, .normal))
        let c = try XCTUnwrap(PlayerSupply.contract(e.state, buyer: id, line: "food"))
        XCTAssertEqual(c.base.unitFactor, 1.25, "the price per unit is the supplier's own")
        XCTAssertEqual(c.base.generosity, .normal)
        XCTAssertEqual(c.base.unitsPerWeek, e.playerSupplyNeed(companyID: id, lineID: "food"))
        XCTAssertEqual(c.base.supplierName, "Co a")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        e.update { s, _, _ in
            for _ in 0..<60 { s.week += 1; PlayerSupply.recordDelivery(&s, listingID: "a", promised: 10, delivered: 10); PlayerSupply.weekly(&s) }
        }
        XCTAssertEqual(e.playerSupplyContracts.map { $0.id }, ["C1"], "a contract runs until one side ends it")
    }

    func testTheContractFollowsTheSupplierWhenItChangesItsPrice() throws {
        var (e, id) = try engine()
        XCTAssertTrue(sign(&e, id, listing("a", factor: 1), .normal))
        let before = try XCTUnwrap(PlayerSupply.contract(e.state, buyer: id, line: "food"))
        XCTAssertEqual(e.followSupplierPrices([listing("a", factor: 1.5), listing("b", factor: 0.5)]), 1)
        let after = try XCTUnwrap(PlayerSupply.contract(e.state, buyer: id, line: "food"))
        XCTAssertEqual(after.base.unitFactor, 1.5)
        XCTAssertEqual(after.orderValue, before.orderValue * 1.5, accuracy: 0.01)
        XCTAssertEqual(e.followSupplierPrices([listing("a", factor: 1.5)]), 0)
    }

    func testTheWeeklyQuantityFollowsTheNeedAndTheGenerosity() throws {
        var (e, id) = try engine()
        XCTAssertTrue(sign(&e, id, listing("a"), .generous))
        let need0 = e.playerSupplyNeed(companyID: id, lineID: "food")
        XCTAssertEqual(PlayerSupply.contract(e.state, buyer: id, line: "food")?.base.unitsPerWeek, SupplyGenerosity.generous.units(need: need0))
        e.update { s, d, _ in
            if let i = s.companyIndex(id) { s.companies[i].set("scw", .object(["food": .array([.number(80_000), .number(40_000)])])) }
            PlayerSupply.retune(&s, data: d)
        }
        let need1 = e.playerSupplyNeed(companyID: id, lineID: "food")
        XCTAssertGreaterThan(need1, need0)
        XCTAssertEqual(PlayerSupply.contract(e.state, buyer: id, line: "food")?.base.unitsPerWeek, SupplyGenerosity.generous.units(need: need1))
        XCTAssertEqual(e.setSupplyGenerosity(companyID: id, lineID: "food", generosity: .lean), .applied)
        let lean = try XCTUnwrap(PlayerSupply.contract(e.state, buyer: id, line: "food"))
        XCTAssertEqual(lean.base.generosity, .lean)
        XCTAssertEqual(Double(lean.base.unitsPerWeek), Double(SupplyGenerosity.generous.units(need: need1)) / 1.2 * 0.9, accuracy: 1)
        XCTAssertEqual(e.setSupplyGenerosity(companyID: id, lineID: "food", generosity: .lean), .unchanged)
        e.update { s, d, _ in PlayerSupply.retune(&s, data: d) }
        XCTAssertEqual(PlayerSupply.contract(e.state, buyer: id, line: "food")?.base.unitsPerWeek, SupplyGenerosity.lean.units(need: need1))
    }

    func testTheStockLineContractSetsHowMuchStockTheCompanyHolds() throws {
        var (e, id) = try engine()
        XCTAssertEqual(SupplyMap.stockLine("grocery")?.line, "food")
        XCTAssertEqual(StockHandling.level(try XCTUnwrap(e.state.company(id))), 1, "normal stock without a contract")
        XCTAssertTrue(sign(&e, id, listing("a"), .generous))
        XCTAssertEqual(StockHandling.level(try XCTUnwrap(e.state.company(id))), 2)
        XCTAssertEqual(e.setSupplyGenerosity(companyID: id, lineID: "food", generosity: .lean), .applied)
        XCTAssertEqual(StockHandling.level(try XCTUnwrap(e.state.company(id))), 0)
        e.endPlayerSupplier(companyID: id, lineID: "food")
        e.update { s, d, _ in PlayerSupply.retune(&s, data: d) }
        XCTAssertEqual(StockHandling.level(try XCTUnwrap(e.state.company(id))), 1)
        XCTAssertNil(e.state.company(id)?.raw[CompanyKey.orderGenerosity])
    }

    func testSigningClampsTheAskToTheSuppliersRoom() throws {
        var (e, id) = try engine()
        XCTAssertTrue(sign(&e, id, listing("a", capacity: 3), .generous))
        XCTAssertEqual(PlayerSupply.contract(e.state, buyer: id, line: "food")?.base.unitsPerWeek, 3)
    }

    func testADeclinedOfferSignsNothingAndOnlyOneOpenOfferPerSupplier() throws {
        var (e, id) = try engine()
        let l = listing("a")
        XCTAssertEqual(e.sendSupplyOffer(id: "r1", companyID: id, listing: l, generosity: .normal), .applied)
        XCTAssertEqual(e.sendSupplyOffer(id: "r2", companyID: id, listing: l, generosity: .lean), .refused("This supplier already has an open offer for that line."))
        XCTAssertEqual(e.sendSupplyOffer(id: "r1", companyID: id, listing: listing("b"), generosity: .normal), .refused("That offer was already sent."))
        XCTAssertEqual(e.recordSupplyAnswer(id: "r1", status: .declined), .applied)
        XCTAssertEqual(e.recordSupplyAnswer(id: "r1", status: .accepted), .unchanged, "an answered offer cannot be answered again")
        XCTAssertFalse(e.signAcceptedSupplyOffer(offerID: "r1", contractID: "C1", listing: l, startDay: 0, weeklyMarketSpend: 100_000))
        XCTAssertTrue(e.playerSupplyContracts.isEmpty)
    }

    func testAnOfferNeedsAnOpenBuyerAndAListingThatCanSupplyIt() throws {
        var (e, id) = try engine()
        XCTAssertTrue(e.sendSupplyOffer(id: "r1", companyID: id, listing: listing("w", trade: "carrepair", line: "food"), generosity: .normal).isRefused)
        var stopped = listing("s")
        stopped.stopped = true
        XCTAssertTrue(e.sendSupplyOffer(id: "r2", companyID: id, listing: stopped, generosity: .normal).isRefused)
        var paused = listing("p")
        paused.paused = true
        XCTAssertTrue(e.sendSupplyOffer(id: "r3", companyID: id, listing: paused, generosity: .normal).isRefused)
        XCTAssertTrue(e.sendSupplyOffer(id: "r4", companyID: 99_999, listing: listing("a"), generosity: .normal).isRefused)
        XCTAssertTrue(e.supplyOffers(companyID: id).isEmpty)
    }

    func testUnansweredOffersExpireAndOldOnesAreForgotten() throws {
        var (e, id) = try engine()
        XCTAssertEqual(e.sendSupplyOffer(id: "r1", companyID: id, listing: listing("a"), generosity: .normal), .applied)
        advance(&e, weeks: SupplyOffers.offerWeeks - 1)
        XCTAssertEqual(e.supplyOffers(companyID: id).first?.status, .sent)
        advance(&e, weeks: 1)
        XCTAssertEqual(e.supplyOffers(companyID: id).first?.status, .expired)
        XCTAssertNil(e.openSupplyOffer(companyID: id, lineID: "food", listingID: "a"))
        XCTAssertEqual(e.sendSupplyOffer(id: "r2", companyID: id, listing: listing("a"), generosity: .normal), .applied)
        advance(&e, weeks: SupplyOffers.keepWeeks + SupplyOffers.offerWeeks + 1)
        XCTAssertTrue(e.supplyOffers(companyID: id).isEmpty)
        XCTAssertNil(e.state.rest["sofr"])
    }

    func testOffersSurviveTheSaveAndGoWithTheirCompany() throws {
        var (e, id) = try engine()
        XCTAssertEqual(e.sendSupplyOffer(id: "r1", companyID: id, listing: listing("a"), generosity: .lean), .applied)
        let back = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        XCTAssertEqual(SupplyOffers.offers(back), SupplyOffers.offers(e.state))
        XCTAssertEqual(SupplyOffers.offers(back).first?.generosity, .lean)
        e.update { s, _, _ in
            if let i = s.companyIndex(id) { s.companies[i].status = .bust }
            SupplyOffers.weekly(&s)
        }
        XCTAssertTrue(e.supplyOffers(companyID: id).isEmpty)
    }

    func testOldSavesDropStockSettingsAndTheirContractsBecomeOpenEnded() throws {
        var (e, id) = try engine()
        XCTAssertTrue(sign(&e, id, listing("a"), .normal))
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].set("stockPol", 2)
            s.companies[i].set(CompanyKey.storeRules, .object(["price": 0, "mkt": 0, "pay": 0, "stock": 2]))
            var rec = s.rest[StateKey.playerSupply] ?? .object([:])
            var list = rec["c"].array
            var x = list[0].object
            x["ed"] = .number(Double(s.week * 7 + 21))
            x.removeValue(forKey: "gn")
            list[0] = .object(x)
            rec["c"] = .array(list)
            s.rest[StateKey.playerSupply] = rec
            s.rest["sofr"] = .object(["o": .array([.object(["id": "old", "b": .number(Double(id)), "ln": "food", "li": "z", "st": "countered", "uf": 0.9, "wk": 8, "u": 30, "w0": 0])]),
                                      "w": .array([.object(["id": "w", "b": .number(Double(id)), "ln": "food", "u": 50, "wk": 12, "st": "open", "w0": 0])])])
            s.rest["desk"] = .object([String(id): .object(["reqs": .array([.object(["id": "q", "bk": "b", "bn": "Buyer", "p": "food", "q": 12, "o": 90, "wk": 8, "rw": 3, "end": 11, "st": "accepted"])]),
                                                          "rules": .object(["f": 0.9, "pr": .array([]), "ms": 1])])])
            s.rest["supmap"] = .number(3)
        }
        var s = e.state
        XCTAssertTrue(SupplyMigration.needed(s))
        SupplyMigration.run(&s)
        XCTAssertFalse(SupplyMigration.needed(s))
        let co = try XCTUnwrap(s.company(id))
        XCTAssertNil(co.raw["stockPol"])
        XCTAssertTrue(co.value(CompanyKey.storeRules)["stock"].isNull)
        let c = try XCTUnwrap(PlayerSupply.contract(s, buyer: id, line: "food"))
        XCTAssertEqual(c.base.generosity, .normal)
        XCTAssertTrue(s.rest[StateKey.playerSupply]?["c"].array.first?["ed"].isNull ?? false)
        XCTAssertEqual(SupplyOffers.offers(s).first?.status, .declined)
        XCTAssertTrue(s.rest["sofr"]?["w"].isNull ?? true)
        let req = try XCTUnwrap(SalesDesk.requests(s, companyID: id).first)
        XCTAssertEqual(req.status, .accepted)
        XCTAssertNil(req.endWeek)
        XCTAssertEqual(req.startWeek, 3)
        XCTAssertTrue(s.rest["desk"]?[String(id)]["rules"]["f"].isNull ?? false)
        for _ in 0..<52 { s.week += 1; PlayerSupply.recordDelivery(&s, listingID: "a", promised: 10, delivered: 10); PlayerSupply.weekly(&s) }
        XCTAssertEqual(PlayerSupply.contracts(s).count, 1, "the old end date no longer ends it")
    }
}
