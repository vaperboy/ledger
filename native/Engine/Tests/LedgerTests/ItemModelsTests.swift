import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

private extension GameEngine {
    mutating func week() { for _ in 0..<7 { _ = nextDay() } }
}

final class ItemModelsTests: XCTestCase {
    static let trade = "fuelstation"
    func engine(_ trade: String = ItemModelsTests.trade, weeks: Int = 8) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 7)
        e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { throw SetupFailure("could not start") }
        e.update { s, d, _ in offerEveryProduct(&s, companyID: id, data: d) }
        for _ in 0..<weeks { e.week() }
        XCTAssertEqual(e.state.company(id)?.status, .open, "the throwaway trade must be open for these tests")
        return (e, id)
    }

    func testRegistryIsTheTradeGroupsAndAnEmptySetMigratesNothing() throws {
        XCTAssertEqual(ItemModels.optedInTrades, ItemTradeGroups.all)
        var (e, id) = try engine()
        let before = e.state
        e.update { s, d, _ in XCTAssertEqual(ItemModels.migrateOptedIn(&s, data: d, trades: []), 0) }
        XCTAssertTrue(e.state == before)
        XCTAssertTrue(e.state.company(id)!.value("itemsv2").isNull)
    }

    func testLiveProfitAndLossWordsAndNeverZeroForRealFigures() {
        let p = ItemModels.liveProfit(price: 120, cost: 100)
        XCTAssertEqual(p.outcome, .profit); XCTAssertEqual(p.word, "profit"); XCTAssertEqual(p.amount, 20, accuracy: 1e-9)
        let l = ItemModels.liveProfit(price: 90, cost: 100)
        XCTAssertEqual(l.outcome, .loss); XCTAssertEqual(l.word, "loss"); XCTAssertEqual(l.amount, -10, accuracy: 1e-9)
        let tiny = ItemModels.liveProfit(price: 100.004, cost: 100)
        XCTAssertEqual(tiny.outcome, .profit)
        XCTAssertNotEqual(tiny.amount, 0)
        XCTAssertEqual(ItemModels.liveProfit(price: 100, cost: 100).outcome, .breakEven)
        let c = ItemModels.liveProfit(price: 100, cost: 80, sellingShare: 0.1)
        XCTAssertEqual(c.amount, 10, accuracy: 1e-9)
        XCTAssertEqual(c.margin, 0.1, accuracy: 1e-9)
    }

    func testUnitCostAddsPrepAndHolding() {
        var r = ItemModels.Record(id: "x", model: .brk)
        r.cost = 1000; r.prep = 200; r.holdingPerWeek = 10
        XCTAssertEqual(ItemModels.unitCost(r), 1200, accuracy: 1e-9)
        XCTAssertEqual(ItemModels.unitCost(r, weeksHeld: 5), 1250, accuracy: 1e-9)
    }

    func testSaleProbabilityFallsWithPriceAndHasNoArtificialBounds() {
        let at = ItemModels.saleProbability(price: 100, fair: 100)
        XCTAssertEqual(at, 1 - exp(-ItemModels.baseSaleRate), accuracy: 1e-12)
        var last = 2.0
        for m in stride(from: 0.2, through: 5.0, by: 0.2) {
            let p = ItemModels.saleProbability(price: 100 * m, fair: 100)
            XCTAssertLessThan(p, last); XCTAssertGreaterThan(p, 0); XCTAssertLessThan(p, 1)
            last = p
        }
        XCTAssertEqual(ItemModels.saleProbability(price: 0, fair: 100), 1)
        XCTAssertEqual(ItemModels.saleProbability(price: 100, fair: 0), 0)
        XCTAssertNotNil(ItemModels.expectedWeeks(price: 100, fair: 100))
    }

    func testMigrationRoundTripAndOldItemsUnchanged() throws {
        var (e, id) = try engine()
        let itemsBefore = e.state.company(id)!.value("items27")
        let rowsBefore = e.salesItems(companyID: id)
        var made = 0
        e.update { s, d, _ in made = ItemModels.migrateOptedIn(&s, data: d, trades: [Self.trade]) }
        XCTAssertEqual(made, rowsBefore.count)
        var again = -1
        e.update { s, d, _ in again = ItemModels.migrate(&s, companyID: id, data: d) }
        XCTAssertEqual(again, 0, "idempotent")
        let co = e.state.company(id)!
        XCTAssertTrue(co.value("items27") == itemsBefore, "the old item record is not touched")
        XCTAssertEqual(e.salesItems(companyID: id), rowsBefore)
        let recs = ItemModels.records(co)
        XCTAssertEqual(recs.count, rowsBefore.count)
        XCTAssertTrue(recs.allSatisfy { $0.model == .stk && $0.cost > 0 && $0.stock == 0 })
        let data = try JSONEncoder().encode(e.state)
        let back = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertTrue(back == e.state)
        XCTAssertEqual(ItemModels.records(back.company(id)!), recs)
    }

    func testLiveProfitOfOldItemEqualsMigratedItem() throws {
        var (e, id) = try engine()
        let it = e.salesItems(companyID: id)[0]
        let old = ItemModels.liveProfit(e.state, companyID: id, itemID: it.id, price: it.price, data: e.data)!
        XCTAssertGreaterThan(old.cost, 0)
        e.update { s, d, _ in ItemModels.migrate(&s, companyID: id, data: d) }
        let new = ItemModels.liveProfit(e.state, companyID: id, itemID: it.id, price: it.price, data: e.data)!
        XCTAssertEqual(old.amount, new.amount, accuracy: 1e-6)
    }

    func testStockHistory() throws {
        var (e, id) = try engine()
        let itemID = e.salesItems(companyID: id)[0].id
        e.update { s, d, _ in
            ItemModels.migrate(&s, companyID: id, data: d)
            ItemModels.receive(&s, companyID: id, itemID: itemID, units: 5)
            XCTAssertEqual(ItemModels.take(&s, companyID: id, itemID: itemID, units: 9), 5)
            ItemModels.receive(&s, companyID: id, itemID: itemID, units: 3)
        }
        var r = ItemModels.record(e.state.company(id)!, itemID: itemID)!
        XCTAssertEqual(r.stock, 3); XCTAssertNotNil(r.since)
        for _ in 0..<3 { e.week() }
        r = ItemModels.record(e.state.company(id)!, itemID: itemID)!
        XCTAssertEqual(r.history.count, 3)
        XCTAssertTrue(r.history.allSatisfy { $0.units >= 0 })
    }

    func testItemPageForOldAndMigratedItems() throws {
        var (e, id) = try engine()
        let it = e.salesItems(companyID: id)[0]
        let old = e.itemPage(companyID: id, itemID: it.id)!
        XCTAssertNil(old.record)
        XCTAssertEqual(old.statusWord, "On sale")
        XCTAssertGreaterThan(old.saleProbability, 0)
        e.update { s, d, _ in ItemModels.migrate(&s, companyID: id, data: d) }
        let page = e.itemPage(companyID: id, itemID: it.id)!
        XCTAssertNotNil(page.record)
        XCTAssertEqual(page.statusWord, "Sold out")
        let low = e.itemPage(companyID: id, itemID: it.id, price: page.unitCost * 0.5)!
        XCTAssertEqual(low.live.outcome, .loss)
    }

    func testCompanyLogosFollowFreeLevelAndBoxRules() throws {
        var (e, id) = try engine()
        let all = e.logoChoices()
        XCTAssertFalse(all.isEmpty)
        XCTAssertEqual(Set(all.map { $0.id }).count, all.count)
        XCTAssertTrue(all.allSatisfy { $0.logo.asset == "logo." + $0.id })
        let free = try XCTUnwrap(all.first { $0.logo.source == .free })
        XCTAssertTrue(free.unlocked)
        XCTAssertEqual(e.setCompanyLogo(companyID: id, logoID: free.id), .applied)
        XCTAssertEqual(e.companyLogoID(companyID: id), free.id)
        let box = try XCTUnwrap(all.first { if case .box = $0.logo.source { return true } else { return false } })
        XCTAssertFalse(box.unlocked)
        XCTAssertTrue(e.setCompanyLogo(companyID: id, logoID: box.id).isRefused)
        e.grantLogo(box.id)
        XCTAssertEqual(e.setCompanyLogo(companyID: id, logoID: box.id), .applied)
        XCTAssertEqual(e.setCompanyLogo(companyID: id, logoID: "nothing"), .refused("That logo does not exist."))
        XCTAssertTrue(all.contains { if case .level = $0.logo.source { return true } else { return false } })
    }

    func testALogoIsUsedByOneCompanyAtATimeAndMovesWhenChosenElsewhere() throws {
        var (e, a) = try engine()
        guard case .success(let b) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("could not start a second company") }
        let free = try XCTUnwrap(e.logoChoices().first { $0.logo.source == .free })
        XCTAssertEqual(e.setCompanyLogo(companyID: a, logoID: free.id), .applied)
        XCTAssertNil(e.companyUsingLogo(free.id, besides: a))
        XCTAssertEqual(e.companyUsingLogo(free.id, besides: b)?.id, a)
        XCTAssertEqual(e.setCompanyLogo(companyID: b, logoID: free.id), .applied)
        XCTAssertEqual(e.companyLogoID(companyID: b), free.id)
        let other = e.companyLogoID(companyID: a)
        XCTAssertNotEqual(other, free.id)
        XCTAssertEqual(LogoCatalogue.logo(other)?.source, .free)
        XCTAssertEqual(e.state.company(a)?.value("logo").string, other)
        XCTAssertEqual(e.companyLogoID(companyID: a), other)
        _ = e.nextDay()
        XCTAssertEqual(e.companyLogoID(companyID: a), other)
        let worn = e.state.companies.filter { $0.status.isLive }.map { e.companyLogoID(companyID: $0.id) }
        XCTAssertEqual(Set(worn).count, worn.count, "\(worn)")
    }

    func testCompanyBackdropIsKeptPerCompany() throws {
        var (e, a) = try engine()
        XCTAssertEqual(e.companyBackdrop(companyID: a), "")
        XCTAssertEqual(e.setCompanyBackdrop(companyID: a, id: "gold.backdrop.brickloft"), .applied)
        XCTAssertEqual(e.companyBackdrop(companyID: a), "gold.backdrop.brickloft")
        XCTAssertTrue(e.setCompanyBackdrop(companyID: a, id: "gold.backdrop.fog").isRefused, "a profile backdrop never goes behind a company")
        XCTAssertEqual(e.companyBackdrop(companyID: a), "gold.backdrop.brickloft")
        XCTAssertEqual(e.setCompanyBackdrop(companyID: a, id: ""), .applied)
        XCTAssertEqual(e.companyBackdrop(companyID: a), "")
        XCTAssertTrue(e.setCompanyBackdrop(companyID: 999_999, id: "x").isRefused)
    }

    func testCompanySignIsOptionalAndKeptPerCompany() throws {
        var (e, a) = try engine()
        XCTAssertEqual(e.companySign(companyID: a).style, .board)
        XCTAssertEqual(e.companySign(companyID: a).lettering, .clean)
        XCTAssertEqual(e.setCompanySign(companyID: a, style: .neon), .applied)
        XCTAssertEqual(e.companySign(companyID: a).style, .neon)
        XCTAssertEqual(e.companySign(companyID: a).lettering, .clean)
        XCTAssertEqual(e.setCompanySign(companyID: a, lettering: .hand), .applied)
        XCTAssertEqual(e.setCompanySign(companyID: a, style: .neon, lettering: .hand), .unchanged)
        let saved: Data = try JSONEncoder().encode(e.state)
        let loaded: GameState = try JSONDecoder().decode(GameState.self, from: saved)
        XCTAssertEqual(loaded.company(a)?.value("sign").string, "neon")
        XCTAssertEqual(loaded.company(a)?.value("lettering").string, "hand")
        e.update { s, _, _ in
            guard let i = s.companyIndex(a) else { return }
            s.companies[i].set("sign", "marble")
        }
        XCTAssertEqual(e.companySign(companyID: a).style, .board)
        XCTAssertTrue(e.setCompanySign(companyID: 999_999, style: .painted).isRefused)
    }

    func testCompanyStandingCountsTradeInItsCityByOpeningDay() throws {
        var (e, a) = try engine("cafe")
        let co: Company = try XCTUnwrap(e.state.company(a))
        let others: [Competitors.Member] = Competitors.members(e.state, for: co)
        XCTAssertFalse(others.isEmpty)
        let start: Int = try XCTUnwrap(others.map(\.sinceWeek).min())
        let threshold: Int = max(co.openedWeek ?? co.foundedWeek, start)
        let before: Int = others.filter { $0.sinceWeek <= threshold }.count
        let standing: CompanyTradeStanding = try XCTUnwrap(e.companyTradeStanding(companyID: a))
        XCTAssertEqual(standing.rank, 1 + before)
        XCTAssertEqual(standing.total, others.count + 1)
        XCTAssertEqual(standing.city, e.cityName(co))
        XCTAssertEqual(standing.line, ProjectTenders.ordinal(standing.rank) + " " + e.tradeName(co).lowercased() + " in " + e.cityName(co))
        for _ in 0..<30 { e.week() }
        XCTAssertLessThanOrEqual(try XCTUnwrap(e.companyTradeStanding(companyID: a)).rank, standing.rank, "later arrivals never move an earlier opening down")
        XCTAssertNil(e.companyTradeStanding(companyID: 999_999))
    }

    func testOrdinalsReadCorrectly() {
        XCTAssertEqual([1, 2, 3, 4, 11, 12, 13, 21, 22, 101, 111].map(ProjectTenders.ordinal),
                       ["1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", "101st", "111th"])
    }

    func testACompanysColoursComeFromTheBannerItWears() throws {
        var (e, a) = try engine()
        XCTAssertEqual(e.companyStyle(companyID: a).theme, "")
        e.update { s, _, _ in
            guard let i = s.companyIndex(a) else { return }
            s.companies[i].set("hue", "club")
            s.companies[i].set("mark", "cafe")
        }
        XCTAssertEqual(e.companyStyle(companyID: a).theme, "")
        XCTAssertEqual(e.companyStyle(companyID: a).badge, "")
        XCTAssertEqual(e.setCompanyBackdrop(companyID: a, id: "gold.backdrop.cafeterrace"), .applied)
        XCTAssertEqual(e.companyStyle(companyID: a).theme, "gold.backdrop.cafeterrace")
        XCTAssertEqual(e.setCompanyBackdrop(companyID: a, id: "gold.backdrop.harbourdusk"), .applied)
    }

    func testEveryCompanyWearsADrawnLogo() throws {
        var (e, a) = try engine()
        let fitting = e.companyLogoID(companyID: a)
        XCTAssertEqual(LogoCatalogue.logo(fitting)?.source, .free)
        e.update { s, _, _ in if let i = s.companyIndex(a) { s.companies[i].set("mark", "cafe") } }
        XCTAssertEqual(e.companyLogoID(companyID: a), fitting)
        for family in ["retail", "venue", "svc", "prod", "logi", "rent", "fin", "project", "energy", "club", ""] {
            XCTAssertEqual(LogoCatalogue.logo(LogoCatalogue.fitting(family: family))?.source, .free, family)
        }
    }
}
