import XCTest
import GameCore
import Countries
import Finance
@testable import Events
import OnlineLogic
@testable import Businesses
@testable import Simulation

final class SettlementMoneyTests: XCTestCase {
    private struct Row {
        var kind: String
        var money: Double
        var label = "Row"
        var meta: [String: JSONValue] = [:]
        var company = false
        var sameLines = true
        var prepare: (inout GameState, Int) -> Void = { _, _ in }
    }

    private struct Outcome {
        var cash: Double
        var gains: Double
        var dividends: Double
        var messages: [String]
        var lines: [String]
        var holdings: [String]
        var sales: Double
        var wallet: Double
    }

    private static let companyID = "own.%d"

    private func rows() -> [Row] {
        let venture: [String: JSONValue] = ["ventureID": "v1", "percent": 10]
        let stake: (inout GameState, Int) -> Void = { s, _ in
            JointVentureSettlements.change(&s, ventureID: "v1", name: "Bakery") { $0.paid = 2_000 }
        }
        let watch: (inout GameState, Int) -> Void = { s, _ in
            _ = PlayerInventory.add(&s, InventoryItem(id: "w1", kind: "luxury", title: "Watch", family: "w", ref: "w", age: 1, km: 0, seen: 0.8, cond: 0.8, base: 500, paid: 400, luxury: true,
                                                      lock: "", repairDue: 0, repairTo: 0, repairShop: 0))
        }
        let shipment: (inout GameState, Int) -> Void = { s, _ in
            TradeRoutes.setShipments(&s, [ExportShipment(ref: "sh1", good: GoodID(rawValue: "flour"), from: s.homeCountryCode, to: "US", units: 10, cost: 100, expected: 900, days: 1,
                                                         arrivesAt: 0, makers: [], automatic: false)])
        }
        var list: [Row] = [
            Row(kind: "market_sale", money: 900, meta: ["itemID": "w1"], prepare: watch),
            Row(kind: "venture_stake", money: -900, label: "Joined Bakery", meta: venture),
            Row(kind: "venture_capital_call", money: -900, label: "Capital call: Bakery", meta: venture, prepare: stake),
            Row(kind: "venture_dividend", money: 900, label: "Dividend: Bakery", meta: venture, prepare: stake),
            Row(kind: "venture_exit", money: 2_900, label: "Sold shares", meta: venture, prepare: stake),
            Row(kind: "venture_dissolved", money: 2_900, label: "Closed", meta: venture, prepare: stake),
            Row(kind: "pm_sale", money: 900, meta: ["kind": "goods"]),
            Row(kind: "export_sale", money: 900, meta: ["shipment": "sh1"], prepare: shipment),
            Row(kind: "city_job", money: 900, company: true),
            Row(kind: "home_buy", money: -900, meta: ["price": 900]),
            Row(kind: "home_sale", money: 900, meta: ["price": 1_000, "fee": 100, "homeListingID": "l1", "buildingID": 999_999]),
            Row(kind: "home_flip_pay", money: -900, meta: ["price": 900]),
            Row(kind: "home_flip_labour", money: 900, meta: ["price": 900]),
            Row(kind: "home_flip_sale", money: 900, meta: ["price": 1_000, "fee": 100, "spent": 300]),
            Row(kind: "property_hold", money: -900, meta: ["amount": 900]),
            Row(kind: "property_release", money: 900, meta: ["amount": 900]),
            Row(kind: "agency_hold", money: -900, meta: ["amount": 900, "name": "Ads"]),
            Row(kind: "agency_release", money: 900, meta: ["amount": 900, "name": "Ads"]),
            Row(kind: "agency_fee", money: 900, meta: ["amount": 900, "name": "Ads"]),
            Row(kind: "company_bid_hold", money: -900, meta: ["offerID": "o1", "amount": 900]),
            Row(kind: "company_bid_release", money: 900, meta: ["offerID": "o1", "amount": 900]),
        ]
        for (kind, money) in [("pm_rent", 900.0), ("pm_rent_paid", -900), ("pm_rent_missed", 0), ("pm_rent_short", 0), ("pm_purchase", -900), ("supply_sale", 900), ("supply_purchase", -900),
                              ("supply_end_fee", -900), ("supply_notice", 0), ("exchange_sale", 900), ("exchange_purchase", -900), ("exchange_listing_fee", -900), ("exchange_buyout", 900),
                              ("venture_fee", -900), ("venture_sell_city", 900), ("venture_share", 900), ("city_note", 900), ("city_refund", 900), ("city_sale", 900), ("city_purchase", -900),
                              ("city_rent", -900), ("city_tax", -900), ("city_court", -900), ("city_gift", -900), ("city_floor_rent", 900), ("city_floor_rent_paid", -900),
                              ("centre_rent", -900), ("city_toll", 900), ("city_shop_tax", 900), ("city_road", -900), ("city_service_paid", -900), ("city_service_advert", -900)] {
            list.append(Row(kind: kind, money: money, sameLines: false))
        }
        for kind in ["offer_note", "market_notice", "market_unlist", "pm_listing_expired", "pm_lease_started", "pm_lease_ended", "venture_decision", "venture_buyback_reply",
                     "venture_capital", "venture_company_payout", "venture_buyback"] {
            list.append(Row(kind: kind, money: 0, sameLines: false))
        }
        return list
    }

    private func run(_ row: Row, country: String, paidByServer: Bool) throws -> (Outcome, start: Double) {
        var e = try MoneyLoop.rich(seed: 61, country: country, cash: 50_000_000)
        var company = 0
        if row.company {
            company = ScenarioTests.start(&e, "cleaning")
            e.update { s, _, _ in if let i = s.companyIndex(company) { s.companies[i].status = .open } }
        }
        e.update { s, _, _ in
            row.prepare(&s, company)
            if let i = s.companyIndex(company) { s.companies[i].activity.week = [:] }
        }
        let currency = e.homeCurrencyCode
        let start = (e.state.cash * 100).rounded() / 100
        var wallet = start, base = start
        func sync() throws {
            let snapshot = try XCTUnwrap(e.accountSnapshot())
            wallet += snapshot.cash - base
            base = wallet
            e.adoptServerCash(snapshot.cashCorrection(serverCash: wallet), settling: snapshot.walletBooked)
        }
        let note = OnlineSettlement(id: "n1", amount: paidByServer ? 0 : row.money, currency: currency, kind: row.kind, label: row.label,
                                    companyKey: row.company ? "own.\(company)" : nil, meta: .object(row.meta), accountAmount: paidByServer ? row.money : 0)
        if paidByServer { wallet += row.money }
        _ = e.bookOnlineSettlements([note])
        _ = e.bookOnlineSettlements([note])
        try sync()
        try sync()
        let lines = e.state.statement.filter { $0.label != "Online account" && $0.label != "Test funds" }.map { "\($0.label) \($0.amount.rounded())" }
        let holdings = JointVentureSettlements.holdings(e.state).map { "\($0.id) \($0.paid.rounded()) \($0.received.rounded())" }
        return (Outcome(cash: e.state.cash, gains: e.state.tax.gains, dividends: e.state.tax.dividends, messages: e.state.messages.map { "\($0.title) \($0.str("body"))" }, lines: lines,
                        holdings: holdings, sales: e.state.company(company)?.activity.week["rev"] ?? 0, wallet: wallet), start)
    }

    func testEveryKindEndsTheSameWhetherItArrivesAsANoteOrThroughTheAccountSync() throws {
        for country in ["UK", "DE"] {
            for row in rows() {
                let what = "\(country) \(row.kind)"
                let (note, start) = try run(row, country: country, paidByServer: false)
                let (paid, _) = try run(row, country: country, paidByServer: true)
                XCTAssertEqual(note.cash, start + row.money, accuracy: 1, what + " note cash")
                XCTAssertEqual(paid.cash, start + row.money, accuracy: 1, what + " synced cash")
                XCTAssertEqual(paid.wallet, start + row.money, accuracy: 1, what + " wallet")
                XCTAssertEqual(paid.gains, note.gains, accuracy: 0.01, what + " gains")
                XCTAssertEqual(paid.dividends, note.dividends, accuracy: 0.01, what + " dividends")
                XCTAssertEqual(paid.holdings, note.holdings, what + " holdings")
                XCTAssertEqual(paid.sales, note.sales, accuracy: 0.01, what + " company sales")
                XCTAssertEqual(paid.messages, note.messages, what + " inbox")
                if row.sameLines { XCTAssertEqual(paid.lines, note.lines, what + " statement") }
            }
        }
    }

    func testDividendsSalesAndPartnerHoldingsUseTheMoneyTheServerMoved() throws {
        for country in ["UK", "DE", "NO"] {
            var table: [String: Row] = [:]
            for row in rows() { table[row.kind] = row }
            let dividend = try run(try XCTUnwrap(table["venture_dividend"]), country: country, paidByServer: true).0
            XCTAssertEqual(dividend.dividends, 900, accuracy: 0.01, country)
            XCTAssertEqual(dividend.holdings, ["v1 2000.0 900.0"], country)
            XCTAssertEqual(try run(try XCTUnwrap(table["venture_stake"]), country: country, paidByServer: true).0.holdings, ["v1 900.0 0.0"], country)
            XCTAssertEqual(try run(try XCTUnwrap(table["venture_exit"]), country: country, paidByServer: true).0.gains, 900, accuracy: 0.01, country)
            XCTAssertEqual(try run(try XCTUnwrap(table["market_sale"]), country: country, paidByServer: true).0.gains, 500, accuracy: 0.01, country)
        }
    }

    func testACapitalCallTheServerAlreadyTookIsRecordedEvenForAStakeNeverCounted() throws {
        var e = try MoneyLoop.rich(seed: 62, country: "UK")
        e.update { s, _, _ in JointVentureSettlements.change(&s, ventureID: "v1", name: "Bakery") { _ in } }
        let call = OnlineSettlement(id: "c1", amount: 0, currency: "GBP", kind: "venture_capital_call", label: "Capital call: Bakery", meta: .object(["ventureID": "v1"]), accountAmount: -900)
        _ = e.bookOnlineSettlements([call])
        XCTAssertEqual(e.jvHoldings.map(\.paid), [900])
        XCTAssertTrue(JointVentureSettlements.skipped(e.state).isEmpty)
        let exit = OnlineSettlement(id: "x1", amount: 0, currency: "GBP", kind: "venture_exit", label: "Sold", meta: .object(["ventureID": "v2"]), accountAmount: 5_000)
        e.update { s, _, _ in JointVentureSettlements.change(&s, ventureID: "v2", name: "Old") { _ in } }
        let gains = e.state.tax.gains
        _ = e.bookOnlineSettlements([exit])
        XCTAssertEqual(e.state.tax.gains, gains, accuracy: 0.01)
    }

    func testGoodsSoldAbroadArePaidTheFigureTheWalletGets() throws {
        for (country, currency) in [("UK", "GBP"), ("DE", "EUR")] {
            for shipped in [false, true] {
                var e = try MoneyLoop.rich(seed: 63, country: country)
                let home = e.state.homeCountryCode
                let cash = e.state.cash
                e.update { s, _, _ in TradeRoutes.setPending(&s, ExportRequest(id: "r1", lines: [ExportLine(good: GoodID(rawValue: "flour"), from: home, to: "US", units: 10)])) }
                var line: [String: JSONValue] = ["good": "flour", "from": .string(home), "to": "US", "units": 10, "amount": 900, "days": 1, "arrivesAt": 1]
                if shipped { line["shipment"] = "r1:1" }
                _ = e.bookExports(.object(["request": "r1", "currency": .string(currency), "lines": .array([.object(line)])]))
                XCTAssertEqual(e.state.cash - cash, shipped ? 0 : 900, accuracy: 0.01, country)
                XCTAssertEqual(TradeRoutes.shipments(e.state).map(\.expected), shipped ? [900] : [], country)
            }
        }
    }
}
