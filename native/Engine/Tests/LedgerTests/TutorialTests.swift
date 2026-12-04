import XCTest
import GameCore
import Countries
@testable import Businesses
import Simulation

final class TutorialTests: XCTestCase {
    private func fresh(_ trade: String = "cafe", seed: Int = 11) throws -> GameEngine {
        try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: seed, story: .fresh, tradeID: trade, tutorial: true)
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
        while let step = e.tutorialStep, shown.count < 12 {
            shown.append(step)
            switch step {
            case .setPrice:
                let item = try XCTUnwrap(e.salesItems(companyID: id).first { $0.priceSetter.isOwner }, trade)
                XCTAssertFalse(e.setItemPrice(companyID: id, itemID: item.id, price: item.price).isRefused, trade)
            case .buyStock: e.tutorialSaw(.stock)
            case .hire: e.tutorialSaw(.hiring)
            case .equipment: e.tutorialSaw(.equipment)
            case .nextDay: e.nextDay()
            case .readResult: e.tutorialSaw(.result)
            }
            XCTAssertNotEqual(e.tutorialStep, step, "\(trade): \(step) did not complete")
        }
        return shown
    }

    func testStepsTeachTheLoopInOrder() {
        XCTAssertEqual(TutorialStep.allCases, [.setPrice, .buyStock, .hire, .equipment, .nextDay, .readResult])
        XCTAssertEqual(Tutorial.stepCount, 6)
    }

    func testFreshGameStartsOnPricingAndOtherStartsHaveNone() throws {
        let e = try fresh()
        XCTAssertEqual(e.tutorialStep, .setPrice)
        XCTAssertEqual(e.tutorialPosition, 1)
        let loan = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 11)
        XCTAssertTrue(loan.tutorialComplete)
    }

    func testEveryStarterTradeCompletesEveryStepAtLevelOne() throws {
        for trade in TradeUnlocks.starterIDs {
            var e = try fresh(trade, seed: 5)
            XCTAssertEqual(e.playerLevel.level, 1, trade)
            let shown: [TutorialStep] = try walk(&e, trade: trade)
            XCTAssertTrue(e.tutorialComplete, trade)
            XCTAssertEqual(shown.first, .setPrice, trade)
            XCTAssertTrue(shown.contains(.buyStock) && shown.contains(.nextDay) && shown.last == .readResult, "\(trade): \(shown)")
            for step in TutorialStep.allCases where !shown.contains(step) {
                XCTAssertTrue(e.tutorialCannotBeDoneReason(step, trade: trade), "\(trade) skipped \(step)")
            }
        }
    }

    func testCafeShowsAllSixSteps() throws {
        var e = try fresh()
        XCTAssertEqual(try walk(&e, trade: "cafe"), TutorialStep.allCases)
        XCTAssertTrue(e.tutorialComplete)
    }

    func testKeepingTheShownPriceCounts() throws {
        var e = try fresh()
        try priced(&e)
        XCTAssertEqual(e.tutorialStep, .buyStock)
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
        e.tutorialSaw(.hiring)
        e.tutorialSaw(.equipment)
        e.tutorialSaw(.result)
        XCTAssertEqual(e.tutorialStep, .setPrice)
        e.nextDay()
        XCTAssertEqual(e.tutorialStep, .setPrice, "a day played never stands in for pricing")
    }

    func testNextDayDoesNotSkipTheStepsBeforeIt() throws {
        var e = try at(.buyStock)
        e.nextDay()
        XCTAssertEqual(e.tutorialStep, .buyStock)
    }

    func testNextDayLeadsToReadingTheResult() throws {
        var e = try at(.nextDay)
        e.nextDay()
        XCTAssertEqual(e.tutorialStep, .readResult)
        e.tutorialSaw(.result)
        XCTAssertTrue(e.tutorialComplete)
    }

    func testNothingToPricePassesThePriceStep() throws {
        var e = try fresh()
        let id = try companyID(e)
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].managerID = 999_999 } }
        e.settleTutorial()
        XCTAssertEqual(e.tutorialStep, .buyStock, "a manager sets the prices, so there is nothing for the player to set")
    }

    func testOldSavesResumeOnTheNearestStep() throws {
        var e = try fresh()
        let old: [(String, TutorialStep)] = [("pickSupplier", .setPrice), ("openCompany", .setPrice), ("openInbox", .readResult), ("readInbox", .readResult), ("claimGoal", .readResult)]
        for (raw, step) in old {
            e.update { s, _, _ in s.rest[Tutorial.key] = .object(["step": .string(raw)]) }
            XCTAssertEqual(e.tutorialStep, step, raw)
        }
    }

    func testChoosingASupplierNeverMovesTheGuide() throws {
        var e = try fresh()
        let id = try companyID(e)
        if let row = e.supplyLines(companyID: id).flatMap({ $0.rows }).first(where: { $0.canSwitch }),
           let change = row.offers.first(where: { !$0.isCurrent && $0.blocked == nil })?.change {
            _ = e.chooseSupply(companyID: id, change: change)
        }
        XCTAssertEqual(e.tutorialStep, .setPrice)
    }

    func testReadingMailNeverMovesTheGuide() throws {
        var e = try fresh()
        e.update { s, _, _ in s.addMessage(from: "Bank", title: "First news", body: "Info") }
        let id = try XCTUnwrap(e.state.inbox.first { !$0.isRead }?.id)
        e.markMessageRead(id)
        XCTAssertTrue(e.state.inbox.first { $0.id == id }?.isRead ?? false)
        XCTAssertEqual(e.tutorialStep, .setPrice)
    }

    func testSkipEndsTheTutorialAtAnyStep() throws {
        var e = try at(.hire)
        e.tutorialFinish()
        XCTAssertTrue(e.tutorialComplete)
        XCTAssertNil(e.tutorialPosition)
    }

    func testStateSurvivesASaveRoundTrip() throws {
        let e = try at(.equipment)
        let data = try JSONEncoder().encode(e.state)
        let back = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(Tutorial.step(back), .equipment)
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

    func testReplayStartsAgainFromTheFirstStepEvenAfterASkip() throws {
        var e = try fresh()
        e.tutorialFinish()
        e.tutorialRestart()
        XCTAssertEqual(e.tutorialStep, .setPrice)
        XCTAssertEqual(e.tutorialPosition, 1)
    }

    func testAStepThatCanNoLongerBeDoneDoesNotTrapThePlayer() throws {
        var e = try at(.buyStock)
        e.update { s, _, _ in s.companies.removeAll() }
        e.settleTutorial()
        XCTAssertTrue(e.tutorialComplete)
    }
}

private extension GameEngine {
    func tutorialCannotBeDoneReason(_ step: TutorialStep, trade: String) -> Bool {
        guard let co = tutorialCompany else { return false }
        switch step {
        case .hire: return hireBlock(companyID: co.id) != nil
        case .equipment:
            let r = equipmentRelevance(companyID: co.id)
            return !(r.machines || r.vehicles || r.software)
        default: return false
        }
    }
}
