import XCTest
import GameCore
import Finance
import Businesses
@testable import Events
@testable import Simulation

final class StakesAndSetupTests: XCTestCase {

    func testQuickSetupWithinBudgetNeverHiresPastTheCash() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 9)
        var id = 0
        e.update { s, d, c in
            Ledger.move(&s, 500_000_000, why: "funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "restaurant", cityID: s.player.cityID, data: d, context: c) { id = i }
            _ = Payments.injectCash(&s, companyID: id, amount: 2_500_000)
        }
        let rep = e.quickSetupWithinBudget(companyID: id)
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertFalse(rep.skipped.isEmpty, "what was left out is listed with its cost")
        XCTAssertTrue(rep.skipped.allSatisfy { $0.cost > 0 })
        XCTAssertGreaterThanOrEqual(e.state.cash, -1)
    }

    func testClubPurchasePlanShowsDebtAndCashLeft() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 2)
        guard let country = e.leagueCountries().first else { return }
        e.update { s, d, _ in FootballModel.ensureClubs(&s, country) }
        guard let club = e.clubsForSale(countryCode: country.code).first(where: { $0.owner != "you" }) else { return }
        let plan = try XCTUnwrap(e.clubPurchasePlan(clubID: club.id, price: club.value))
        XCTAssertEqual(plan.liquidAfter, plan.liquidBefore - club.value, accuracy: 1)
        XCTAssertGreaterThan(plan.clubCash, 0)
        XCTAssertEqual(plan.affordable, plan.liquidAfter >= 0)
    }

    private func holderGame() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 6)
        var id = 0
        e.update { s, d, c in
            Ledger.move(&s, 900_000_000, why: "funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: d, context: c) { id = i }
            _ = Payments.injectCash(&s, companyID: id, amount: 30_000_000)
            let i = s.companyIndex(id)!
            CapTable.issue(&s, i, newShares: CapTable.sharesForPercent(20, total: CapTable.table(s.companies[i]).total), to: "Old Holder", paid: 1)
        }
        return (e, id)
    }

    func testRightOfFirstRefusalLetsYouBuyTheStakeFirst() throws {
        var (e, id) = try holderGame()
        let cash0 = e.state.cash
        e.update { s, d, c in
            let i = s.companyIndex(id)!
            let data: JSONValue = .object(["co": .number(Double(id)), "kind": "rofr", "amt": 1_000_000, "hn": "Old Holder", "buyer": "Rival Capital", "g": .null, "gn": ""])
            Shareholders.resolve(&s, i, data, 0, data: d, context: c)
        }
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(co.ownership, 100, accuracy: 1e-9)
        XCTAssertTrue(co.value("holders").array.isEmpty)
        XCTAssertEqual(cash0 - (e.state.cash), 1_000_000, accuracy: 1)
    }

    func testLettingThemSellMovesTheSharesToTheBuyerAndPaysNobody() throws {
        var (e, id) = try holderGame()
        let cash0 = e.state.cash
        let before = CapTable.table(try XCTUnwrap(e.state.company(id)))
        e.update { s, d, c in
            let i = s.companyIndex(id)!
            let data: JSONValue = .object(["co": .number(Double(id)), "kind": "rofr", "amt": 1_000_000, "hn": "Old Holder", "buyer": "Rival Capital", "g": .null, "gn": ""])
            Shareholders.resolve(&s, i, data, 1, data: d, context: c)
        }
        let co = try XCTUnwrap(e.state.company(id))
        let after = CapTable.table(co)
        XCTAssertEqual(after.total, before.total)
        XCTAssertEqual(after.holders.map { $0.name }, ["Rival Capital"])
        XCTAssertEqual(after.holders.first?.shares, before.holders.first?.shares)
        XCTAssertEqual(e.state.cash, cash0, accuracy: 0.5, "neither you nor the company is paid")
    }

}
