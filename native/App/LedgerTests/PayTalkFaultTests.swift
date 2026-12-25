import XCTest
@testable import Ledger

@MainActor
final class PayTalkFaultTests: XCTestCase {
    private func summary(chosen: Bool = false, request: ContractTalkSummary.Request? = nil) -> ContractTalkSummary {
        var s = ContractTalkSummary()
        s.isEmployee = true
        s.name = "George Campbell"
        s.firstName = "George"
        s.symbol = "\u{00A3}"
        s.currencySymbolText = "\u{00A3}"
        s.rate = 13.54
        s.pay = 3200 * 13.54
        s.input.chosen = chosen
        s.request = request
        return s
    }

    private func asked() -> ContractTalkSummary.Request {
        var q = ContractTalkSummary.Request()
        q.topic = .payRise
        q.amount = 0.1
        q.isRequest = true
        return q
    }

    private func track(_ talk: MBTalk) -> MBPayTrackModel? {
        talk.messages.compactMap { (m: MBChatMessage) -> MBPayTrackModel? in m.payTrack }.first
    }

    func testPayNowIsOneMonthInThePlayersMoney() throws {
        let messages = MBTalkRouter.contractOpening(summary(), id: "c")
        let figure = try XCTUnwrap(messages.flatMap { $0.figures }.first)
        XCTAssertEqual(figure.label, "Pay now, a month")
        XCTAssertEqual(figure.value, 3200, accuracy: 0.001)
        let slider = try XCTUnwrap(MBTalkRouter.contractTrack(summary(chosen: true)))
        XCTAssertEqual(slider.marks.first?.value ?? 0, figure.value, accuracy: 0.001)
    }

    func testAFreshTalkShowsNoSliderAndThenNoAskNobodyMade() throws {
        XCTAssertNil(track(MBTalkRouter.contractTalk(summary(), history: [])))
        let slider = try XCTUnwrap(track(MBTalkRouter.contractTalk(summary(chosen: true), history: [])))
        XCTAssertNil(slider.theirAsk)
        XCTAssertEqual(slider.leftLabel, "Pay now")
        XCTAssertEqual(slider.gapText(offer: slider.yourOffer), "\u{00A3}192 more a month")
    }

    func testARequestShowsTheirAsk() throws {
        let slider = try XCTUnwrap(track(MBTalkRouter.contractTalk(summary(request: asked()), history: [])))
        XCTAssertEqual(slider.leftLabel, "Their ask")
        XCTAssertEqual(slider.leftValue, 3520, accuracy: 0.001)
        XCTAssertTrue(slider.gapText(offer: slider.yourOffer).contains("less"))
    }

    func testAGapWithoutMoneyNamesNoMonth() {
        let price = MBPayTrackModel(theirAsk: 100, yourOffer: 90, range: 50...150)
        XCTAssertEqual(price.gapText(offer: 90), "10 less")
    }

    func testNeedsDecisionOnlyWhenTheyAsked() {
        let plain = MBTalkRouter.contractTalk(summary(), history: [])
        XCTAssertEqual(plain.status, .waiting)
        XCTAssertEqual(TalkHeader.statusWords(plain.status, kind: plain.kind), "Your move")
        let request = MBTalkRouter.contractTalk(summary(request: asked()), history: [])
        XCTAssertEqual(request.status, .needsAnswer)
        XCTAssertEqual(TalkHeader.statusWords(request.status, kind: request.kind), "Needs decision")
    }

    func testATalkWithAPaySliderScrollsAsOnePage() {
        XCTAssertTrue(TalkTray.scrollsAsOnePage(hasTerms: false, hasComposer: false, hasTrack: true))
    }
}
