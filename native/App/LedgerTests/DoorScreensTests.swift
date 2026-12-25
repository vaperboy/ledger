import XCTest
import GameCore
import Simulation
@testable import Ledger

@MainActor
final class DoorScreensTests: XCTestCase {
    private let party = MBTalkParty(name: "Dana Reyes", role: "Friend")

    private func talk(_ messages: [MBChatMessage]) -> MBTalk {
        MBTalk(id: "t", kind: .deal, party: party, title: "Dana", status: .waiting, messages: messages)
    }

    func testTheReadMarkReachesYourLastMessage() {
        var mine = MBChatMessage(id: "local", kind: .yours, text: "Deal?", delivery: .sent)
        var model = TalkModel(talk: talk([mine]))
        mine.receipt = "Delivered"
        model.absorb(talk([mine]))
        XCTAssertEqual(model.messages.last?.receipt, "Delivered")
        mine.receipt = "Read"
        model.absorb(talk([mine]))
        XCTAssertEqual(model.messages.last?.receipt, "Read")
    }

    func testTheNewDoorsHaveTheirWords() {
        XCTAssertEqual(HeadOfficeWords.briefing("off"), "None")
        XCTAssertEqual(HeadOfficeWords.question(HeadOfficeWords.assistant), "Who should be your right hand?")
        XCTAssertEqual(CompanyVansCard.line(0), "This business owns no van or truck")
        XCTAssertEqual(CompanyVansCard.line(2), "2 vans and trucks owned")
        XCTAssertEqual(CityPlaceWords.reserved, "Reserved for new players")
        XCTAssertTrue(CityPlaceWords.taxRules().contains("stays empty"))
    }
}
