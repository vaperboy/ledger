import XCTest
import GameCore
import Countries
import Employees
import Finance
@testable import Businesses
@testable import Simulation

final class PlaytestHiringAskTests: XCTestCase {
    func testACounterNeverClimbsAboveTheAskAlreadyHeard() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 9)
        e.update { s, _, _ in Ledger.move(&s, 900_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { return XCTFail("start") }
        var days = 0
        while e.state.company(id)?.status != .open, days < 60 * 7 { _ = e.nextDay(); days += 1 }
        let post = HirePost.worker(role: "cook")
        let market = e.marketWage(role: "cook", companyID: id)
        var counters = 0
        for _ in 0..<60 {
            var pid = 0
            e.update { s, d, _ in
                var p = Hiring.generateCandidate(role: "cook", company: s.company(id), tier: "mid", state: &s, data: d)
                p.set("pers", "greedy")
                p.set("sec", 0.1)
                s.people[p.id] = p; pid = p.id
            }
            guard let heard = e.hearTheirAsk(post: post, companyID: id, personID: pid) else { continue }
            for _ in 0..<4 {
                guard case .countered(let amount, _) = e.hireOffer(post: post, companyID: id, personID: pid, monthlyWage: market * 0.6) else { break }
                counters += 1
                XCTAssertLessThanOrEqual(amount, heard + 0.01, "the counter \(amount) is above the ask \(heard) heard before")
            }
        }
        XCTAssertGreaterThan(counters, 20)
    }

    func testCarCleaningUsesNoOliveOil() throws {
        let plan = try XCTUnwrap(GoodsUse.plan("carclean"))
        XCTAssertFalse(plan.weights.contains { $0.good.rawValue == "oliveOil" })
        XCTAssertEqual(plan.weights.reduce(0) { $0 + $1.weight }, 1, accuracy: 0.0001)
    }

    func testGoodsACompanyOnlyUsesAreNotOfferedForSale() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 9)
        e.update { s, _, _ in Ledger.move(&s, 900_000_000, why: "Test funds") }
        guard case .success(let wash) = e.startCompany(tradeID: "carclean", cityID: e.state.player.cityID) else { return XCTFail("start") }
        let country = e.state.homeCountryCode
        e.update { s, _, _ in
            s.addMarketStock(owner: s.playerOwner, good: GoodID(rawValue: "fabric"), quantity: 40, unitCost: 5, countryCode: country)
            s.addMarketStock(owner: s.playerOwner, good: GoodID(rawValue: "steel"), quantity: 40, unitCost: 5, countryCode: country)
        }
        XCTAssertNotNil(e.state.company(wash))
        let names = Set(e.marketSellableGoods().map { $0.good.rawValue })
        XCTAssertFalse(names.contains("fabric"), "fabric is an input of the car wash")
        XCTAssertTrue(names.contains("steel"), "steel is not used by any company of the player")
    }

    private func openedShop(_ trade: String) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 9)
        e.update { s, _, _ in Ledger.move(&s, 900_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { throw CocoaError(.fileReadUnknown) }
        var days = 0
        while e.state.company(id)?.status != .open, days < 60 * 7 { _ = e.nextDay(); days += 1 }
        return (e, id)
    }

    func testAPromotionChangesTheExistingRowAndAddsNone() throws {
        for trade in ["carclean", "barber", "cafe"] {
            var (control, controlID) = try openedShop(trade)
            for _ in 0..<8 { _ = control.nextDay() }
            let expected = control.salesItems(companyID: controlID).map { $0.name }
            let expectedChoices = control.salesItemChoices(companyID: controlID).count

            var (e, id) = try openedShop(trade)
            let target = try XCTUnwrap(e.salesItems(companyID: id).first)
            XCTAssertFalse(e.setItemDiscount(companyID: id, itemID: target.id, percent: 10, weeks: 4).isRefused, trade)
            for _ in 0..<8 { _ = e.nextDay() }
            let after = e.salesItems(companyID: id)
            XCTAssertEqual(after.map { $0.name }, expected, "\(trade): the promotion changed which rows exist")
            XCTAssertEqual(Set(after.map { $0.name }).count, after.count, "\(trade): a name appears twice")
            XCTAssertEqual(e.salesItemChoices(companyID: id).count, expectedChoices, "\(trade): the promotion added a product")
            XCTAssertEqual(after.first?.discountPercent, 10, trade)
        }
    }
}
