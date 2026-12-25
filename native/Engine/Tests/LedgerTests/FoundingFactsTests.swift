import XCTest
import GameCore
import Countries
@testable import Businesses
@testable import Simulation

final class FoundingFactsTests: XCTestCase {
    func testHowCrowdedATradeIs() throws {
        let e = try GameEngine.newGame(countryCode: "NO", playerName: "T", seed: 3, story: .fresh)
        let c = try XCTUnwrap(e.tradeCrowding(tradeID: "barber", day: 20_800))
        XCTAssertGreaterThan(c.open, 0)
        XCTAssertGreaterThanOrEqual(c.room, 0)
        XCTAssertLessThanOrEqual(c.share, 1)
    }

    func testBrandAndOwnNameAreTriedSideBySide() throws {
        var e = try ScenarioTests.engine()
        _ = ScenarioTests.start(&e, "barber")
        let brand = try XCTUnwrap(e.franchiseBrands().first { $0.tradeID == "cafe" } ?? e.franchiseBrands().first)
        let trial = try XCTUnwrap(e.franchiseTrial(brandID: brand.id))
        let out = trial.run(weeks: 12)
        XCTAssertEqual(out.brand.count, 13)
        XCTAssertEqual(out.own.count, 13)
        XCTAssertLessThan(out.brand[0], out.own[0])
        XCTAssertEqual(out, trial.run(weeks: 12))
    }
}

extension FoundingFactsTests {
    func testTheChosenColourAndSignStayWithTheCompany() throws {
        var e = try ScenarioTests.engine()
        _ = ScenarioTests.start(&e, "cafe")
        var choices = SetupChoices()
        choices.colour = "club"
        choices.sign = "neon"
        let out = try e.startCompanyChoosingPremises(tradeID: "barber", cityID: e.state.player.cityID, size: nil, name: "Kip", pick: nil, choices: choices).get()
        XCTAssertEqual(e.state.company(out.companyID)?.value("hue").string, "club")
        XCTAssertEqual(e.state.company(out.companyID)?.value("sign").string, "neon")
    }
}

extension FoundingFactsTests {
    func testWhatABrandDecidesComesFromItsStandards() throws {
        let e = try ScenarioTests.engine()
        var seen = 0
        for b in e.franchiseBrands() {
            let rules = try XCTUnwrap(e.franchiseRules(brandID: b.id))
            seen += rules.ways.count
        }
        XCTAssertGreaterThan(seen, 0)
    }
}

extension FoundingFactsTests {
    func testTheSuggestedNameStaysTheSameAndIsTheOneFounded() throws {
        var e = try ScenarioTests.engine()
        let first = try XCTUnwrap(e.suggestedCompanyName(tradeID: "barber"))
        XCTAssertFalse(first.isEmpty)
        XCTAssertEqual(e.suggestedCompanyName(tradeID: "barber"), first)
        let out = try e.startCompanyChoosingPremises(tradeID: "barber", cityID: e.state.player.cityID, size: nil, name: first, pick: nil).get()
        XCTAssertEqual(e.state.company(out.companyID)?.name, first)
    }

    func testMonthlyWagesFollowTheChosenTeam() throws {
        let e = try ScenarioTests.engine()
        let city = e.state.player.cityID
        let plan = try XCTUnwrap(e.newCompanyPlan(tradeID: "cafe", cityID: city, size: 1))
        XCTAssertLessThan(plan.estimate.minimumPayroll, plan.estimate.firstPayroll)
        XCTAssertLessThan(plan.estimate.coreHeads, plan.estimate.heads)
        let core = try XCTUnwrap(e.monthlyFixedCostEstimate(tradeID: "cafe", cityID: city, team: .minimum))
        let full = try XCTUnwrap(e.monthlyFixedCostEstimate(tradeID: "cafe", cityID: city, team: .standard))
        XCTAssertLessThan(core.total, full.total)
        XCTAssertLessThan(core.staffCount, full.staffCount)
        let coreWages = try XCTUnwrap(core.lines.first { $0.id == "wages" }?.amount)
        let fullWages = try XCTUnwrap(full.lines.first { $0.id == "wages" }?.amount)
        XCTAssertLessThan(coreWages, fullWages)
    }

    func testWhatYouPayNowIsFeesPlusYourMoneyInTheCompany() throws {
        let e = try ScenarioTests.engine()
        for trade in ["cafe", "barber", "tutor"] {
            let plan = try XCTUnwrap(e.newCompanyPlan(tradeID: trade, cityID: e.state.player.cityID, size: 1))
            XCTAssertNil(plan.firstRun)
            XCTAssertEqual(plan.payNow, plan.feesNow + plan.ownMoneyIn, accuracy: 0.001)
            XCTAssertEqual(plan.isShortOfMoney, plan.available < plan.total + plan.registrationAndCapital)
        }
    }
}
