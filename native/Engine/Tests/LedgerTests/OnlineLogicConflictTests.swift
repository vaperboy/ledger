import XCTest
import OnlineLogic

final class OnlineLogicConflictTests: XCTestCase {
    func testEveryKeyHasCleanText() {
        for key in ConflictVoice.knownKeys {
            let v = ConflictVoice.voice(serverKey: key, amount: "12", context: .none)
            XCTAssertFalse(v.text.isEmpty, key)
            XCTAssertLessThanOrEqual(v.text.count, 110, key)
            XCTAssertFalse(v.text.contains("!"), key)
            XCTAssertFalse(v.text.contains("-"), key)
            XCTAssertFalse(v.text.contains("\u{2013}"), key)
            XCTAssertFalse(v.text.contains("\u{2014}"), key)
            XCTAssertEqual(v.rollBack, !ConflictVoice.confirmedKeys.contains(key) && key != "replayed", key)
        }
    }

    func testTransportTexts() {
        for kind in [ConflictVoice.TransportKind.offline, .timedOut, .busy, .unknownOutcome, .signedOut] {
            let t = ConflictVoice.transport(kind).text
            XCTAssertFalse(t.isEmpty)
            XCTAssertLessThanOrEqual(t.count, 110)
        }
    }

    func testContextChangesText() {
        let sold = ConflictVoice.voice(serverKey: "not_live", amount: "", context: .auction(endedSoldToOther: true))
        let ended = ConflictVoice.voice(serverKey: "not_live", amount: "", context: .auction(endedSoldToOther: false))
        XCTAssertNotEqual(sold.text, ended.text)
        XCTAssertEqual(ConflictVoice.voice(serverKey: "offer_expired", amount: "", context: .startupOffer).text, "Someone took this stake a moment before you.")
    }

    func testQueuedTexts() {
        XCTAssertEqual(ConflictVoice.queuedFailure(label: "Gift", reason: "You already lead this auction."), "Gift was not sent: you already lead this auction.")
        XCTAssertEqual(ConflictVoice.queuedExpired(label: "Gift"), "Gift was not sent. It waited too long offline.")
    }
}
