import XCTest
import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class TypedMoneyTests: XCTestCase {
    private func game(_ country: String = "UK", cash: Double = 50_000_000) throws -> (GameEngine, Currency) {
        var e = try ScenarioTests.engine(country)
        e.update { s, _, _ in s.cash = cash }
        let cur = e.homeCurrency
        XCTAssertGreaterThan(cur.rate, 2, "the test needs a currency that is not the game's base money")
        return (e, cur)
    }

    func testATypedNumberIsReadAsThePlayersOwnMoney() throws {
        let (_, cur) = try game()
        XCTAssertEqual(cur.typed("1000") ?? 0, 1000 * cur.rate, accuracy: 0.001)
        XCTAssertEqual(cur.typed("1,000") ?? 0, 1000 * cur.rate, accuracy: 0.001)
        XCTAssertEqual(cur.typed("1\u{00A0}000") ?? 0, 1000 * cur.rate, accuracy: 0.001)
        XCTAssertEqual(cur.typed("10,5") ?? 0, 10.5 * cur.rate, accuracy: 0.001)
        XCTAssertNil(cur.typed(""))
        XCTAssertEqual(cur.fieldText(1000 * cur.rate), "1000")
        XCTAssertEqual(cur.fieldText(0), "")
        XCTAssertEqual(cur.amount(cur.typed("1000") ?? 0), "\u{00A3}1,000")
        let held = 999.7 * cur.rate
        XCTAssertEqual(cur.typed(cur.fieldText(held), upTo: held), held)
    }

    func testTheFundManagerGetsAndGivesBackWhatWasTyped() throws {
        var (e, cur) = try game()
        let person = try XCTUnwrap(e.fundManagerCandidates().first)
        let typed = try XCTUnwrap(cur.typed("1000"))
        var cash = e.state.cash
        guard case .ok = e.hireFundManager(personID: person.id, mandate: .balanced, amount: typed) else { return XCTFail("not hired") }
        XCTAssertEqual(cash - e.state.cash, 1000 * cur.rate, accuracy: 1)
        cash = e.state.cash
        XCTAssertTrue(e.addToFundManager(try XCTUnwrap(cur.typed("2000"))))
        XCTAssertEqual(cash - e.state.cash, 2000 * cur.rate, accuracy: 1)
        cash = e.state.cash
        XCTAssertTrue(e.withdrawFromFundManager(try XCTUnwrap(cur.typed("500"))))
        XCTAssertEqual(e.state.cash - cash, 500 * cur.rate, accuracy: cur.rate)
    }

    func testAPartOfALoanIsPaidWithWhatWasTyped() throws {
        var (e, cur) = try game()
        let loan = try XCTUnwrap(e.state.loans.first { $0.balance > 3000 * cur.rate })
        let cash = e.state.cash
        let typed = try XCTUnwrap(cur.typed("1000", upTo: loan.balance))
        e.update { s, _, context in _ = Banking.repay(loanID: loan.id, amount: typed, state: &s, context: context) }
        XCTAssertEqual(cash - e.state.cash, 1000 * cur.rate, accuracy: 1)
        XCTAssertEqual(loan.balance - (e.state.loans.first { $0.id == loan.id }?.balance ?? 0), 1000 * cur.rate, accuracy: 1)
    }

    func testEveryPlaceThatTakesATypedAmountChangesItIntoTheGamesMoney() throws {
        let features = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../App/Ledger/Features").standardized
        let places: [String: [String]] = [
            "AirStay/MoneyPeopleActions.swift": ["currency.typed(text)", "currency.fieldText(", "amount / currency.rate"],
            "Bank/BankPartPay.swift": ["currency.typed(new", "currency.fieldText("],
            "Bank/BankLoanDetail.swift": ["currency.typed(new", "currency.fieldText("],
            "World/DonateScreen.swift": ["r.cur.typed(text", "r.cur.fieldText("],
            "World/PresidentScreen.swift": ["s.currency.typed(budgetText)"],
            "Friends/SponsorPages.swift": ["homeCurrency.typed(typed)"],
            "Friends/PrivateOffersView.swift": ["OfferMoney.server(typed:"],
            "Market/MarketOrderTicket.swift": ["* c.rate", "parsedLimit(cur.rate)"],
            "Company/CarDealerSection.swift": ["* currency.rate"],
            "Company/UsedCarPageView.swift": ["PriceInput.parse(typed, currency:"],
            "Company/ItemPriceSheet.swift": ["PriceInput.parse(typed, currency:"],
            "JointVentures/JointVenturePartners.swift": ["PriceInput.parse(priceText, currency:"],
            "Marketplace/MarketplacePlayers.swift": ["currency.typed(new)", "currency.fieldText(value)"],
            "Marketplace/DealScreen.swift": ["MarketPriceField(currency: e.homeCurrency"],
            "Auctions/AuctionsApp.swift": ["Double(value) * currency.rate"],
            "Admin/AdminApp.swift": []
        ]
        var found: Set<String> = []
        let files = try XCTUnwrap(FileManager.default.enumerator(at: features, includingPropertiesForKeys: nil))
        for case let url as URL in files where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            let takesMoney = text.components(separatedBy: "\n").contains { line in
                (line.contains("MBField(") && line.contains("isAmount: true")) || line.contains("MarketPriceField(")
            }
            if takesMoney { found.insert(url.pathComponents.suffix(2).joined(separator: "/")) }
        }
        let others = found.subtracting(places.keys)
        XCTAssertEqual(others, [], "a new place takes a typed amount: change it into the game's money and add it here")
        for (file, marks) in places {
            let text = try String(contentsOf: features.appendingPathComponent(file), encoding: .utf8)
            for mark in marks { XCTAssertTrue(text.contains(mark), "\(file) no longer has \(mark)") }
        }
        let shown = try String(contentsOf: features.appendingPathComponent("Franchise/FranchiseBrandsView.swift"), encoding: .utf8)
        XCTAssertTrue(shown.contains("amount: fee / summary.currencyRate"))
    }
}
