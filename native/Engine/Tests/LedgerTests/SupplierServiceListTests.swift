import XCTest
import GameCore
import Finance
import Businesses
import PlayerMarket
import Production
@testable import Simulation

final class SupplierServiceListTests: XCTestCase {
    fileprivate func game(trades: [String], days: Int = 0) throws -> (GameEngine, [Int]) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 61, computerPlayers: .full)
        e.update { s, _, _ in Ledger.move(&s, 2_000_000_000, why: "Test funds"); s.rest["ldr"] = nil }
        var ids: [Int] = []
        for trade in trades {
            let id = ScenarioTests.start(&e, trade)
            _ = e.openCompany(companyID: id)
            e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
            ids.append(id)
        }
        for _ in 0..<days { e.nextDay() }
        return (e, ids)
    }

    private func assertListed(sellerTrade: String, good raw: String, clients: [String], days: Int = 0, file: StaticString = #filePath, line: UInt = #line) throws {
        let (e, ids) = try game(trades: [sellerTrade] + clients, days: days)
        let good = GoodID(rawValue: raw)
        let own = "co:\(ids[0])"
        for (k, trade) in clients.enumerated() {
            let offers = e.supplierOffers(companyID: ids[k + 1], good: good)
            XCTAssertEqual(offers.first?.sellerID, own, "\(trade): \(sellerTrade) is not listed first for \(raw): \(offers.map(\.sellerName))", file: file, line: line)
            XCTAssertEqual(offers.last?.sellerKind, .government, "\(trade): Government is not last for \(raw)", file: file, line: line)
            XCTAssertGreaterThan(offers.count, 1, file: file, line: line)
        }
    }

    func testAMarketingAgencyIsListedFirstForTheOtherCompaniesAndGovernmentLast() throws {
        try assertListed(sellerTrade: "mktg", good: "marketing", clients: ["cafe", "barber"])
    }

    func testAnAccountingFirmIsListedFirstForTheOtherCompaniesAndGovernmentLast() throws {
        try assertListed(sellerTrade: "acctfirm", good: "accounting", clients: ["cafe", "barber"])
    }

    func testALawFirmIsListedFirstForTheOtherCompaniesAndGovernmentLast() throws {
        try assertListed(sellerTrade: "law", good: "legal", clients: ["cafe", "barber"])
    }

    func testAMarketingAgencyIsListedAfterAWeekOfTrading() throws {
        try assertListed(sellerTrade: "mktg", good: "marketing", clients: ["cafe", "barber"], days: 21)
    }
}

extension SupplierServiceListTests {
    func testABusyAgencyStillOffersItsServices() throws {
        var (e, ids) = try game(trades: ["mktg", "cafe"], days: 21)
        e.update { s, _, _ in
            let i = s.companyIndex(ids[0])!
            s.companies[i].lastWeek.raw["units"] = s.companies[i].lastWeek.raw["cap"]
        }
        let offers = e.supplierOffers(companyID: ids[1], good: GoodID(rawValue: "marketing"))
        XCTAssertEqual(offers.first?.sellerID, "co:\(ids[0])")
        XCTAssertEqual(offers.first?.source, .ownCompany)
        XCTAssertEqual(offers.first?.isService, true)
        XCTAssertEqual(offers.last?.source, .government)
    }

    func testTooManyClientsLowerTheSuppliersQuality() {
        XCTAssertEqual(SupplierRules.overbookedShare(limit: 4, clients: 4), 1)
        XCTAssertEqual(SupplierRules.overbookedShare(limit: 4, clients: 5), 0.8, accuracy: 1e-9)
        XCTAssertEqual(SupplierRules.overbookedShare(limit: 1, clients: 10), SupplierRules.overbookedQualityFloor)
    }

    func testSigningReplacesTheSupplierAndCancellingEndsItAfterOneWeekNotice() throws {
        var (e, ids) = try game(trades: ["mktg", "cafe"], days: 21)
        let good = GoodID(rawValue: "marketing")
        let offers = e.supplierOffers(companyID: ids[1], good: good)
        guard case .signed = e.supplierChoose(companyID: ids[1], good: good, sellerID: offers.last!.sellerID) else { return XCTFail("government not signed") }
        guard case .signed(let row) = e.supplierChoose(companyID: ids[1], good: good, sellerID: "co:\(ids[0])") else { return XCTFail("agency not signed") }
        XCTAssertEqual(SupplierBook.contracts(e.state, companyID: ids[1], good: good).count, 1)
        XCTAssertEqual(row.unitPrice, offers.first?.listedPrice)
        XCTAssertFalse(e.supplierCancel(companyID: ids[1], good: good).isRefused)
        XCTAssertTrue(e.supplierCancel(companyID: ids[1], good: good).isRefused)
        XCTAssertEqual(e.supplierGoods(companyID: ids[1]).first { $0.good == good }?.contracts.first?.noticeWeeksLeft, SupplierRules.noticeWeeks)
        for _ in 0..<(7 * SupplierRules.noticeWeeks + 8) { e.nextDay() }
        XCTAssertTrue(SupplierBook.contracts(e.state, companyID: ids[1], good: good).isEmpty)
    }

    func testAnOwnCompanySuppliesAnotherAtItsNormalPriceThroughTheBooks() throws {
        var (e, ids) = try game(trades: ["mktg", "cafe"], days: 21)
        e.startSuppliedFresh(companyID: ids[1])
        let good = GoodID(rawValue: "marketing")
        let offer = try XCTUnwrap(e.supplierOffers(companyID: ids[1], good: good).first)
        guard case .signed = e.supplierChoose(companyID: ids[1], good: good, sellerID: offer.sellerID) else { return XCTFail() }
        let cash = e.state.cash
        let revenue = e.state.company(ids[0])?.activity.week["rev"] ?? 0
        e.update { s, d, _ in SupplierRestock.run(&s, companyIndex: s.companyIndex(ids[1])!, data: d) }
        e.useHelp(companyID: ids[1], good: good, units: 2)
        let contract = try XCTUnwrap(SupplierBook.contract(e.state, companyID: ids[1], good: good, key: offer.sellerID))
        XCTAssertGreaterThan(contract.spent, 0)
        XCTAssertEqual((e.state.company(ids[0])?.activity.week["rev"] ?? 0) - revenue, contract.spent, accuracy: 1.01)
        XCTAssertEqual(e.state.cash, cash, accuracy: 1.01)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }
}
