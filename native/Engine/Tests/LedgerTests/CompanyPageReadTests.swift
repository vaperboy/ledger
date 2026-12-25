import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Production
import Property
@testable import Simulation

final class CompanyPageReadTests: XCTestCase {
    func testStockRunsOutFirstAndLostCustomers() throws {
        var e = try ScenarioTests.engine("UK")
        let id = ScenarioTests.start(&e, "cafe")
        _ = e.quickSetup(companyID: id)
        _ = e.openCompany(companyID: id)
        e.playDaysAttended(70)
        let rows = e.stockOutlook(companyID: id, supplies: true)
        let days = rows.compactMap(\.daysLeft)
        XCTAssertEqual(days, days.sorted())
        XCTAssertTrue(rows.allSatisfy { $0.perDay >= 0 && $0.onHand >= 0 })
        let lost = e.lostCustomers(companyID: id)
        XCTAssertGreaterThanOrEqual(lost.queueLastWeek, 0)
        XCTAssertGreaterThanOrEqual(lost.soldOutLastWeek, 0)
    }

    func testFoodMadeFreshEveryDayIsNeverCalledRunningOut() throws {
        var e = try ScenarioTests.engine("UK")
        let id = ScenarioTests.start(&e, "cafe")
        _ = e.quickSetup(companyID: id)
        _ = e.openCompany(companyID: id)
        e.playDaysAttended(28)
        let company = try XCTUnwrap(e.state.company(id))
        let fresh = e.stockOutlook(companyID: id, supplies: false).filter { row in
            ItemModels.record(company, itemID: row.id).map(ItemModels.isMadeFresh) == true
        }
        XCTAssertFalse(fresh.isEmpty)
        XCTAssertTrue(fresh.allSatisfy { $0.daysLeft == nil })
        XCTAssertFalse(e.stockOutlook(companyID: id, supplies: true).filter { $0.kind == .supply }.isEmpty)
    }

    func testAddButtonsUseTheRightArticle() {
        XCTAssertEqual(SalesWords.withArticle("item"), "an item")
        XCTAssertEqual(SalesWords.withArticle("product"), "a product")
    }

    func testTheFactoryFlowNamesTheSlowestStep() throws {
        var e = try BuildTestSupport.engine()
        let setup = try ProductionTestSupport.setup(&e)
        let line = try e.startProductionLine(building: setup.farm, recipeID: "extract-grain").get()
        let idle = try XCTUnwrap(e.productionFlow(line: line))
        XCTAssertNotEqual(idle.slowest, nil)
        XCTAssertEqual(idle.batches, 0)
    }

    func testTheClubsNextMatchIsTheOnePlayed() throws {
        var e = try SpecialTradesTests.engine("NO")
        guard case .ok(let id) = e.foundClub(countryCode: "NO", allowRetired: true) else { return XCTFail("no club") }
        var checked = 0
        for _ in 0..<60 where checked < 6 {
            guard let next = e.clubNextFixture(companyID: id) else { SpecialTradesTests.play(&e, days: 7); continue }
            SpecialTradesTests.play(&e, days: 7 * max(1, next.weeksAway))
            guard let last = e.clubLastMatch(companyID: id) else { continue }
            XCTAssertEqual(last.opponent, next.opponent)
            XCTAssertEqual(last.home, next.home)
            checked += 1
        }
        XCTAssertGreaterThanOrEqual(checked, 3)
    }

    func testAbroadFactsAndTrialComeFromTheModel() throws {
        var e = try ScenarioTests.engine("UK")
        let cafe = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in s.companies[s.companyIndex(cafe)!].reputation = 60; s.companies[s.companyIndex(cafe)!].status = .open }
        let option = try XCTUnwrap(e.abroadOptions(companyID: cafe).first)
        let facts = try XCTUnwrap(e.abroadFacts(companyID: cafe, countryCode: option.countryCode))
        XCTAssertGreaterThan(facts.payThere, 0)
        XCTAssertGreaterThan(facts.payHome, 0)
        XCTAssertTrue(facts.requirements.first { $0.kind == .reputation }!.met)
        let before = e.state.cash
        let result = try XCTUnwrap(e.abroadTrial(companyID: cafe, countryCode: option.countryCode)).run()
        XCTAssertNotEqual(result.weeklyHome, 0)
        XCTAssertNotEqual(result.weeklyThere, 0)
        XCTAssertEqual(e.state.cash, before)
    }

    func testTheAbroadTrialCafeSellsThere() throws {
        var e = try ScenarioTests.engine("UK")
        let cafe = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in s.companies[s.companyIndex(cafe)!].reputation = 60; s.companies[s.companyIndex(cafe)!].status = .open; PlayerLevel.award(&s, PlayerLevel.threshold(LevelGates.level(.abroad))) }
        let option = try XCTUnwrap(e.abroadOptions(companyID: cafe).first)
        let job = try XCTUnwrap(e.abroadTrial(companyID: cafe, countryCode: option.countryCode)).there
        var trial = GameEngine(state: job.state, data: job.data, events: job.events, marketing: job.marketing)
        var id = 0
        trial.update { s, d, ctx in
            StartTrialWorld.strip(&s)
            Ledger.move(&s, 20_000_000_000, why: "Trial run")
            guard case .success(let i) = CompanySetup.create(&s, tradeID: job.tradeID, cityID: job.cityID, size: job.size, countryCode: job.countryCode, data: d, context: ctx) else { return }
            id = i
            s.cash = job.invest
            _ = CompanyAssembly.assemble(&s, data: d, companyID: i, pick: job.pick, choices: job.choices, mode: .firstRun)
        }
        XCTAssertNotEqual(id, 0)
        SpecialTradesTests.play(&trial, days: 7 * 12)
        let co = try XCTUnwrap(trial.state.company(id))
        print("abroad", co.status, co.activity.total, job.invest, trial.state.cash)
        XCTAssertGreaterThan(co.activity.total["sales"] ?? co.activity.total["rev"] ?? 0, 0)
    }
}
