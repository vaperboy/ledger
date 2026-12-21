import XCTest
import GameCore
@testable import Ledger

@MainActor
final class TalkModelTests: XCTestCase {
    private let party = MBTalkParty(name: "Dana Reyes", role: "Applicant")

    private func theirs(_ id: String, _ text: String) -> MBChatMessage {
        MBChatMessage(id: id, kind: .theirs, sender: party, text: text)
    }

    private func yours(_ id: String, _ text: String) -> MBChatMessage {
        MBChatMessage(id: id, kind: .yours, text: text, delivery: .sent)
    }

    private func terms() -> [TalkTerm] {
        [
            TalkTerm(id: "fee", label: "Fee", choices: [
                TalkChoice(id: "full", label: "Full", value: "£26,000"),
                TalkChoice(id: "half", label: "Half", value: "£13,000"),
                TalkChoice(id: "none", label: "Waived", value: "£0", blockedReason: "They need something.")
            ], selectedID: "full"),
            TalkTerm(id: "years", label: "Length", choices: [
                TalkChoice(id: "5", label: "5 years"), TalkChoice(id: "10", label: "10 years")
            ], selectedID: "5")
        ]
    }

    private func model(_ messages: [MBChatMessage], terms: [TalkTerm] = [], options: [MBChatOption] = []) -> TalkModel {
        TalkModel(talk: MBTalk(id: "t", kind: .franchise, party: party, title: "Franchise talk", status: .needsAnswer,
                               messages: messages, options: options), terms: terms)
    }

    func testSelectingAChipUpdatesTheTermValue() {
        var m = model([theirs("a", "Hello")], terms: terms())
        XCTAssertEqual(m.terms[0].valueText, "£26,000")
        XCTAssertTrue(m.select(term: "fee", choice: "half"))
        XCTAssertEqual(m.terms[0].valueText, "£13,000")
        XCTAssertEqual(m.terms[0].selectedID, "half")
        XCTAssertEqual(m.activeTermID, "fee")
        XCTAssertTrue(m.select(term: "years", choice: "10"))
        XCTAssertEqual(m.terms[1].valueText, "10 years")
        XCTAssertEqual(m.activeTermID, "years")
        XCTAssertEqual(m.termSummary, "Fee £13,000, Length 10 years")
    }

    func testABlockedOrUnknownChipChangesNothing() {
        var m = model([theirs("a", "Hello")], terms: terms())
        XCTAssertFalse(m.select(term: "fee", choice: "none"))
        XCTAssertFalse(m.select(term: "fee", choice: "missing"))
        XCTAssertFalse(m.select(term: "missing", choice: "full"))
        XCTAssertEqual(m.terms[0].selectedID, "full")
    }

    func testSendProducesTheKindsReplyFromTheChosenTerms() {
        var m = model([theirs("a", "Hello")], terms: terms())
        m.select(term: "years", choice: "10")
        var seen: [String] = []
        m.send { (x: TalkModel) -> MBTalkStep? in
            seen = x.terms.map { (t: TalkTerm) -> String in t.valueText }
            return MBTalkStep(messages: [self.theirs("b", "Ten years is long.")], options: [], status: .needsAnswer, patience: TalkPatience(left: 2, total: 3))
        }
        XCTAssertEqual(seen, ["£26,000", "10 years"])
        XCTAssertEqual(m.messages.map { $0.id }.count, 3)
        XCTAssertEqual(m.messages[1].kind, .yours)
        XCTAssertEqual(m.messages[1].text, "Fee £26,000, Length 10 years")
        XCTAssertEqual(m.turn.reply?.text, "Ten years is long.")
        XCTAssertEqual(m.status, .needsAnswer)
        XCTAssertEqual(m.patience, TalkPatience(left: 2, total: 3))
    }

    func testASendWithoutAReplyIsNotSwallowed() {
        var m = model([theirs("a", "Hello")], terms: terms())
        m.send { (_: TalkModel) -> MBTalkStep? in nil }
        XCTAssertEqual(m.status, .needsAnswer)
        m = model([theirs("a", "Pick")], options: [MBChatOption(id: "go", title: "Go")])
        m.answer(m.options[0]) { (_: MBChatOption) -> MBTalkStep? in nil }
        XCTAssertEqual(m.options.map { $0.id }, ["go"])
        XCTAssertEqual(m.status, .needsAnswer)
    }

    func testAnAnswerStepAdvancesAtOnce() {
        var m = model([theirs("a", "Choose")], options: [MBChatOption(id: "choose", title: "Choose an amount")])
        m.answer(m.options[0]) { (_: MBChatOption) -> MBTalkStep? in
            MBTalkStep(messages: [self.theirs("b", "How much?")], options: [MBChatOption(id: "x", title: "X")], status: .needsAnswer, terms: self.terms())
        }
        XCTAssertEqual(m.options.map { $0.id }, ["x"])
        XCTAssertEqual(m.terms.count, 2)
        XCTAssertEqual(m.turn.reply?.text, "How much?")
        XCTAssertEqual(m.messages.filter { $0.kind == .yours }.map { $0.text }, ["Choose an amount"])
    }

    func testOlderMessagesFoldBehindTheLatestReply() {
        let thread: [MBChatMessage] = [
            theirs("a", "One"), yours("b", "Two"), theirs("c", "Three"), yours("d", "Four"),
            theirs("e", "Five"), theirs("f", "Six")
        ]
        let m = model(thread)
        XCTAssertEqual(m.turn.reply?.text, "Five\n\nSix")
        XCTAssertEqual(m.earlierCount, 4)
        XCTAssertEqual(m.turn.earlier.map { $0.id }, ["a", "b", "c", "d"])
    }

    func testOnlyTheNewestOfferAndFiguresStayOnScreen() {
        let offer = { (id: String) -> MBChatMessage in
            MBChatMessage(id: id, kind: .offer, offer: MBChatOffer(kindLine: "Terms", amount: 1))
        }
        let thread: [MBChatMessage] = [
            theirs("a", "Hello"), offer("o1"), yours("y", "Fee £26,000"), theirs("b", "Too high"), offer("o2"), offer("o3")
        ]
        let m = model(thread)
        XCTAssertEqual(m.turn.attachments.map { $0.id }, ["o3"])
        XCTAssertEqual(m.earlierCount, 4)
    }

    func testWaitingForAReplyKeepsTheLastReplyAndEchoesYourLine() {
        let m = model([theirs("a", "Hello"), yours("b", "Hi back")])
        XCTAssertEqual(m.turn.reply?.text, "Hello")
        XCTAssertEqual(m.turn.echo?.text, "Hi back")
        XCTAssertEqual(m.earlierCount, 0)
    }

    func testAStepWithTheSameMessageIDReplacesItInPlace() {
        var m = model([theirs("a", "Hello")])
        let figures = { (v: Double) -> MBChatMessage in MBChatMessage(id: "fig", kind: .figures, figures: [MBChatFigure(label: "Each month", value: v)]) }
        m.apply(MBTalkStep(messages: [figures(1)], options: [], status: .needsAnswer))
        m.apply(MBTalkStep(messages: [figures(2)], options: [], status: .needsAnswer))
        XCTAssertEqual(m.messages.filter { $0.id == "fig" }.count, 1)
        XCTAssertEqual(m.messages.last?.figures.first?.value, 2)
    }

    func testAStepWithNoTermsKeepsAndOneWithEmptyTermsClears() {
        var m = model([theirs("a", "Hello")], terms: terms())
        m.apply(MBTalkStep(messages: [], options: [], status: .needsAnswer))
        XCTAssertEqual(m.terms.count, 2)
        m.apply(MBTalkStep(messages: [], options: [], status: .resolved, terms: []))
        XCTAssertTrue(m.terms.isEmpty)
        XCTAssertFalse(m.isOpen)
    }

    func testPatienceFractionStaysInRange() {
        XCTAssertEqual(TalkPatience(left: 2, total: 4).fraction, 0.5, accuracy: 0.001)
        XCTAssertEqual(TalkPatience(left: -1, total: 4).fraction, 0, accuracy: 0.001)
        XCTAssertEqual(TalkPatience(left: 5, total: 0).fraction, 0, accuracy: 0.001)
    }
}
