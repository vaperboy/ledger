import XCTest
import GameCore
import Businesses
import Simulation
@testable import Ledger

@MainActor
final class GrowPartnersGivingTests: XCTestCase {
    private func freshCafe() throws -> GameEngine {
        try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 11, story: .fresh, tradeID: "cafe", tutorial: true)
    }

    func testHeadlineCountsFriends() {
        XCTAssertEqual(PartnersSummary.headline(friends: 0, thing: "Brewery"), "No partners yet")
        XCTAssertEqual(PartnersSummary.headline(friends: 1, thing: "Brewery"), "One friend, one brewery")
        XCTAssertEqual(PartnersSummary.headline(friends: 2, thing: ""), "Two friends, one company")
    }

    func testACompanyOwnedAloneIsOfferedForAnInviteAndNotListedAsShared() throws {
        var e: GameEngine = try freshCafe()
        let id: Int = try XCTUnwrap(e.state.companies.first).id
        e.update { s, _, _ in
            for i in s.companies.indices { s.companies[i].status = .open }
        }
        let sum: PartnersSummary = PartnersSummary.make(e)
        XCTAssertTrue(sum.shared.isEmpty)
        XCTAssertEqual(sum.canInvite.map { $0.id }, [id])
    }

    func testBuyLineNamesHowManyPlayersSell() throws {
        XCTAssertEqual(GroupGrowSummary.make(try freshCafe()).forSale, 0)
        XCTAssertEqual(GroupGrowSummary.buyLine(0), "See what players are selling")
        XCTAssertEqual(GroupGrowSummary.buyLine(1), "1 for sale by a player today")
        XCTAssertEqual(GroupGrowSummary.buyLine(14), "14 for sale by players today")
    }

    func testGrowOffersThreeWaysAndOnlyStartingHasARoute() {
        XCTAssertEqual(GroupAddMenu(onPick: { _ in }).only, [.newCompany, .market, .friend])
        XCTAssertNotNil(GroupAddDestination.newCompany.route)
        XCTAssertNil(GroupAddDestination.market.route)
        XCTAssertNil(GroupAddDestination.friend.route)
    }

    func testStandingWords() {
        XCTAssertEqual(GivingWords.standing(0), "Unknown")
        XCTAssertEqual(GivingWords.standing(65), "Respected")
        XCTAssertEqual(GivingWords.headline(city: "Bristol", standing: 8), "Bristol knows your name")
        XCTAssertEqual(GivingWords.headline(city: "Bristol", standing: 0), "Bristol does not know you yet")
    }
}
