import XCTest
import Simulation
@testable import Ledger

@MainActor
final class FeedbackPlaceTests: XCTestCase {
    func testLabelKeepsATitleAsItIs() {
        XCTAssertEqual(FeedbackPlace.label(title: "Bank"), "Bank")
    }

    func testLabelCollapsesWhitespaceAndNewlines() {
        XCTAssertEqual(FeedbackPlace.label(title: "  All \n  businesses  "), "All businesses")
    }

    func testLabelOfAnEmptyTitleIsEmpty() {
        XCTAssertEqual(FeedbackPlace.label(title: "   "), "")
    }

    func testLabelIsCapped() {
        let long = String(repeating: "a", count: 200)
        XCTAssertEqual(FeedbackPlace.label(title: long).count, FeedbackPlace.limit)
    }

    func testBodyCarriesThePlaceInFront() {
        XCTAssertEqual(FeedbackPlace.body(place: "Bank", text: "It froze"), "[Bank] It froze")
    }

    func testBodyWithoutAPlaceIsTheText() {
        XCTAssertEqual(FeedbackPlace.body(place: "", text: "It froze"), "It froze")
    }

    func testBodyNeverPassesTheServerLimit() {
        let text = String(repeating: "x", count: FeedbackDraft.textLimit)
        XCTAssertEqual(FeedbackPlace.body(place: "Bank", text: text).count, FeedbackDraft.textLimit)
    }

    func testDraftSendsTextWithItsPlace() {
        let draft = FeedbackDraft(kind: .bug, text: "  It froze  ", screenshot: nil, device: FeedbackFixtures.device, place: "Goals")
        XCTAssertEqual(draft.sentText, "[Goals] It froze")
        XCTAssertTrue(draft.isReady)
    }

    func testDraftWithoutAPlaceSendsTrimmedText() {
        let draft = FeedbackDraft(kind: .idea, text: "  Rename a company  ", screenshot: nil, device: FeedbackFixtures.device)
        XCTAssertEqual(draft.sentText, "Rename a company")
    }

    func testModelPrefillsThePlaceFromTheScreenTitle() {
        let model = FeedbackModel(service: FakeFeedbackService(), device: FeedbackFixtures.device, screenshot: nil, place: "  Hire \n workers ")
        XCTAssertEqual(model.place, "Hire workers")
        model.text = "Button is cut off"
        XCTAssertEqual(model.draft.sentText, "[Hire workers] Button is cut off")
    }

    func testSubmittedFeedbackNamesTheScreen() async throws {
        let service = FakeFeedbackService()
        let model = FeedbackModel(service: service, device: FeedbackFixtures.device, screenshot: nil, place: "Marketing")
        model.text = "Wrong total"
        let sent = await model.send()
        XCTAssertTrue(sent)
        XCTAssertEqual(service.submitted.first?.sentText, "[Marketing] Wrong total")
    }
}

final class FirstStepsHomeTests: XCTestCase {
    private func line(_ step: FirstSteps.Step, done: Bool, claimed: Bool) -> FirstSteps.Line {
        FirstSteps.Line(step: step, done: done, claimed: claimed, xp: FirstSteps.xp, gold: FirstSteps.gold)
    }

    func testPillCountsDoneSteps() {
        let summary = HomeFirstStepsSummary(lines: [
            line(.openBusiness, done: true, claimed: true), line(.setPrice, done: true, claimed: false),
            line(.nextDay, done: false, claimed: false), line(.firstSale, done: false, claimed: false),
            line(.hire, done: false, claimed: false)])
        XCTAssertEqual(summary.doneCount, 2)
        XCTAssertEqual(summary.pillText, "2 of 5")
        XCTAssertEqual(summary.progressText, "2 of 5 steps")
        XCTAssertEqual(summary.goal?.step, .nextDay)
    }

    func testTheGoalCardLeavesAfterTheFirstWeeks() {
        let lines = [line(.openBusiness, done: true, claimed: true), line(.hire, done: false, claimed: false)]
        XCTAssertNil(HomeFirstStepsSummary(lines: lines, week: HomeFirstStepsSummary.earlyWeeks).goal)
        XCTAssertEqual(HomeFirstStepsSummary(lines: lines, week: 0).goal?.step, .hire)
    }

    func testAFoldedCardSaysARewardIsWaitingInsteadOfAskingForADoneStep() {
        let ready = HomeFirstStepsSummary(lines: [line(.openBusiness, done: true, claimed: false), line(.hire, done: false, claimed: false)])
        XCTAssertEqual(ready.foldedText, "Reward ready: Open your first business")
        let waiting = HomeFirstStepsSummary(lines: [line(.openBusiness, done: true, claimed: true), line(.hire, done: false, claimed: false)])
        XCTAssertEqual(waiting.foldedText, "Hire your first worker")
    }

    func testEveryStepHasAWordsTitle() {
        for step in FirstSteps.Step.allCases { XCTAssertFalse(step.title.isEmpty) }
    }
}
