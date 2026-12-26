import XCTest
import GameCore
import Businesses
import Simulation

final class TradeGaugeTests: XCTestCase {
    func testEveryTradeHasAFamily() throws {
        let e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 3)
        for t in e.data.catalog.all {
            XCTAssertEqual(e.tradeFamily(t.id).rawValue, t.family, t.id)
        }
    }

    func testShowcaseGauges() throws {
        let e = try GameEngine.showcase(days: 30, extraTrades: ["kiosk", "cleaning", "bakery", "trucking", "construction", "resrent", "power", "cardealer", "usedcar"])
        for co in e.state.liveCompanies {
            let g = try XCTUnwrap(e.tradeGauge(companyID: co.id))
            XCTAssertTrue((0.0...1.0).contains(g.fraction), co.type)
            XCTAssertFalse(g.label.isEmpty, co.type)
            XCTAssertEqual(g.family, e.tradeFamily(co.type), co.type)
            if co.type == "cafe" {
                XCTAssertEqual(g.label, "Customers served")
                XCTAssertTrue(g.hasData)
            }
            if co.type == "cardealer" { XCTAssertEqual(g.label, "Cars on the lot") }
            if co.type == "resrent" { XCTAssertEqual(g.label, "Let") }
            if co.type == "bakery" { XCTAssertEqual(g.label, "Sold today") }
        }
    }

    func testProductionWordingFollowsTheTrade() throws {
        let trades: [String] = ["brewery", "furniture", "factory", "farm", "vineyard"]
        let e = try GameEngine.showcase(days: 30, extraTrades: trades)
        var labels: [String: String] = [:]
        for co in e.state.liveCompanies where trades.contains(co.type) {
            let g = try XCTUnwrap(e.tradeGauge(companyID: co.id), co.type)
            labels[co.type] = g.label
            if co.type != "factory" { XCTAssertNotEqual(g.label, "Line running", co.type) }
        }
        XCTAssertFalse(labels.isEmpty)
        if let factory = labels["factory"], factory != "Sold today" { XCTAssertEqual(factory, "Line running") }
    }

    func testClosedCompanyStatus() throws {
        var e = try GameEngine.showcase(days: 30)
        let cafe = try XCTUnwrap(e.state.liveCompanies.first { $0.type == "cafe" })
        e.closeCompany(companyID: cafe.id, weeks: 4, giveUpRent: false, pauseSubscriptions: false)
        XCTAssertEqual(e.tradeGauge(companyID: cafe.id)?.status, .closed)
    }
}
