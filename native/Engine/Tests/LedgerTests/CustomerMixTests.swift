import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class CustomerMixTests: XCTestCase {
    func engine(trade: String, weeks: Int) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 777)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 80_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: trade, cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6 + 3_000_000)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
        }
        for _ in 0..<(weeks * 7) { e.nextDay() }
        return (e, id)
    }

    func testEveryTradeHasOneCustomerMix() throws {
        let e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 1)
        for id in ["cafe", "grocery", "boutique", "kiosk"] { XCTAssertEqual(CustomerMix.kind(try XCTUnwrap(e.data.catalog[id])), .consumers, id) }
        for id in ["factory", "farm", "salmon", "wholesale"] { XCTAssertEqual(CustomerMix.kind(try XCTUnwrap(e.data.catalog[id])), .businesses, id) }
        for id in ["cardealer", "hardware", "hotel", "carrepair"] {
            let bd = try XCTUnwrap(e.data.catalog[id])
            XCTAssertEqual(CustomerMix.kind(bd), .mixed, id)
            XCTAssertGreaterThan(CustomerMix.consumerShare(bd), 0, id)
            XCTAssertLessThan(CustomerMix.consumerShare(bd), 1, id)
        }
        for bd in e.data.catalog.all {
            let share = CustomerMix.consumerShare(bd)
            XCTAssertTrue((0...1).contains(share), bd.id)
            XCTAssertEqual(CustomerMix.sellsToBusinesses(bd), CustomerMix.kind(bd) != .consumers, bd.id)
        }
    }

    func testDemandRespectsTheMix() throws {
        let (e, id) = try engine(trade: "hardware", weeks: 4)
        let co = try XCTUnwrap(e.state.company(id))
        let bd = try XCTUnwrap(e.data.catalog["hardware"])
        let d = DemandModel.compute(co, bd, World(state: e.state, data: e.data))
        XCTAssertEqual(try XCTUnwrap(d.part("consumers")), CustomerMix.consumerShare(bd), accuracy: 1e-9)
        XCTAssertGreaterThan(d.potential, d.customers)

        let (cafe, cafeID) = try engine(trade: "cafe", weeks: 4)
        let cd = DemandModel.compute(try XCTUnwrap(cafe.state.company(cafeID)), try XCTUnwrap(cafe.data.catalog["cafe"]), World(state: cafe.state, data: cafe.data))
        XCTAssertNil(cd.part("consumers"))
        XCTAssertEqual(cd.potential, cd.customers, accuracy: 1e-9)
    }

    func testAFactoryNeverBooksConsumerSales() throws {
        var (e, id) = try engine(trade: "factory", weeks: 2)
        for _ in 0..<(10 * 7) { e.nextDay() }
        let co = try XCTUnwrap(e.state.company(id))
        let bd = try XCTUnwrap(e.data.catalog["factory"])
        let d = DemandModel.compute(co, bd, World(state: e.state, data: e.data))
        XCTAssertEqual(d.customers, 0, accuracy: 1e-9)
        XCTAssertGreaterThan(d.potential, 0)
        XCTAssertEqual(co.value("lastW")["units"].double, 0, accuracy: 1e-9)
        XCTAssertEqual(co.activity.total["rev"] ?? 0, 0, accuracy: 1)
        XCTAssertTrue(CustomerMix.weeks(co).allSatisfy { $0.consumers == 0 })
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testAFactoryKeepsAnOutputForItsDeskWithoutConsumerSales() throws {
        var (e, id) = try engine(trade: "factory", weeks: 6)
        for _ in 0..<(4 * 7) { e.nextDay() }
        let products = try XCTUnwrap(e.salesDesk(companyID: id)).products
        XCTAssertFalse(products.isEmpty)
        XCTAssertTrue(products.allSatisfy { $0.weeklyOutput > 1 }, "output follows what the plant can make")
    }

    func testAShopSellsToConsumersOnly() throws {
        var (e, id) = try engine(trade: "cafe", weeks: 2)
        for _ in 0..<(8 * 7) { e.nextDay() }
        let co = try XCTUnwrap(e.state.company(id))
        let weeks = CustomerMix.weeks(co)
        XCTAssertFalse(weeks.isEmpty)
        XCTAssertGreaterThan(weeks.reduce(0) { $0 + $1.consumers }, 0)
        XCTAssertEqual(weeks.reduce(0) { $0 + $1.businesses }, 0, accuracy: 1e-9)
        XCTAssertTrue(e.state.bills.receivables(of: id).allSatisfy { $0.int("ac") != 0 || $0.int("ct") != 0 }, "no invented trade customers owe the shop")
    }

    func testBusinessSalesFromRealCompaniesLandInTheBusinessSeries() throws {
        var (e, id) = try engine(trade: "hardware", weeks: 4)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].set("accts", .array([.object(["id": 1, "name": "Acme Builders", "f": 0.2, "rel": 30, "w0": .number(Double(s.week)), "disc": 0, "t": "cleaning"])]))
        }
        for _ in 0..<(8 * 7) { e.nextDay() }
        let weeks = CustomerMix.weeks(try XCTUnwrap(e.state.company(id)))
        XCTAssertGreaterThan(weeks.reduce(0) { $0 + $1.businesses }, 0)
        XCTAssertGreaterThan(weeks.reduce(0) { $0 + $1.consumers }, 0)
        let last = try XCTUnwrap(e.state.company(id))
        XCTAssertGreaterThan(e.state.bills.receivables(of: id).filter { $0.int("ac") == 1 }.count, 0, "an account is invoiced")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testNoVolumeTenderComesFromAnInventedPrivateBuyer() {
        let volume = ProjectTenders.catalog.values.flatMap { $0 }.filter { $0.volume }
        XCTAssertFalse(volume.isEmpty)
        XCTAssertTrue(volume.allSatisfy { $0.buyer != "priv" })
    }
}
