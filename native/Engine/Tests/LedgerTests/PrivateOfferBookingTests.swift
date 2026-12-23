import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class PrivateOfferBookingTests: XCTestCase {
    private func shop() throws -> (GameEngine, Int) {
        var e = try MoneyLoop.rich(seed: 31, country: "UK")
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            s.companies[i].foundedWeek = s.week - 200
            s.companies[i].openedWeek = s.week - 200
            s.companies[i].activityHistory = (0..<12).map { ActivityMonth(monthIndex: $0, revenue: 60_000, profit: 9_000) }
        }
        return (e, id)
    }

    func testASaleAgreedByOfferCanBeDescribedForTheServer() throws {
        let (e, id) = try shop()
        XCTAssertNil(e.directSaleProblem(companyID: id))
        let draft = try XCTUnwrap(e.directSaleDraft(companyID: id))
        XCTAssertEqual(draft.companyKey, "seed\(e.state.seed).C\(id)")
        XCTAssertGreaterThan(draft.value, 0)
        XCTAssertNotEqual(draft.snapshot, .null)
        XCTAssertNotNil(e.directSaleProblem(companyID: id + 999))
    }

    func testASalePaidToTheOnlineAccountIsNotAlsoPaidInTheGame() throws {
        var (e, id) = try shop()
        var f = e
        let start = e.state.cash
        func sale(_ paidToAccount: Bool) -> OnlineSettlement {
            OnlineSettlement(id: "sale-1", amount: 0, currency: "GBP", kind: "company_sale", label: "Sold",
                             meta: .object(["offerID": "1", "listingKey": .string(GameEngine.companyKey(seed: e.state.seed, companyID: id)), "buyer": "Ann", "name": "Cafe",
                                            "share": .number(1), "price": .number(50_000), "fee": .number(1_000), "received": .number(49_000), "transferTax": .number(1_000),
                                            "paidToAccount": .bool(paidToAccount)]))
        }
        e.bookOnlineSettlements([sale(true)])
        f.bookOnlineSettlements([sale(false)])
        XCTAssertEqual(e.state.company(id)?.status, .sold)
        XCTAssertEqual((f.state.cash - start) - (e.state.cash - start), 49_000 * OnlineSettlements.rate("GBP", e.state, e.data), accuracy: 2)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testAPurchasePaidFromTheOnlineAccountDoesNotTakeGameCashToo() throws {
        let (seller, id) = try shop()
        let draft = try XCTUnwrap(seller.directSaleDraft(companyID: id))
        var buyer = try MoneyLoop.rich(seed: 32, country: "UK")
        var plain = buyer
        let companies = buyer.state.companies.count
        func purchase(_ paidFromAccount: Bool) -> OnlineSettlement {
            OnlineSettlement(id: "buy-1", amount: 0, currency: "GBP", kind: "company_purchase", label: "Bought",
                             meta: .object(["offerID": "2", "price": .number(50_000), "transferTax": .number(1_000), "seller": "Ann", "name": "Cafe", "snapshot": draft.snapshot,
                                            "paidFromAccount": .bool(paidFromAccount)]))
        }
        buyer.bookOnlineSettlements([purchase(true)])
        plain.bookOnlineSettlements([purchase(false)])
        XCTAssertEqual(buyer.state.companies.count, companies + 1)
        XCTAssertEqual(buyer.state.cash - plain.state.cash, 51_000 * OnlineSettlements.rate("GBP", buyer.state, buyer.data), accuracy: 2)
        XCTAssertTrue(Ledger.gaps(buyer.state).isEmpty, "\(Ledger.gaps(buyer.state))")
    }

    func testAnOfferNoticeLandsInTheInbox() throws {
        var (e, _) = try shop()
        let cash = e.state.cash
        e.bookOnlineSettlements([OnlineSettlement(id: "note-1", amount: 0, currency: "GBP", kind: "offer_note", label: "Ann offers 50 000 GBP for Cafe.",
                                                  meta: .object(["title": "New private offer", "tone": "good"]))])
        XCTAssertEqual(e.state.messages.first { $0.title == "New private offer" }?.str("body"), "Ann offers 50 000 GBP for Cafe.")
        XCTAssertEqual(e.state.cash, cash)
    }
}
