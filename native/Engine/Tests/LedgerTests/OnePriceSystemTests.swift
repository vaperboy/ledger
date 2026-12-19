import XCTest
import GameCore
import Finance
@testable import Businesses
import Simulation

final class OnePriceSystemTests: XCTestCase {
    private func cafeWithManager() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 11)
        e.update { s, _, _ in Ledger.move(&s, 80_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { XCTFail("start"); throw CocoaError(.fileReadUnknown) }
        e.update { s, d, _ in
            let p = Hiring.generateCandidate(role: "manager", company: s.company(id), tier: "mid", state: &s, data: d)
            s.appointManager(personID: p.id, ofBusiness: id, monthlyWage: 5000)
        }
        return (e, id)
    }

    private func prices(_ e: GameEngine, _ id: Int) -> [Double] { SalesItems.listed(e.state, companyID: id, data: e.data).map { $0.price / $0.marketPrice } }

    func testAnsweringYesToARaiseChangesEveryProductPrice() throws {
        var (e, id) = try cafeWithManager()
        let before = prices(e, id)
        XCTAssertFalse(before.isEmpty)
        let marketing = try MarketingTables.bundled()
        e.update { s, d, _ in _ = ManagerModel.ask(&s, companyID: id, key: "price_up", data: d, marketing: marketing) }
        let after = prices(e, id)
        XCTAssertEqual(after.count, before.count)
        for (b, a) in zip(before, after) { XCTAssertGreaterThan(a, b) }
        XCTAssertEqual(e.state.company(id)!.priceLevel, 0)
    }

    func testAnsweringYesToACutLowersEveryProductPrice() throws {
        var (e, id) = try cafeWithManager()
        let before = prices(e, id)
        let marketing = try MarketingTables.bundled()
        e.update { s, d, _ in _ = ManagerModel.ask(&s, companyID: id, key: "price_down", data: d, marketing: marketing) }
        for (b, a) in zip(before, prices(e, id)) { XCTAssertLessThan(a, b) }
        XCTAssertEqual(e.state.company(id)!.priceLevel, 0)
    }

    func testAnOldCompanyWideLevelBecomesProductPricesAtTheNextWeekWithTheSameEffectivePrice() throws {
        var (e, id) = try cafeWithManager()
        let before = prices(e, id)
        e.update { s, _, _ in s.companies[s.companyIndex(id)!].status = .open; s.companies[s.companyIndex(id)!].priceLevel = 1 }
        let multiplier = e.data.balance.priceMultiplier(level: 1)
        e.update { s, d, _ in PriceMoves.weekly(&s, data: d) }
        XCTAssertEqual(e.state.company(id)!.priceLevel, 0)
        for (b, a) in zip(before, prices(e, id)) { XCTAssertEqual(a, b * multiplier, accuracy: 0.001) }
    }
}
