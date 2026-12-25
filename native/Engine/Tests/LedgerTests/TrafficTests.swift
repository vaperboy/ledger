import XCTest
import GameCore
import Countries
@testable import Businesses
import Property
@testable import Simulation

final class TrafficTests: XCTestCase {
    func testAJamSlowsAndCostsButNightDeliveryOnlyCosts() {
        XCTAssertEqual(TrafficRules.extraDays(0, level: .jam), 0)
        XCTAssertEqual(TrafficRules.extraDays(5, level: .jam), 2)
        XCTAssertEqual(TrafficRules.minutes(30, level: .jam), 42)
        XCTAssertEqual(TrafficRules.costFactor(level: .jam, night: false), 1.05, accuracy: 0.0001)
        XCTAssertEqual(TrafficRules.costFactor(level: .free, night: false), 1)
        XCTAssertEqual(TrafficRules.costFactor(level: .jam, night: true), 1.04, accuracy: 0.0001)
        XCTAssertEqual(TrafficRules.deliveryLevel(buyer: .jam, seller: .free, night: true), .free)
        XCTAssertEqual(TrafficRules.deliveryLevel(buyer: .free, seller: .jam, night: false), .jam)
        XCTAssertEqual(TrafficRules.customerFactor(level: .jam, driveShare: 0.5), 0.98, accuracy: 0.0001)
        XCTAssertEqual(TrafficRules.customerFactor(level: .free, driveShare: 0.5), 1)
    }

    func testTrafficIsStoredOnlyWhileARoadIsBusy() throws {
        var e = try BuildTestSupport.engine()
        TrafficRulesProbe.store(&e, companies: [1: (.jam, 0.2)], sellers: ["own-1": .jam])
        XCTAssertEqual(e.companyTraffic(companyID: 1).level, .jam)
        TrafficRulesProbe.store(&e, companies: [1: (.free, 0.2)], sellers: [:])
        XCTAssertNil(e.state.rest["trf"])
        XCTAssertNil(e.state.rest["trs"])
        e.setNightDelivery(companyID: 1, true)
        XCTAssertTrue(e.companyTraffic(companyID: 1).night)
        e.setNightDelivery(companyID: 1, false)
        XCTAssertNil(e.state.rest["trn"])
    }

    func testACompanyVehiclePaysTheYearlyRoadTax() throws {
        var e = try BuildTestSupport.engine()
        let tables = e.data.catalog.tables
        let model = try XCTUnwrap(tables.vehicles.first { $0.value.kind == "van" }?.key)
        for code in ["NO", "DE"] {
            let country = try XCTUnwrap(e.data.countries[code])
            let currency = Currency(country: country, rates: ExchangeRates(drift: e.state.exchangeRates.values))
            XCTAssertEqual(VehicleRunning.roadTaxYear(model: model, tables: tables, currency: currency), currency.scaledPrice(3600), accuracy: 0.001)
            if code == "NO" { XCTAssertEqual(VehicleRunning.roadTaxYear(model: model, tables: tables, currency: currency), 3600, accuracy: 0.001) }
        }
    }

    func testAJammedStreetReachesTheCompanyOnIt() throws {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        guard let street = e.trafficStreet(companyID: id) else { throw XCTSkip("the café has no place on the map") }
        let place = try XCTUnwrap(e.state.trafficPlace(companyID: id, data: e.data))
        let parts = place.id.split(separator: ".").map(String.init)
        e.applyTraffic(countryCode: parts[0], cityID: parts[1], streets: [street: 2])
        XCTAssertEqual(e.companyTraffic(companyID: id).level, .jam)
        e.applyTraffic(countryCode: parts[0], cityID: parts[1], streets: [:])
        XCTAssertEqual(e.companyTraffic(companyID: id).level, .free)
    }
}

enum TrafficRulesProbe {
    static func store(_ e: inout GameEngine, companies: [Int: (level: TrafficLevel, driveShare: Double)], sellers: [String: TrafficLevel]) {
        e.update { s, _, _ in TrafficRules.store(&s, companies: companies, sellers: sellers) }
    }
}
