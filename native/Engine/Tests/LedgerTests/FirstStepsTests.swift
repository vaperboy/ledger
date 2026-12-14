import XCTest
import GameCore
import Countries
@testable import Finance
@testable import Businesses
@testable import Simulation

final class FirstStepsTests: XCTestCase {
    private func fresh() throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 21, story: .loan, tradeID: "cafe")
        e.update { s, data, ctx in
            Tutorial.finish(&s)
            Ledger.move(&s, 80_000_000, why: "Test funds")
            _ = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx)
        }
        XCTAssertEqual(e.state.companies.first?.status, .setup)
        return e
    }

    private func done(_ e: GameEngine) -> [FirstSteps.Step: Bool] {
        Dictionary(uniqueKeysWithValues: e.firstSteps.map { ($0.step, $0.done) })
    }

    func testFiveStepsInOrder() {
        XCTAssertEqual(FirstSteps.Step.allCases, [.openBusiness, .hire, .setPrice, .weeklyProfit, .repayInstalment])
    }

    func testNothingIsDoneAtTheStartAndCardShows() throws {
        let e = try fresh()
        XCTAssertTrue(done(e).values.allSatisfy { !$0 })
        XCTAssertTrue(e.firstStepsVisible)
        XCTAssertTrue(e.firstStepsReady.isEmpty)
    }

    func testCardHidesWhileTutorialRuns() throws {
        var e = try fresh()
        e.update { s, _, _ in Tutorial.start(&s) }
        XCTAssertFalse(e.firstStepsVisible)
    }

    func testOpenBusinessTicksWhenCompanyOpens() throws {
        var e = try fresh()
        XCTAssertEqual(done(e)[.openBusiness], false)
        e.update { s, _, _ in for i in s.companies.indices { s.companies[i].status = .open } }
        XCTAssertEqual(done(e)[.openBusiness], true)
    }

    func testHireTicksWhenStaffJoin() throws {
        var e = try fresh()
        XCTAssertEqual(done(e)[.hire], false)
        e.update { s, _, _ in
            let id = s.companies[0].id
            var m = StaffMember(raw: [:])
            m.id = s.makeID(); m.role = "barista"; m.monthlyWage = 1000
            s.hireStaff(m, intoBusiness: id)
        }
        XCTAssertEqual(done(e)[.hire], true)
    }

    func testSetPriceTicksWhenPlayerPrices() throws {
        var e = try fresh()
        XCTAssertEqual(done(e)[.setPrice], false)
        let id = try XCTUnwrap(e.state.companies.first?.id)
        e.update { s, data, _ in
            Payments.injectCash(&s, companyID: id, amount: 6_000_000)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
            if let i = s.companyIndex(id) { s.companies[i].status = .open }
        }
        let item = try XCTUnwrap(e.salesItems(companyID: id).first)
        XCTAssertFalse(e.setItemPrice(companyID: id, itemID: item.id, price: item.price).isRefused)
        XCTAssertEqual(done(e)[.setPrice], true)
    }

    func testWeeklyProfitTicksOnAProfitableWeekReport() throws {
        var e = try fresh()
        XCTAssertEqual(done(e)[.weeklyProfit], false)
        e.update { s, _, _ in
            var losing = PeriodReport(kind: .week, id: 1, firstWeek: 1, lastWeek: 1, title: "", range: "")
            losing.group.pnl.revenue = 100
            losing.group.pnl.wages = 200
            Reports.setReports(&s, .week, [losing])
        }
        XCTAssertEqual(done(e)[.weeklyProfit], false)
        e.update { s, _, _ in
            var winning = PeriodReport(kind: .week, id: 2, firstWeek: 2, lastWeek: 2, title: "", range: "")
            winning.group.pnl.revenue = 500
            winning.group.pnl.wages = 200
            Reports.setReports(&s, .week, Reports.stored(s, .week) + [winning])
        }
        XCTAssertEqual(done(e)[.weeklyProfit], true)
    }

    func testRepayTicksWhenAnInstalmentIsPaid() throws {
        var e = try fresh()
        XCTAssertFalse(e.state.loans.isEmpty)
        XCTAssertEqual(done(e)[.repayInstalment], false)
        let loan = try XCTUnwrap(e.state.loans.first?.id)
        e.update { s, _, _ in s.cash += 50_000_000 }
        guard case .paid = e.payLoanInstalmentNow(loanID: loan) else { return XCTFail("instalment should be paid") }
        XCTAssertEqual(done(e)[.repayInstalment], true)
    }

    func testClearedLoanStaysRepaid() throws {
        var e = try fresh()
        e.update { s, _, _ in FirstSteps.sync(&s) }
        e.update { s, _, _ in s.loans = []; FirstSteps.sync(&s) }
        XCTAssertEqual(done(e)[.repayInstalment], true)
    }

    func testRewardIsClaimableOnceAndPaysXP() throws {
        var e = try fresh()
        e.update { s, _, _ in for i in s.companies.indices { s.companies[i].status = .open } }
        XCTAssertEqual(e.firstStepsReady.map { $0.step }, [.openBusiness])
        let before = PlayerLevel.info(e.state).xp
        guard case .claimed(let step, _, let xp, let gold) = e.claimFirstStep(.openBusiness) else { return XCTFail("should claim") }
        XCTAssertEqual(step, .openBusiness)
        XCTAssertEqual(xp, FirstSteps.xp)
        XCTAssertEqual(gold, FirstSteps.gold)
        XCTAssertGreaterThan(xp, 0)
        XCTAssertGreaterThan(PlayerLevel.info(e.state).xp, before)
        XCTAssertEqual(e.claimFirstStep(.openBusiness), .notReady)
        XCTAssertTrue(e.firstStepsReady.isEmpty)
    }

    func testUnfinishedStepCannotBeClaimed() throws {
        var e = try fresh()
        XCTAssertEqual(e.claimFirstStep(.hire), .notReady)
    }

    func testCardDisappearsForGoodWhenAllClaimed() throws {
        var e = try fresh()
        e.update { s, _, _ in
            for i in s.companies.indices { s.companies[i].status = .open }
            let id = s.companies[0].id
            var m = StaffMember(raw: [:])
            m.id = s.makeID(); m.role = "barista"; m.monthlyWage = 1000
            s.hireStaff(m, intoBusiness: id)
            s.companies[0].set("chose", 1)
            var r = PeriodReport(kind: .week, id: 1, firstWeek: 1, lastWeek: 1, title: "", range: "")
            r.group.pnl.revenue = 500
            Reports.setReports(&s, .week, [r])
            s.loans = []
            s.rest[FirstSteps.storeKey] = .object(["lr": .number(1)])
        }
        for step in FirstSteps.Step.allCases { e.claimFirstStep(step) }
        XCTAssertFalse(e.firstStepsVisible)
        e.update { s, _, _ in s.week = 1; FirstSteps.sync(&s) }
        XCTAssertFalse(e.firstStepsVisible)
    }

    func testCardGivesUpAfterTheCutoffButKeepsReadyRewards() throws {
        var e = try fresh()
        e.update { s, _, _ in s.week = FirstSteps.giveUpWeek }
        XCTAssertFalse(e.firstStepsVisible)
        e.update { s, _, _ in for i in s.companies.indices { s.companies[i].status = .open } }
        XCTAssertTrue(e.firstStepsVisible)
    }

    func testSyncDoesNotWriteWhenNothingChanged() throws {
        var e = try fresh()
        e.update { s, _, _ in s.loans = []; s.rest[FirstSteps.storeKey] = nil; FirstSteps.sync(&s) }
        XCTAssertNil(e.state.rest[FirstSteps.storeKey]?["c"].array.first)
    }
}
