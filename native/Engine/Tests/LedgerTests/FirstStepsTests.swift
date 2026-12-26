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
        XCTAssertEqual(FirstSteps.Step.allCases, [.openBusiness, .setPrice, .nextDay, .firstSale, .hire])
    }

    func testNothingIsDoneAtTheStartAndCardShows() throws {
        let e = try fresh()
        XCTAssertTrue(done(e).values.allSatisfy { !$0 })
        XCTAssertTrue(e.firstStepsVisible)
        XCTAssertTrue(e.firstStepsReady.isEmpty)
    }

    func testCardShowsWhileTheTutorialRuns() throws {
        var e = try fresh()
        e.update { s, _, _ in Tutorial.start(&s) }
        XCTAssertTrue(e.firstStepsVisible)
    }

    func testEveryStepSaysWhyAndWhatTheButtonDoes() {
        for step in FirstSteps.Step.allCases {
            XCTAssertFalse(step.why.isEmpty)
            XCTAssertFalse(step.action.isEmpty)
        }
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

    func testNextDayTicksOnceADayIsPlayed() throws {
        var e = try fresh()
        XCTAssertEqual(done(e)[.nextDay], false)
        e.nextDay()
        XCTAssertEqual(done(e)[.nextDay], true)
    }

    func testFirstSaleIsRewardedOnce() throws {
        var e = try fresh()
        XCTAssertEqual(done(e)[.firstSale], false)
        let before = PlayerLevel.info(e.state).xp
        var first = false
        var again = true
        e.update { s, _, _ in
            first = FirstSale.claim(&s)
            again = FirstSale.claim(&s)
        }
        XCTAssertTrue(first)
        XCTAssertFalse(again)
        XCTAssertEqual(done(e)[.firstSale], true)
        XCTAssertEqual(PlayerLevel.info(e.state).xp, before + FirstSale.xp)
        XCTAssertEqual(e.claimFirstStep(.firstSale), .notReady)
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
            s.day = 1
            _ = FirstSale.claim(&s)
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

    func testAPlayerWithSeveralCompaniesSeesNoFirstSteps() throws {
        var e = try fresh()
        e.update { s, data, ctx in
            _ = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx)
            for i in s.companies.indices { s.companies[i].status = .open }
        }
        XCTAssertGreaterThanOrEqual(e.state.companies.count, FirstSteps.experiencedCompanies)
        XCTAssertFalse(e.firstStepsVisible)
    }

    func testAHighLevelPlayerSeesNoFirstSteps() throws {
        var e = try fresh()
        e.update { s, _, _ in
            for i in s.companies.indices { s.companies[i].status = .open }
            PlayerLevel.award(&s, PlayerLevel.threshold(FirstSteps.experiencedLevel))
        }
        XCTAssertFalse(e.firstStepsVisible)
    }

    func testDoneStepsAreStillPaidOnceWhenTheListGoesAway() throws {
        var e = try fresh()
        e.update { s, _, _ in
            for i in s.companies.indices { s.companies[i].status = .open }
            s.day = 1
            PlayerLevel.award(&s, PlayerLevel.threshold(FirstSteps.experiencedLevel))
        }
        XCTAssertFalse(e.firstStepsVisible)
        let before = e.state
        let xp = PlayerLevel.info(e.state).xp
        e.syncMissions()
        XCTAssertEqual(PlayerLevel.info(e.state).xp, xp + 2 * FirstSteps.xp)
        XCTAssertEqual(FirstSteps.goldNewlyPaid(from: before, to: e.state), [.openBusiness, .nextDay])
        XCTAssertTrue(e.firstStepsReady.isEmpty)
        XCTAssertFalse(e.owesFirstStepLeftovers)
        let loaded = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        var reloaded = GameEngine(state: loaded, data: e.data, events: e.events, marketing: e.marketing)
        let paid = reloaded.state
        reloaded.syncMissions()
        XCTAssertEqual(PlayerLevel.info(reloaded.state).xp, xp + 2 * FirstSteps.xp)
        XCTAssertTrue(FirstSteps.goldNewlyPaid(from: paid, to: reloaded.state).isEmpty)
    }

    func testAnOldSaveThatAlreadyClaimedIsNotPaidAgain() throws {
        var e = try fresh()
        e.update { s, _, _ in for i in s.companies.indices { s.companies[i].status = .open } }
        e.claimFirstStep(.openBusiness)
        e.update { s, _, _ in PlayerLevel.award(&s, PlayerLevel.threshold(FirstSteps.experiencedLevel)) }
        let xp = PlayerLevel.info(e.state).xp
        e.syncMissions()
        XCTAssertEqual(PlayerLevel.info(e.state).xp, xp)
    }

    func testSyncDoesNotWriteWhenNothingChanged() throws {
        var e = try fresh()
        e.update { s, _, _ in s.rest[FirstSteps.storeKey] = nil; FirstSteps.sync(&s) }
        XCTAssertNil(e.state.rest[FirstSteps.storeKey]?["c"].array.first)
    }
}
