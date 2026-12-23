import XCTest
import OnlineLogic

final class AwayMappingTests: XCTestCase {
    private func money(_ id: String, _ amount: Double, account: Double = 0, at: Double? = 200, kind: String = "market_sale") -> AwayEntry? {
        AwayMapping.settlement(id: id, kind: kind, label: "Sold " + id, amount: amount, accountAmount: account, currency: "NOK", createdAt: at)
    }

    func testSettlementShowsTheBookedAmount() {
        XCTAssertEqual(money("a", 0, account: 3_250)?.amount, 3_250)
        XCTAssertEqual(money("b", -40)?.amount, -40)
        XCTAssertNil(money("c", 0)?.amount)
        XCTAssertEqual(money("a", 5)?.currency, "NOK")
        XCTAssertNil(money("d", 5, at: nil))
    }

    func testSettlementOpensItsPage() {
        XCTAssertEqual(money("a", 1)?.destination, .marketplace)
        XCTAssertEqual(money("a", 1, kind: "auction_sale")?.destination, .auctions)
        XCTAssertEqual(money("a", 1, kind: "venture_dividend")?.destination, .shares)
        XCTAssertEqual(money("a", 1, kind: "supply_sale")?.destination, .bank)
    }

    func testOnlyDealsWaitingForMeAreShown() {
        func deal(_ role: String, _ status: String) -> AwayEntry? {
            AwayMapping.deal(id: "d", role: role, status: status, otherName: "Ola", title: "Car lift", createdAt: 100, answeredAt: 150)
        }
        XCTAssertEqual(deal("seller", "pending")?.at, 100)
        XCTAssertEqual(deal("buyer", "discussing")?.at, 150)
        XCTAssertNil(deal("seller", "discussing"))
        XCTAssertNil(deal("buyer", "pending"))
        XCTAssertNil(deal("seller", "accepted"))
    }

    func testOnlyThingsAfterLeavingStayAndGiftsAreUnseen() {
        let old = money("old", 1, at: 50)
        let new = money("new", 1, at: 150)
        let gift = AwayMapping.gift(id: "g", from: "Kari", item: "a vase")
        XCTAssertEqual(AwayMapping.fresh([old, new].compactMap { $0 } + [gift], since: 100).map(\.id), ["settlement.new", "gift.g"])
    }

    func testWaitingFirstThenMoneyThenTheRestOnce() {
        let small = money("small", 10)
        let big = money("big", -500)
        let rest = money("rest", 0)
        let friend = AwayMapping.friendRequest(id: "f", name: "Ola", sentAt: 120)
        let all = [rest, small, big, small].compactMap { $0 } + [friend]
        XCTAssertEqual(AwayMapping.ordered(all).map(\.id), ["friend.f", "settlement.big", "settlement.small", "settlement.rest"])
    }

    func testThreeLinesAndTheNumberOfTheRest() {
        let all = (1...4).compactMap { money("\($0)", Double($0)) }
        let card = AwayMapping.card(all, notes: ["2 days have passed.", "Sold 4"], limit: 3)
        XCTAssertEqual(card.lines.map(\.text), ["Sold 4", "Sold 3", "Sold 2"])
        XCTAssertEqual(card.more, 2)
        XCTAssertTrue(AwayMapping.card([], notes: [], limit: 3).lines.isEmpty)
    }
}
