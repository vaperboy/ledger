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
            XCTAssertEqual(TalkTray.cap(forScreen: screen), screen / 3, accuracy: 0.001)
        }
    }

    func testContinueStaysOutsideTheScrollingAnswers() {
        let picks: [MBChatOption] = ["25%", "50%", "75%", "Maximum"].map { (t: String) -> MBChatOption in MBChatOption(id: t, title: t) }
        let go = MBChatOption(id: "continue", title: "Continue", role: .positive)
        XCTAssertEqual(TalkTray.pinned(picks + [go])?.id, "continue")
        XCTAssertNil(TalkTray.pinned(picks))
        XCTAssertNil(TalkTray.pinned([picks[0], go]))
    }

    func testChannels() {
        XCTAssertEqual(MBTalkKind.board.channel, "BOARD ROOM")
        XCTAssertEqual(MBTalkKind.decision.channel, "SECURE CHAT")
        XCTAssertEqual(MBTalkKind.haggle.channel, "PRIVATE MESSAGE")
        XCTAssertEqual(MBTalkKind.hiring.channel, "NEGOTIATION")
    }
}
