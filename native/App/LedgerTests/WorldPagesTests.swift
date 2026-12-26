import XCTest
import GameCore
import Countries
import Businesses
import Finance
import Property
import Simulation
@testable import Ledger

@MainActor
final class WorldPagesTests: XCTestCase {

    private func engine(cash: Double = 20_000_000_000) throws -> GameEngine {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        e.update { s, _, _ in
            if cash > s.cash { Payments.playerReceives(&s, cash - s.cash, label: "Test funds") }
        }
        return e
    }

    private func drought() -> WorldEconomyBoard {
        let event: JSONValue = .object(["kind": .string("drought"), "goods": .array([.string("grain")]), "supply": .number(0.6),
                                        "startsIn": .number(0), "stepsLeft": .number(5)])
        let move: JSONValue = .object(["good": .string("grain"), "change": .number(0.38), "reason": .string("drought"), "input": .string("")])
        let row: JSONValue = .object(["country": .string("UK"), "phase": .string("steady"), "policyRate": .number(0.05), "previousRate": .number(0.04),
                                      "events": .array([event]), "moves": .array([move])])
        return WorldEconomyBoard(json: .object(["countries": .array([row])]))
    }

    private func homeOfferID(_ e: GameEngine) throws -> String {
        let country = e.homeCountry.code
        let city = try XCTUnwrap(e.homeCities(countryCode: country).first)
        return try XCTUnwrap(e.homeOffers(countryCode: country, cityID: city.id).first).id
    }

    func testNewsComesOnlyFromTheEconomy() throws {
        var e = try engine()
        XCTAssertTrue(WorldNewsSummary.make(e).items.isEmpty)
        e.useSharedEconomy(drought())
        let items = WorldNewsSummary.make(e).items
        let event = try XCTUnwrap(items.first?.event)
        XCTAssertEqual(event.title, "Drought in \(e.homeCountry.name)")
        XCTAssertEqual(event.chain.map(\.id), ["grain"])
        XCTAssertEqual(event.cut, "40% less is made")
        XCTAssertTrue(items.contains { $0.title.hasSuffix("raises interest") })
    }

    func testTheCountriesPageCarriesTheEventToOpen() throws {
        var e = try engine()
        e.useSharedEconomy(drought())
        XCTAssertEqual(CountriesSummary.make(e).happening, [try XCTUnwrap(WorldNewsSummary.make(e).items.first?.event)])
    }

    func testTradeShowsOnlyQuotedDealsThatBeatHome() throws {
        var e = try engine()
        let before = WorldTradeSummary.make(e)
        XCTAssertFalse(before.quoted)
        XCTAssertTrue(before.deals.isEmpty)
        XCTAssertFalse(before.duties.isEmpty)
        XCTAssertFalse(before.rates.contains { $0.id == e.homeCountry.currencyCode })
        let row = try XCTUnwrap(e.goodsRows(countryCode: "UK").first)
        let quote: JSONValue = .object(["to": .string("NO"), "price": .number(row.price * 3), "freight": .number(1), "duty": .number(1),
                                        "days": .number(3), "room": .number(10)])
        e.useExportQuotes(.object(["from": .string("UK"), "goods": .object([row.good.rawValue: .array([quote])])]))
        let after = WorldTradeSummary.make(e)
        XCTAssertTrue(after.quoted)
        XCTAssertEqual(after.deals.map(\.id), [row.id])
        XCTAssertEqual(after.deals.first?.net ?? 0, row.price * 3 - 2, accuracy: 1e-6)
    }

    func testTradeShowsBuyingAbroadOnlyWhenItIsCheaper() throws {
        var e = try engine()
        let row = try XCTUnwrap(e.goodsRows(countryCode: "UK").first)
        let quote: JSONValue = .object(["from": .string("NO"), "price": .number(row.price / 4), "freight": .number(0), "duty": .number(0), "days": .number(3)])
        e.useImportQuotes(.object(["to": .string("UK"), "goods": .object([row.good.rawValue: .array([quote])])]))
        let trade = WorldTradeSummary.make(e)
        XCTAssertEqual(trade.buys.map(\.id), [row.id])
        XCTAssertEqual(trade.buys.first?.gain ?? 0, row.price * 0.75, accuracy: 1e-6)
    }

    func testAnEventSaysHowFarAlongItIs() throws {
        let e = try engine()
        var copy = e
        let event: JSONValue = .object(["kind": .string("drought"), "goods": .array([.string("grain")]), "supply": .number(0.6),
                                        "startsIn": .number(0), "stepsLeft": .number(6), "total": .number(8)])
        copy.useSharedEconomy(WorldEconomyBoard(json: .object(["countries": .array([.object(["country": .string("UK"), "events": .array([event])])])])))
        let read = try XCTUnwrap(WorldNewsSummary.make(copy).items.first?.event)
        XCTAssertEqual(read.day, "Day 3 of about 8")
        XCTAssertEqual(read.progress ?? 0, 0.25, accuracy: 1e-9)
        XCTAssertTrue(read.since.hasPrefix("Since "))
        XCTAssertTrue(read.steps.contains { $0.id == "makegrain" })
    }

    func testAHomeIsBoughtOnTheContractPaper() throws {
        var e = try engine()
        let id = try homeOfferID(e)
        let purchase: ContractPurchase = .home(offer: id)
        let s = ContractDealSummary.make(e, purchase: purchase, pay: .contract)
        XCTAssertEqual(s.action, .sign)
        XCTAssertEqual(s.pays.count, 2)
        XCTAssertEqual(s.paper.heading, "Contract of sale")
        let outcome = try purchase.sign(&e, pay: .contract).get()
        e.storeContractSignature(SignatureInk.spoken.encoded, contractID: outcome.contractID)
        let agreement = ContractAgreementSummary.make(e, contractID: outcome.contractID)
        XCTAssertEqual(agreement.title, "Home contract")
        XCTAssertFalse(agreement.signature.isEmpty)
    }

    func testAHomePaidAtOnceUsesTheSamePaper() throws {
        let e = try engine()
        let s = ContractDealSummary.make(e, purchase: .home(offer: try homeOfferID(e)), pay: .cash)
        XCTAssertEqual(s.action, .buyNow)
        XCTAssertEqual(s.paper.rows.map(\.label), ["Price"])
    }
}
