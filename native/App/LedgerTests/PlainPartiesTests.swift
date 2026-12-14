import XCTest
import GameCore
import Countries
import Finance
import Simulation
@testable import Ledger

@MainActor
final class PlainPartiesTests: XCTestCase {
    func testTheLoanChatIsWithTheBankAndNoPerson() throws {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        e.update { s, _, _ in Payments.playerReceives(&s, 50_000_000, label: "Test funds"); s.credit = 85 }
        let a: LoanAssessment = e.loanAssessment(kind: "cons")
        let talk: MBTalk = MBTalkRouter.loanApplication(LoanApplyState(assessment: a, currency: e.homeCurrency))
        XCTAssertEqual(talk.party.name, "The bank")
        XCTAssertNil(talk.party.face)
        XCTAssertEqual(MBTalkRouter.lenderParty.name, "The bank")
        XCTAssertTrue(talk.messages.allSatisfy { (m: MBChatMessage) -> Bool in m.kind != .theirs || m.sender?.name == "The bank" })
    }

    func testTheTenderChatIsWithTheOrganisationAndNoPerson() {
        let bid = TenderBid(id: "1-5", companyID: 1, tenderID: 5, title: "School meals", buyer: "The county council", companyName: "Tester Ltd",
                            currencyCode: "GBP", worthTotal: 100_000, years: 2, unitsPerWeek: 10, bidCost: 100, priceWeight: 0.7, weeksToBid: 3, awardWeek: 20,
                            qualifies: true, reason: nil, myBid: nil, myBidHigherQuality: false, isPublicBuyer: true, extensions: 0, capacityText: nil,
                            overCapacity: false, costEstimate: nil, rivals: nil)
        let talk: MBTalk = MBTalkRouter.tender(bid, priceFactor: 1, higherQuality: false)
        XCTAssertEqual(talk.party.name, "The county council")
        XCTAssertNil(talk.party.face)
    }
}
