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
        XCTAssertGreaterThan(draft.ask, 0)
        XCTAssertEqual(draft.ask, e.companyWorth(companyID: id)?.value)
        XCTAssertEqual(draft.share, 1)
        XCTAssertNotEqual(draft.package, .null)
        XCTAssertNotEqual(draft.snapshot, .null)
        XCTAssertNotNil(e.directSaleProblem(companyID: id + 999))
    }

    private func sync(_ e: inout GameEngine, wallet: inout Double, base: inout Double) throws {
        let snapshot = try XCTUnwrap(e.accountSnapshot())
        wallet += snapshot.cash - base
        base = wallet
        e.adoptServerCash(snapshot.cashCorrection(serverCash: wallet), settling: snapshot.walletBooked)
    }

    private func sale(_ e: GameEngine, _ id: Int) -> OnlineSettlement {
        OnlineSettlement(id: "sale-1", amount: 0, currency: "GBP", kind: "company_sale", label: "Sold",
                         meta: .object(["offerID": "1", "listingKey": .string(GameEngine.companyKey(seed: e.state.seed, companyID: id)), "buyer": "Ann", "name": "Cafe",
                                        "share": .number(1), "price": .number(50_000), "fee": .number(1_000), "received": .number(49_000), "transferTax": .number(1_000),
                                        "paidToAccount": .bool(true)]),
                         accountAmount: 49_000)
    }

    private func purchase(_ snapshot: JSONValue) -> OnlineSettlement {
        OnlineSettlement(id: "buy-1", amount: 0, currency: "GBP", kind: "company_purchase", label: "Bought",
                         meta: .object(["offerID": "2", "price": .number(50_000), "transferTax": .number(1_000), "seller": "Ann", "name": "Cafe", "snapshot": snapshot,
                                        "paidFromAccount": .bool(true)]),
                         accountAmount: -51_000)
    }

    func testASaleAgreedByOfferPaysTheSellerOnceInTheGameAndTheWallet() throws {
        var (e, id) = try shop()
        let start = (e.state.cash * 100).rounded() / 100
        var wallet = start, base = start
        wallet += 49_000
        e.bookOnlineSettlements([sale(e, id)])
        XCTAssertEqual(e.state.company(id)?.status, .sold)
        try sync(&e, wallet: &wallet, base: &base)
        try sync(&e, wallet: &wallet, base: &base)
        XCTAssertEqual(wallet, start + 49_000, accuracy: 0.05)
        XCTAssertEqual(e.state.cash, start + 49_000, accuracy: 0.05)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testAPurchaseAgreedByOfferChargesTheBuyerOnceInTheGameAndTheWallet() throws {
        let (seller, id) = try shop()
        let draft = try XCTUnwrap(seller.directSaleDraft(companyID: id))
        for funds in [60_000.0, 51_000.0] {
            var plain = try MoneyLoop.rich(seed: 32, country: "UK")
            plain.update { s, _, _ in Ledger.set(&s, to: funds) }
            var unpaid = purchase(draft.snapshot)
            unpaid.accountAmount = 0
            plain.bookOnlineSettlements([unpaid])
            let expected = plain.state.cash
            for held in [false, true] {
                var buyer = try MoneyLoop.rich(seed: 32, country: "UK")
                let companies = buyer.state.companies.count
                buyer.update { s, _, _ in Ledger.set(&s, to: funds) }
                var wallet = funds, base = funds
                wallet -= 51_000
                if held { try sync(&buyer, wallet: &wallet, base: &base) }
                buyer.bookOnlineSettlements([purchase(draft.snapshot)])
                let what = "funds \(funds), money held first \(held)"
                XCTAssertEqual(buyer.state.companies.count, companies + 1, what)
                try sync(&buyer, wallet: &wallet, base: &base)
                try sync(&buyer, wallet: &wallet, base: &base)
                XCTAssertEqual(wallet, expected, accuracy: 0.05, what)
                XCTAssertEqual(buyer.state.cash, expected, accuracy: 0.05, what)
                XCTAssertTrue(Ledger.gaps(buyer.state).isEmpty, "\(Ledger.gaps(buyer.state))")
            }
        }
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
