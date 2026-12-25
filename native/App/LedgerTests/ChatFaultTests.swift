import XCTest
import GameCore
@testable import Ledger

@MainActor
final class ChatFaultTests: XCTestCase {
    private let friend = MBTalkPlayer(colour: 2, seed: "Nora Lind")

    func testABubbleShowsThePictureAndAnInitialOnlyWithoutOne() {
        let face = MBArtKey.face("f1")
        XCTAssertEqual(MBPartyMark.of(MBTalkParty(name: "George", role: "Manager", face: face)), .face(face))
        XCTAssertEqual(MBPartyMark.of(MBTalkParty(name: "The bank", role: "Lender", icon: .bank)), .icon(.bank))
        XCTAssertEqual(MBPartyMark.of(MBTalkParty(name: "Nora Lind", role: "Friend", player: friend)), .player(friend))
        XCTAssertEqual(MBPartyMark.of(MBTalkParty(name: "Nora", role: "Friend")), .initial("N"))
        XCTAssertEqual(MBPartyMark.of(nil), MBPartyMark.nobody)
    }

    func testAFetchedFriendLineHasItsSender() {
        let thread = ServerChatThread(thread: .friend("a", "b"), me: "a", other: "b", otherName: "Nora Lind",
                                      party: MBTalkParty(name: "Nora Lind", role: "Friend", player: friend))
        thread.append(.array([.object(["id": .number(1), "sender": .string("b"), "kind": .string("text"), "body": .string("Hi")])]))
        XCTAssertEqual(thread.messages.first?.sender?.player, friend)
    }

    func testADealChatCarriesTheOtherPlayersPicture() {
        let line = MBChatMessage(id: "s1", kind: .theirs, text: "Hi")
        let talk = MBTalkRouter.dealTalk(deal: "1", otherName: "Nora Lind", thread: [line])
        XCTAssertEqual(talk.party.player?.seed, "Nora Lind")
        XCTAssertEqual(talk.messages.first?.sender, talk.party)
    }

    func testEveryUnsentStateHasWords() {
        XCTAssertEqual(MBChatBubble.deliveryWords(.sending), "Sending")
        XCTAssertEqual(MBChatBubble.deliveryWords(.local), "Waiting for a connection")
        XCTAssertEqual(MBChatBubble.deliveryWords(.failed), "Not sent. Tap to retry")
        XCTAssertNil(MBChatBubble.deliveryWords(.sent))
        XCTAssertNil(MBChatBubble.deliveryWords(MBChatMessage(id: "x", kind: .yours).delivery))
    }

    func testAFailedMessageDoesNotLookSentAndStaysInSight() {
        let party = MBTalkParty(name: "Nora", role: "Friend")
        func talk(_ messages: [MBChatMessage]) -> MBTalk {
            MBTalk(id: "t", kind: .friend, party: party, title: "Nora", status: .needsAnswer, messages: messages)
        }
        var model = TalkModel(talk: talk([]))
        model.say("First", id: "one", delivery: .sending)
        XCTAssertEqual(model.messages.last?.delivery, .sending)
        model.absorb(talk([MBChatMessage(id: "one", kind: .yours, text: "First", delivery: .failed)]))
        XCTAssertEqual(model.messages.last?.delivery, .failed)
        model.say("Second", id: "two", delivery: .sending)
        XCTAssertEqual(model.turn.attachments.map { $0.id }, ["one"])
        XCTAssertTrue(model.turn.earlier.isEmpty)
    }
}
