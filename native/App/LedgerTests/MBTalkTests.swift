import XCTest
import GameCore
import Simulation
@testable import Ledger

@MainActor
final class MBTalkTests: XCTestCase {
    private func engine() throws -> GameEngine {
        try GameEngine.newGame(countryCode: "GB", playerName: "Tester")
    }

    private func question() -> Message {
        Message(raw: [
            "id": .number(1), "kind": .string("decision"), "from": .string("Maria Lopez, Shop manager"),
            "title": .string("Repair the freezer"), "body": .string("It broke.\nA repair is needed."), "co": .number(0),
            "status": .string("open"), "opts": .array([JSONValue.option("Yes"), JSONValue.option("No")]),
        ])
    }

    private func sampleTalk(_ id: String, status: MBTalkStatus) -> MBTalk {
        MBTalk(id: id, kind: .decision, party: MBTalkParty(name: "Maria Lopez", role: "Manager"), title: "Title", status: status,
               messages: [MBChatMessage(id: id + ".1", kind: .theirs, text: "Hello")])
    }

    func testDecisionOptionsMapRoles() throws {
        let options = MBTalkRouter.decisionOptions(for: question(), in: try engine())
        XCTAssertEqual(options.map { $0.title }, ["No", "Yes"])
        XCTAssertEqual(options.map { $0.role }, [.refusal, .positive])
    }

    func testManagerReactsToAnswer() {
        XCTAssertEqual(MBManagerMood.forAnswer(good: true, cash: 90), .celebrating)
        XCTAssertEqual(MBManagerMood.forAnswer(good: true, cash: 0), .happy)
        XCTAssertEqual(MBManagerMood.forAnswer(good: false, cash: -90), .worried)
        XCTAssertEqual(MBManagerMood.forAnswer(good: false, cash: 90), .worried)
    }

    func testBadEffectWorriesManager() {
        XCTAssertEqual(MBManagerMood.forEffect(good: false, day: .celebrating), .worried)
        XCTAssertEqual(MBManagerMood.forEffect(good: true, day: .celebrating), .celebrating)
    }

    func testArchiveRoundTrip() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let archive = MBTalkArchive()
        archive.upsert(MBTalkSamples.decision)
        archive.upsert(MBTalkSamples.board)
        archive.upsert(MBTalkSamples.hiring)
        await archive.save(to: folder).value
        let loaded = MBTalkArchive()
        loaded.load(from: folder)
        XCTAssertEqual(loaded.talks, archive.talks)
    }

    func testArchiveDropsOldestResolvedAt200() {
        let archive = MBTalkArchive()
        archive.upsert(sampleTalk("old.resolved", status: .resolved))
        for i in 0..<199 { archive.upsert(sampleTalk("open.\(i)", status: .needsAnswer)) }
        XCTAssertEqual(archive.talks.count, 200)
        archive.upsert(sampleTalk("open.new", status: .needsAnswer))
        XCTAssertEqual(archive.talks.count, 200)
        XCTAssertNil(archive.talk(id: "old.resolved"))
        XCTAssertNotNil(archive.talk(id: "open.new"))
    }

    func testAnswerAreaNeverPassesOneThirdOfTheScreen() {
        for screen: CGFloat in [667, 852, 932] {
            let cap: CGFloat = MBChatAnswerCards.cap(forScreen: screen)
            XCTAssertEqual(cap, screen / 3, accuracy: 0.001)
            for pinned: CGFloat in [0, 56, 140] {
                let content: CGFloat = 12 * (MB.Space.touch * 3 + MB.Space.gutter)
                let scroll: CGFloat? = MBChatAnswerCards.scrollHeight(content: content, pinned: pinned, cap: cap)
                let chrome: CGFloat = MB.Space.l * 2 + (pinned > 0 ? MB.Space.gutter + pinned : 0)
                XCTAssertNotNil(scroll)
                XCTAssertLessThanOrEqual((scroll ?? .infinity) + chrome, cap + 0.001)
                XCTAssertGreaterThanOrEqual(scroll ?? 0, MB.Space.touch)
            }
        }
    }

    func testShortAnswersTakeOnlyTheirOwnHeight() {
        XCTAssertEqual(MBChatAnswerCards.scrollHeight(content: 100, pinned: 0, cap: 300), 100)
        XCTAssertEqual(MBChatAnswerCards.scrollHeight(content: 100, pinned: 0, cap: nil), 100)
        XCTAssertNil(MBChatAnswerCards.scrollHeight(content: 0, pinned: 0, cap: nil))
    }

    func testContinueStaysOutsideTheScrollingAnswers() {
        let picks: [MBChatOption] = ["25%", "50%", "75%", "Maximum"].map { (t: String) -> MBChatOption in MBChatOption(id: t, title: t) }
        let go = MBChatOption(id: "continue", title: "Continue", role: .positive)
        XCTAssertEqual(MBChatAnswerCards.pinned(picks + [go])?.id, "continue")
        XCTAssertNil(MBChatAnswerCards.pinned(picks))
        XCTAssertNil(MBChatAnswerCards.pinned([picks[0], go]))
    }

    func testChannels() {
        XCTAssertEqual(MBTalkKind.board.channel, "BOARD ROOM")
        XCTAssertEqual(MBTalkKind.decision.channel, "SECURE CHAT")
        XCTAssertEqual(MBTalkKind.haggle.channel, "PRIVATE MESSAGE")
        XCTAssertEqual(MBTalkKind.hiring.channel, "NEGOTIATION")
    }
}
