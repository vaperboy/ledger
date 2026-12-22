import XCTest
import GameCore
import Countries
import Finance
import Businesses
import SaveSystem
import PlayerMarket
@testable import Simulation

final class ScreenReadCostTests: XCTestCase {
    static func world(_ count: Int, days: Int) throws -> GameEngine {
        let debugWas = GameEngine.debugToolsEnabled
        GameEngine.debugToolsEnabled = true
        defer { GameEngine.debugToolsEnabled = debugWas }
        var e = try GameEngine.showcase(days: 0, wealthy: true)
        e.setShowcaseLevel(LevelCurve.maxLevel)
        let trades: [String] = ["cafe", "gym", "bakery", "cardealer"] + e.data.catalog.all.map(\.id).filter { !["cafe", "gym", "bakery", "cardealer"].contains($0) }
        var i = 0
        while e.state.companies.count < count && i < trades.count * 3 {
            _ = e.startCompany(tradeID: trades[i % trades.count], cityID: e.state.player.cityID, name: "Company \(i)")
            i += 1
        }
        e.update { s, _, _ in for k in s.companies.indices where s.companies[k].status == .setup { s.companies[k].status = .open } }
        for company in e.state.companies {
            for choice in e.salesItemChoices(companyID: company.id) where !choice.isOffered {
                _ = e.setItemOffered(companyID: company.id, itemID: choice.id, on: true)
            }
        }
        e.resetHistory()
        for day in 0..<days {
            if day % 7 == 0 { for company in e.state.companies { e.markOwnerAction(company.id) } }
            e.nextDay()
            e.recordDay()
            for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) }
        }
        return e
    }

    static func time(_ body: () -> Void) -> Double {
        var best = Double.greatestFiniteMagnitude
        var spent = 0.0
        for _ in 0..<5 {
            let start = DispatchTime.now().uptimeNanoseconds
            body()
            let ms = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
            best = min(best, ms)
            spent += ms
            if spent > 400 { break }
        }
        return best
    }

    static func reads(_ e: GameEngine) -> [(String, () -> Void)] {
        let cos = e.state.companies
        let id = cos.first { $0.type == "cafe" }?.id ?? cos[0].id
        let co = e.state.company(id)!
        func each(_ f: @escaping (Company) -> Void) -> () -> Void { { for c in cos { f(c) } } }
        var out: [(String, () -> Void)] = []
        func add(_ n: String, _ f: @escaping () -> Void) { out.append((n, f)) }
        add("netWorth", { _ = e.netWorth })
        add("netWorthSeries", { _ = e.netWorthSeries(days: 30) })
        add("companyValue.all", each { _ = Valuation.companyValue($0, state: e.state, trades: e.data.catalog) })
        add("businessResults.one", { _ = e.businessResults(companyID: id) })
        add("businessResults.all", each { _ = e.businessResults(companyID: $0.id) })
        add("currency.all", each { _ = e.currency(for: $0) })
        add("tradeName+city+logo+mark.all", each { _ = e.tradeName($0); _ = e.cityName($0); _ = e.companyLogoID(companyID: $0.id) })
        add("playerLevel", { _ = e.playerLevel })
        add("homeCurrency", { _ = e.homeCurrency })
        add("date", { _ = e.date })
        add("dayHistory", { _ = e.dayHistory })
        add("reports.week", { _ = e.reports(.week) })
        add("reports.year", { _ = e.reports(.year) })
        add("annualReports", { _ = e.annualReports })
        add("missionsReady", { _ = e.missionsReady })
        add("claimableGoals", { _ = e.claimableGoals })
        add("firstSteps", { _ = e.firstSteps })
        add("inboxBadgeCount", { _ = e.inboxBadgeCount })
        add("pendingDecisionCount", { _ = e.pendingDecisionCount })
        add("needsYou", { _ = e.needsYou })
        add("popupDecisions", { _ = e.popupDecisions })
        add("payrollAlerts", { _ = e.payrollAlerts() })
        add("unlockRoadmap", { _ = e.unlockRoadmap() })
        add("teamOverview", { _ = e.teamOverview() })
        add("teamMetrics", { _ = e.teamMetrics(companyID: id) })
        add("companyHealth.one", { _ = e.companyHealth(co) })
        add("companyHealth.all", each { _ = e.companyHealth($0) })
        add("reviewSummary", { _ = e.reviewSummary(co) })
        add("openingChecklist", { _ = e.openingChecklist(companyID: id) })
        add("operationsFigures", { _ = e.operationsFigures(companyID: id) })
        add("contractStatuses", { _ = e.contractStatuses })
        add("coverageOverview", { _ = e.coverageOverview(companyID: id) })
        add("financeOverview.group", { _ = e.financeOverview() })
        add("financeOverview.one", { _ = e.financeOverview(companyID: id) })
        add("buildOverview", { _ = e.buildOverview() })
        add("projectTimelines", { _ = e.projectTimelines() })
        add("projectBoard", { _ = e.projectBoard(companyID: id) })
        add("tradeGauge.one", { _ = e.tradeGauge(companyID: id) })
        add("tradeGauge.all", each { _ = e.tradeGauge(companyID: $0.id) })
        add("companyOverviewStats", { _ = e.companyOverviewStats(companyID: id) })
        add("customerMix", { _ = e.customerMix(co) })
        add("staffingPlan", { _ = e.staffingPlan(companyID: id) })
        add("managerDesk", { _ = e.managerDesk(companyID: id) })
        add("salesItems", { _ = e.salesItems(companyID: id) })
        add("salesItemChoices", { _ = e.salesItemChoices(companyID: id) })
        add("equipmentNeeds", { _ = e.equipmentNeeds(companyID: id) })
        add("ownedEquipment", { _ = e.ownedEquipment(companyID: id) })
        add("loanOffers", { _ = e.loanOffers })
        add("bankAccounts", { _ = e.bankAccounts() })
        add("myMarketListings", { _ = e.myMarketListings() })
        add("marketOverview", { _ = e.marketOverview })
        add("marketPositions", { _ = e.marketPositions() })
        add("marketMovers", { _ = e.marketMovers() })
        add("marketListings.forSale", { _ = e.marketListings(kind: ListingKind.allCases[0]) })
        add("marketListings.allKinds", { for k in ListingKind.allCases { _ = e.marketListings(kind: k) } })
        add("luxuryPieces", { _ = e.luxuryPieces })
        add("propertyPortfolio", { _ = e.propertyPortfolio(companyID: id) })
        add("franchiseBrands+status", { for b in e.franchiseBrands() { _ = e.franchiseStatus(b) } })
        add("abroadOptions", { _ = e.abroadOptions(companyID: id) })
        add("locationLines", { _ = e.locationLines(companyID: id) })
        add("marketingChannels", { _ = e.marketingChannels(companyID: id) })
        add("competitorRows", { _ = e.competitorRows(co) })
        add("keyAccountInfo", { _ = e.keyAccountInfo(co) })
        add("weatherForecast", { _ = e.weatherForecast(countryCode: "UK") })
        add("deskPages", { _ = e.deskPages() })
        add("ventureRows", { _ = e.ventureRows })
        add("pitchRows", { _ = e.pitchRows })
        add("saveSummary", { let s = try! SaveStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("cost")); _ = s.summary(of: e.state, trades: e.data.catalog) })
        add("profileOfState", { _ = PlayerLevel.profile(of: e.state) })
        return out
    }

    private func fresh(_ e: GameEngine) -> GameEngine {
        GameEngine(state: e.state, data: e.data, events: e.events, marketing: e.marketing)
    }

    private func assertSameAsFresh(_ e: GameEngine, file: StaticString = #filePath, line: UInt = #line) {
        let other = fresh(e)
        for k in ListingKind.allCases {
            XCTAssertEqual(e.marketListings(kind: k), other.marketListings(kind: k), file: file, line: line)
            XCTAssertEqual(e.marketListings(kind: k, countryCode: "UK"), other.marketListings(kind: k, countryCode: "UK"), file: file, line: line)
        }
        XCTAssertEqual(e.marketPositions(), other.marketPositions(), file: file, line: line)
        for c in e.state.companies { XCTAssertEqual(e.ownedEquipment(companyID: c.id), other.ownedEquipment(companyID: c.id), file: file, line: line) }
        XCTAssertEqual(e.financeOverview(), other.financeOverview(), file: file, line: line)
        XCTAssertEqual(e.news, other.news, file: file, line: line)
        for k in ReportKind.allCases { XCTAssertEqual(e.reports(k), other.reports(k), file: file, line: line) }
    }

    func testSharedReadsMatchAFreshEngineAfterEveryChange() throws {
        var e = try Self.world(8, days: 40)
        assertSameAsFresh(e)
        let before = e
        for _ in 0..<9 { e.nextDay() }
        assertSameAsFresh(e)
        assertSameAsFresh(before)
        e.update { s, _, _ in s.cash += 0; s.note("Cost check.") }
        assertSameAsFresh(e)
    }

    func testRivalPricesMatchThePerRivalFormula() throws {
        let e = try Self.world(8, days: 40)
        let w = World(state: e.state, data: e.data)
        var checked = 0
        for co in e.state.companies {
            guard let bd = w.trade(co) else { continue }
            let rows = e.competitorRows(co)
            XCTAssertEqual(e.competitorIDs(co), rows.map(\.id))
            let mine = Pricing.ticket(co, bd, w)
            for r in Competitors.members(e.state, for: co) {
                let row = try XCTUnwrap(rows.first { $0.id == r.id })
                XCTAssertEqual(row.priceGap, mine > 0 ? Competitors.price(co, r, w) / mine - 1 : 0)
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 0)
    }

    func testRepeatReadsOfOneStateAreNotRecomputed() throws {
        let e = try Self.world(12, days: 40)
        let slow: [(String, () -> Void)] = [
            ("marketListings", { for c in e.state.companies { _ = e.marketListings(kind: .equipmentOrVehicle, countryCode: c.countryCode) } }),
            ("marketPositions", { _ = e.marketPositions() }),
            ("financeOverview", { _ = e.financeOverview() }),
            ("news", { _ = e.news }),
            ("reports", { _ = e.reports(.week) }),
        ]
        for (name, read) in slow {
            read()
            let ms = Self.time(read)
            XCTAssertLessThan(ms, 30, name)
        }
    }

    func testReport() throws {
        guard let out = ProcessInfo.processInfo.environment["LEDGER_READ_COSTS"] else { throw XCTSkip("set LEDGER_READ_COSTS to a file") }
        var text = ""
        for count in [3, 10, 30] {
            let e = try Self.world(count, days: 420)
            text += "companies \(e.state.companies.count) live \(e.state.liveCompanies.count) messages \(e.state.messages.count) people \(e.state.people.count)\n"
            let rows = Self.reads(e).map { ($0.0, Self.time($0.1)) }.sorted { $0.1 > $1.1 }
            for r in rows { text += String(format: "%9.3f ms  ", r.1) + r.0 + "\n" }
            try text.write(toFile: out, atomically: true, encoding: .utf8)
        }
    }
}
