import XCTest
import GameCore
import Countries
@testable import Businesses
import Simulation

final class TutorialTests: XCTestCase {
    private func fresh(_ trade: String = "cafe", seed: Int = 11) throws -> GameEngine {
        try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed, story: .fresh, tradeID: trade, tutorial: true)
    }

    private func companyID(_ e: GameEngine) throws -> Int { try XCTUnwrap(e.state.companies.first?.id) }

    private func priced(_ e: inout GameEngine) throws {
        let id = try companyID(e)
        let item = try XCTUnwrap(e.salesItems(companyID: id).first)
        XCTAssertFalse(e.setItemPrice(companyID: id, itemID: item.id, price: item.price).isRefused)
    }

    private func at(_ target: TutorialStep, _ trade: String = "cafe") throws -> GameEngine {
        var e = try fresh(trade)
        e.update { s, _, _ in
            for step in TutorialStep.allCases {
                if Tutorial.step(s) == target { break }
                Tutorial.advance(&s, from: step)
            }
        }
        XCTAssertEqual(e.tutorialStep, target)
        return e
    }

    private func walk(_ e: inout GameEngine, trade: String) throws -> [TutorialStep] {
        let id = try companyID(e)
        var shown: [TutorialStep] = []
        while let step = e.tutorialStep, shown.count < 20 {
            shown.append(step)
            switch step {
            case .chooseTrade, .setUpCompany, .signCompany: XCTFail("a company is open: \(step)")
            case .pickProduct:
                let item = try XCTUnwrap(e.tutorialCompany.flatMap { e.salesItemChoices(companyID: $0.id).first })
                _ = e.setItemOffered(companyID: try XCTUnwrap(e.tutorialCompany).id, itemID: item.id, on: true)
            case .setPrice:
                let item = try XCTUnwrap(e.salesItems(companyID: id).first { $0.priceSetter.isOwner }, trade)
                XCTAssertFalse(e.setItemPrice(companyID: id, itemID: item.id, price: item.price).isRefused, trade)
            case .nextDay: e.nextDay()
            default: e.tutorialAdvance(from: step)
            }
            XCTAssertNotEqual(e.tutorialStep, step, "\(trade): \(step) did not complete")
        }
        return shown
    }

    private func addWorker(_ e: inout GameEngine) {
        e.update { s, _, _ in
            var m = StaffMember(raw: ["name": .string("Kim")])
            m.id = 990_001
            m.role = "barista"
            m.monthlyWage = 1_000
            s[staffAt: 0].append(m)
        }
    }

    func testStepsTeachTheLoopInOrder() {
        XCTAssertEqual(TutorialStep.allCases, [.chooseTrade, .setUpCompany, .signCompany, .findPlace, .buyGear, .pickProduct, .orderGoods, .openDoors, .setPrice, .nextDay, .marketing, .customers, .suppliers, .hire, .team,
                                               .money, .phone, .bank, .tax, .insurance, .goal, .map, .finish])
        XCTAssertEqual(Tutorial.stepCount, 23)
    }

    func testFreshGameStartsOnPricingAndOtherStartsHaveNone() throws {
        let e = try fresh()
        XCTAssertEqual(e.tutorialStep, .setPrice)
        XCTAssertEqual(e.tutorialPosition, 9)
        let loan = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 11)
        XCTAssertTrue(loan.tutorialComplete)
    }

    func testEveryStarterTradeCompletesEveryStepAtLevelOne() throws {
        for trade in TradeUnlocks.starterIDs {
            var e = try fresh(trade, seed: 5)
            XCTAssertEqual(e.playerLevel.level, 1, trade)
            let shown: [TutorialStep] = try walk(&e, trade: trade)
            XCTAssertTrue(e.tutorialComplete, trade)
            XCTAssertEqual(shown.first, .setPrice, trade)
            XCTAssertTrue(shown.last == .finish, "\(trade): \(shown)")
            for step in TutorialStep.allCases where !shown.contains(step) && !step.isFounding {
                XCTAssertTrue(e.tutorialCannotBeDoneReason(step, trade: trade), "\(trade) skipped \(step)")
            }
        }
    }

    func testCafeShowsTheWholeStoryOfAnOpenCompany() throws {
        var e = try fresh()
        let shown = try walk(&e, trade: "cafe")
        XCTAssertEqual(Array(shown.prefix(3)), [.setPrice, .nextDay, .marketing])
        for step in [TutorialStep.suppliers, .hire, .money, .bank, .tax, .goal] { XCTAssertTrue(shown.contains(step), "\(step): \(shown)") }
        XCTAssertEqual(shown.last, .finish)
        XCTAssertTrue(e.tutorialComplete)
    }

    func testHiringSomeoneCompletesTheHireStep() throws {
        var e = try at(.hire)
        e.settleTutorial()
        XCTAssertEqual(e.tutorialStep, .hire)
        addWorker(&e)
        XCTAssertTrue(e.tutorialNeedsSettle)
        e.settleTutorial()
        XCTAssertEqual(e.tutorialStep, .team)
    }

    func testHireCanBePutOffAndAnEmptyTeamIsNotShown() throws {
        var e = try at(.hire)
        e.tutorialAdvance(from: .hire)
        let id = try companyID(e)
        let empty: Bool = e.state.company(id).map { e.state.staff(of: $0).isEmpty } ?? true
        XCTAssertEqual(e.tutorialStep, empty ? .money : .team)
    }

    func testPhoneAndInsuranceAreOnlyTaughtWhenOpen() throws {
        let e = try fresh()
        XCTAssertEqual(e.tutorialCannotBeDone(.phone), !FeatureUnlocks.isUnlocked(.phone, e.state))
        XCTAssertEqual(e.tutorialCannotBeDone(.insurance), !FeatureUnlocks.isUnlocked(.insurance, e.state) || !FeatureUnlocks.isUnlocked(.phone, e.state))
        XCTAssertFalse(e.tutorialCannotBeDone(.bank))
        XCTAssertFalse(e.tutorialCannotBeDone(.tax))
        XCTAssertFalse(e.tutorialCannotBeDone(.goal))
    }

    func testKeepingTheShownPriceCounts() throws {
        var e = try fresh()
        try priced(&e)
        XCTAssertEqual(e.tutorialStep, .nextDay)
    }

    func testARefusedPriceKeepsTheStep() throws {
        var e = try fresh()
        let id = try companyID(e)
        let item = try XCTUnwrap(e.salesItems(companyID: id).first)
        XCTAssertTrue(e.setItemPrice(companyID: id, itemID: item.id, price: -1).isRefused)
        XCTAssertEqual(e.tutorialStep, .setPrice)
    }

    func testAPlaceSeenOutOfTurnChangesNothing() throws {
        var e = try fresh()
        e.tutorialSaw(.tradeList)
        e.tutorialSaw(.setupForm)
        e.tutorialAdvance(from: .hire)
        XCTAssertEqual(e.tutorialStep, .setPrice)
        e.nextDay()
        XCTAssertEqual(e.tutorialStep, .setPrice, "a day played never stands in for pricing")
    }

    func testNextDayDoesNotSkipTheStepsBeforeIt() throws {
        var e = try at(.hire)
        e.nextDay()
        XCTAssertEqual(e.tutorialStep, .hire)
    }

    func testNextDayMovesOnToTheCustomers() throws {
        var e = try at(.nextDay)
        e.nextDay()
        XCTAssertEqual(e.tutorialStep, .marketing)
        e.tutorialAdvance(from: .marketing)
        XCTAssertEqual(e.tutorialStep, .customers)
    }

    func testTheLastStepEndsTheTutorial() throws {
        var e = try at(.finish)
        e.tutorialAdvance(from: .finish)
        XCTAssertTrue(e.tutorialComplete)
    }

    func testPlayingADayOnTheLastStepAlsoEndsTheTutorial() throws {
        var e = try at(.finish)
        e.nextDay()
        XCTAssertTrue(e.tutorialComplete)
    }

    func testNothingToPricePassesThePriceStep() throws {
        var e = try fresh()
        let id = try companyID(e)
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.appointManager(personID: 999_999, ofBusiness: s.companies[i].id, monthlyWage: 0) } }
        e.settleTutorial()
        XCTAssertEqual(e.tutorialStep, .nextDay, "a manager sets the prices, so there is nothing for the player to set")
    }

    func testOldSavesResumeOnTheNearestStep() throws {
        var e = try fresh()
        let old: [(String, TutorialStep)] = [("pickSupplier", .setPrice), ("openCompany", .setPrice), ("buyStock", .hire), ("equipment", .team)]
        for (raw, step) in old {
            e.update { s, _, _ in s.rest[Tutorial.key] = .object(["step": .string(raw)]) }
            XCTAssertEqual(e.tutorialStep, step, raw)
        }
        for raw in ["readResult", "openInbox", "readInbox", "claimGoal"] {
            e.update { s, _, _ in s.rest[Tutorial.key] = .object(["step": .string(raw)]) }
            XCTAssertTrue(e.tutorialComplete, raw)
        }
    }

    func testReadingMailNeverMovesTheGuide() throws {
        var e = try fresh()
        e.update { s, _, _ in s.addMessage(from: "Bank", title: "First news", body: "Info") }
        let id = try XCTUnwrap(e.state.messages.first { !$0.isRead }?.id)
        e.markMessageRead(id)
        XCTAssertTrue(e.state.messages.first { $0.id == id }?.isRead ?? false)
        XCTAssertEqual(e.tutorialStep, .setPrice)
    }

    func testSkipEndsTheTutorialAtAnyStep() throws {
        var e = try at(.hire)
        e.tutorialFinish()
        XCTAssertTrue(e.tutorialComplete)
        XCTAssertNil(e.tutorialPosition)
    }

    func testStateSurvivesASaveRoundTrip() throws {
        let e = try at(.money)
        let data = try JSONEncoder().encode(e.state)
        let back = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(Tutorial.step(back), .money)
    }

    func testStandardTeamAndExtraEquipmentAreNeverBoughtForThePlayer() throws {
        var e = try fresh()
        let id = try companyID(e)
        XCTAssertTrue(e.quickSetup(companyID: id).isEmpty)
        var wide = SetupChoices()
        wide.team = .standard
        wide.optionalEquipment = true
        let held = e.tutorialLimited(wide)
        XCTAssertEqual(held.team, .minimum)
        XCTAssertFalse(held.optionalEquipment)
        e.tutorialFinish()
        XCTAssertEqual(e.tutorialLimited(wide).team, .minimum, "never bought for the player, tutorial or not")
    }

    private func firstRun(seed: Int = 11) throws -> GameEngine {
        try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed, story: .fresh, tutorial: true)
    }

    private func found(_ e: inout GameEngine, _ trade: String = "cafe") throws {
        let city = e.state.player.cityID
        let size = e.affordableStartSize(tradeID: trade, cityID: city)
        let result = e.startCompanyChoosingPremises(tradeID: trade, cityID: city, size: size, name: nil, pick: nil)
        guard case .success = result else { return XCTFail("could not found \(trade): \(result)") }
    }

    func testFirstRunHasSavingsAndNoCompanyAndStartsOnChoosingATrade() throws {
        let e = try firstRun()
        XCTAssertTrue(e.state.companies.isEmpty)
        XCTAssertGreaterThan(e.state.cash, 0)
        XCTAssertTrue(e.state.loans.isEmpty)
        XCTAssertEqual(e.tutorialStep, .chooseTrade)
        XCTAssertEqual(e.tutorialPosition, 1)
        XCTAssertTrue(e.tutorialFounding)
    }

    func testFoundingStepsWaitForThePlayerAndDoNotFinishWithoutACompany() throws {
        var e = try firstRun()
        e.settleTutorial()
        XCTAssertEqual(e.tutorialStep, .chooseTrade)
        e.tutorialSaw(.setupForm)
        XCTAssertEqual(e.tutorialStep, .chooseTrade, "a place seen out of turn changes nothing")
        e.tutorialSaw(.tradeList)
        XCTAssertEqual(e.tutorialStep, .setUpCompany)
        e.tutorialSaw(.setupForm)
        XCTAssertEqual(e.tutorialStep, .signCompany)
        e.settleTutorial()
        XCTAssertEqual(e.tutorialStep, .signCompany)
    }

    func testFoundingTheCompanyMovesTheGuideOnToPricingFromAnyFoundingStep() throws {
        for walked in 0...2 {
            var e = try firstRun()
            if walked >= 1 { e.tutorialSaw(.tradeList) }
            if walked >= 2 { e.tutorialSaw(.setupForm) }
            try found(&e)
            XCTAssertEqual(e.tutorialStep, .pickProduct, "after \(walked) founding steps")
        }
    }

    func testTheWholeFirstRunWalksFromChoosingATradeToPlayingADay() throws {
        var e = try firstRun()
        var shown: [TutorialStep] = []
        e.tutorialSaw(.tradeList)
        e.tutorialSaw(.setupForm)
        try found(&e)
        shown = try walk(&e, trade: "cafe")
        XCTAssertEqual(Array(shown.prefix(2)), [.pickProduct, .setPrice])
        XCTAssertEqual(shown.last, .finish)
        XCTAssertTrue(shown.contains(.suppliers) && shown.contains(.nextDay))
        XCTAssertTrue(e.tutorialComplete)
    }

    func testEveryTradeThePickerOffersCanBeFoundedAndLeavesTheFoundingSteps() throws {
        for country in ["UK", "NO"] {
            let base = try GameEngine.newTestGame(countryCode: country, playerName: "Tester", seed: 3, story: .fresh, tutorial: true)
            let offered = base.tradePickerRows().filter { $0.blocked == nil && $0.isFunded && $0.startUpCost != nil }.map { $0.tradeID }
            XCTAssertEqual(Set(offered), Set(GameEngine.startableTrades(countryCode: country).map { $0.id }), "\(country): the picker offers the starter trades the old first run offered")
            XCTAssertTrue(offered.contains("cafe"), country)
            for trade in offered {
                var e = base
                let city = e.state.player.cityID
                guard case .success(let out) = e.startCompanyChoosingPremises(tradeID: trade, cityID: city, size: e.affordableStartSize(tradeID: trade, cityID: city), name: nil, pick: nil) else {
                    XCTFail("\(country) \(trade) could not be founded"); continue
                }
                XCTAssertEqual(e.state.company(out.companyID)?.status, .open, "\(country) \(trade)")
                XCTAssertFalse(e.tutorialFounding, "\(country) \(trade)")
                if e.state.company(out.companyID)?.status != .open { XCTAssertNotEqual(e.tutorialStep, .setPrice, "\(country) \(trade) waits to be priced before it opens") }
            }
        }
    }

    func testSuppliersStepWaitsForTheSupplierList() throws {
        var e = try at(.suppliers)
        e.nextDay()
        XCTAssertEqual(e.tutorialStep, .suppliers)
        e.tutorialAdvance(from: .suppliers)
        XCTAssertEqual(e.tutorialStep, .hire)
    }

    func testOldSavesInTheirOwnStepsKeepThem() throws {
        for step in [TutorialStep.setPrice, .hire, .money, .nextDay] {
            var e = try fresh()
            e.update { s, _, _ in s.rest[Tutorial.key] = .object(["step": .string(step.rawValue)]) }
            e.settleTutorial()
            XCTAssertNotNil(e.tutorialStep, step.rawValue)
            let back = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
            XCTAssertEqual(Tutorial.step(back), e.tutorialStep)
        }
    }

    func testAnOldSaveWithNoCompanyAndAnOpenStepEndsTheTutorialAsBefore() throws {
        var e = try at(.hire)
        e.update { s, _, _ in s.companies.removeAll() }
        e.settleTutorial()
        XCTAssertTrue(e.tutorialComplete)
    }

    func testAFoundingStepSavedWithACompanyAlreadyOpenResumesOnPricing() throws {
        var e = try fresh()
        e.update { s, _, _ in s.rest[Tutorial.key] = .object(["step": .string(TutorialStep.signCompany.rawValue)]) }
        e.settleTutorial()
        XCTAssertEqual(e.tutorialStep, .setPrice)
    }

    func testFirstRunSurvivesASaveRoundTripOnAFoundingStep() throws {
        var e = try firstRun()
        e.tutorialSaw(.tradeList)
        let back = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        XCTAssertEqual(Tutorial.step(back), .setUpCompany)
    }

    func testReplayStartsAgainFromTheFirstStepEvenAfterASkip() throws {
        var e = try fresh()
        e.tutorialFinish()
        e.tutorialRestart()
        XCTAssertEqual(e.tutorialStep, .setPrice)
        XCTAssertEqual(e.tutorialPosition, 9)
    }

    func testAStepThatCanNoLongerBeDoneDoesNotTrapThePlayer() throws {
        var e = try at(.hire)
        e.update { s, _, _ in s.companies.removeAll() }
        e.settleTutorial()
        XCTAssertTrue(e.tutorialComplete)
    }
}

private extension GameEngine {
    func tutorialCannotBeDoneReason(_ step: TutorialStep, trade: String) -> Bool {
        guard tutorialCompany != nil else { return false }
        return tutorialCannotBeDone(step) || step == .team
    }
}
