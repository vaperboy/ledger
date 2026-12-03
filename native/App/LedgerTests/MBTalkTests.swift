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

    func testDecisionTalkMapsOptions() throws {
        let talk = try XCTUnwrap(MBTalkRouter.talk(for: question(), in: engine()))
        XCTAssertEqual(talk.options.map { $0.title }, ["No", "Yes"])
        XCTAssertEqual(talk.options.map { $0.role }, [.refusal, .positive])
        XCTAssertEqual(talk.party.name, MBManager.name)
        XCTAssertTrue(talk.party.isManager)
        XCTAssertEqual(talk.status, .needsAnswer)
    }

    func testStepAddsOutcomeAndResolves() throws {
        let talk = try XCTUnwrap(MBTalkRouter.talk(for: question(), in: engine()))
        let answer = DecisionAnswer(applied: true, lines: ["It is fixed."], link: nil, good: true, cashChange: 0)
        let step = MBTalkRouter.step(for: answer, in: talk)
        XCTAssertEqual(step.status, .resolved)
        XCTAssertTrue(step.options.isEmpty)
        XCTAssertEqual(step.messages.count, 1)
        XCTAssertEqual(step.messages.first?.kind, .theirs)
        XCTAssertEqual(step.mood, 0.5)
    }

    func testManagerReactsToAnswer() throws {
        let talk = try XCTUnwrap(MBTalkRouter.talk(for: question(), in: engine()))
        let win = MBTalkRouter.step(for: DecisionAnswer(applied: true, lines: ["Sold."], link: nil, good: true, cashChange: 90), in: talk)
        let loss = MBTalkRouter.step(for: DecisionAnswer(applied: true, lines: ["Lost."], link: nil, good: false, cashChange: -90), in: talk)
        var party = talk.party
        party.mood = win.mood
        XCTAssertEqual(party.managerMood, .celebrating)
        party.mood = loss.mood
        XCTAssertEqual(party.managerMood, .worried)
    }

    func testArchiveRoundTrip() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let archive = MBTalkArchive()
        archive.upsert(MBTalkSamples.decision)
        archive.upsert(MBTalkSamples.board)
        archive.upsert(MBTalkSamples.hiring)
        archive.save(to: folder)
        let file = folder.appendingPathComponent("talks.json")
        for _ in 0..<100 where !FileManager.default.fileExists(atPath: file.path) { Thread.sleep(forTimeInterval: 0.05) }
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

    func testAnswerCardsAtMostFour() {
        XCTAssertEqual(MBChatAnswerCards.visibleCount(for: 6), 4)
        XCTAssertEqual(MBChatAnswerCards.visibleCount(for: 2), 2)
    }

    func testChannels() {
        XCTAssertEqual(MBTalkKind.board.channel, "BOARD ROOM")
        XCTAssertEqual(MBTalkKind.decision.channel, "SECURE CHAT")
        XCTAssertEqual(MBTalkKind.haggle.channel, "PRIVATE MESSAGE")
        XCTAssertEqual(MBTalkKind.hiring.channel, "NEGOTIATION")
    }
}
