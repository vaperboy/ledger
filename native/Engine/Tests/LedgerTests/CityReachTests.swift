import XCTest
import GameCore
import Businesses
import Countries
import PlayerMarket
import Property
@testable import Simulation

final class CityReachTests: XCTestCase {
    private func cafe() throws -> (engine: GameEngine, company: Int) {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.settleCity()
        return (e, id)
    }

    private func place(_ engine: GameEngine, _ id: Int) throws -> String {
        try XCTUnwrap(engine.companySite(id)?.placeID)
    }

    func testTheCircleHoldsExactlyWhatFootfallCountsAndTheGroupsAddUp() throws {
        let game = try cafe()
        let here = try place(game.engine, game.company)
        let circle = try XCTUnwrap(game.engine.walkingCircle(placeID: here, trade: "cafe"))
        let company = try XCTUnwrap(game.engine.state.company(game.company))
        let read = try XCTUnwrap(game.engine.cityMap(cityID: company.cityID))
        let inputs = try XCTUnwrap(read.customerInputs(for: here))
        XCTAssertEqual(circle.residents, inputs.residents)
        XCTAssertEqual(circle.workers, inputs.workers)
        XCTAssertEqual(circle.groups.reduce(0) { $0 + $1.people }, inputs.residents + inputs.workers)
        XCTAssertEqual(circle.groups.reduce(0) { $0 + $1.share }, 1, accuracy: 0.0001)
        XCTAssertGreaterThan(circle.placeIDs.count, 0)
        XCTAssertFalse(circle.placeIDs.contains(here))
        XCTAssertNotNil(circle.footfallFactor)
        XCTAssertEqual(circle.groups.filter { $0.id.hasPrefix("home.") }.reduce(0) { $0 + $1.people }, circle.residents)
        print("CIRCLE \(circle.radiusMetres)m places \(circle.placeIDs.count) residents \(circle.residents) workers \(circle.workers) stops \(circle.stops.count) civic \(circle.civic.map(\.name))")
    }

    func testTheCircleGivesTheSameFootfallAsTheWeeklyRule() throws {
        let game = try cafe()
        var after = game.engine
        after.update { s, d, _ in s.refreshCityFootfall(companies: Array(s.companies.indices), data: d, engine: game.engine) }
        let stored = try XCTUnwrap(after.state.company(game.company)).value(CompanyKey.cityFootfall).double
        XCTAssertGreaterThan(stored, 0)
        let nearby = try XCTUnwrap(after.whoLivesNearby(companyID: game.company))
        XCTAssertEqual(try XCTUnwrap(nearby.footfallFactor), stored, accuracy: 0.001)
    }

    func testASameTradeNeighbourShowsInsideTheCircle() throws {
        let game = try cafe()
        let here = try place(game.engine, game.company)
        let first = try XCTUnwrap(game.engine.walkingCircle(placeID: here, trade: "cafe"))
        let next = try XCTUnwrap(first.placeIDs.first)
        var crowded = game.engine
        let company = try XCTUnwrap(crowded.state.company(game.company))
        crowded.rememberCityNeighbours("\(company.countryCode).\(company.cityID)", holders: [CityHolder(placeID: next, name: "Other", mine: false, tenure: .lease, trade: "cafe")])
        let found = try XCTUnwrap(crowded.walkingCircle(placeID: here, trade: "cafe"))
        XCTAssertEqual(found.sameTrade.map(\.placeID), [next])
        XCTAssertLessThan(try XCTUnwrap(found.footfallFactor), try XCTUnwrap(first.footfallFactor))
    }

    func testEverySupplierInTheListHasAPlaceAndTheListsOwnDays() throws {
        let game = try cafe()
        var engine = game.engine
        engine.update { s, d, _ in
            var world = s.marketWorld
            let catalog = MarketCatalog(state: s, data: d)
            s.ensureComputerPlayers(world: &world, catalog: catalog)
            s.refreshImportOffers(world: &world, catalog: catalog, onlyCountry: "NO")
            s.marketWorld = world
        }
        var seen = 0
        for need in engine.state.supplierNeeds(of: try XCTUnwrap(engine.state.company(game.company)), data: engine.data) {
            let offers = engine.supplierOffers(companyID: game.company, good: need.good)
            let hauls = engine.supplierHauls(companyID: game.company, good: need.good)
            if offers.contains(where: \.isService) { XCTAssertTrue(hauls.isEmpty); continue }
            for offer in offers {
                let haul = try XCTUnwrap(hauls[offer.sellerID], offer.sellerName)
                XCTAssertEqual(haul.days, offer.deliveryDays)
                XCTAssertEqual(haul.shippingPerUnit, 0)
                XCTAssertNotNil(haul.from.placeID, offer.sellerName)
                if haul.range == .sameCity { XCTAssertNotNil(haul.metres) }
                XCTAssertEqual(haul, engine.supplierHaul(companyID: game.company, good: need.good, sellerID: offer.sellerID))
                seen += 1
                print("HAUL \(need.good.rawValue) \(offer.sellerName) \(haul.from.cityName) \(haul.port?.rawValue ?? "-") \(haul.metres ?? -1)m \(haul.days)d")
            }
        }
        XCTAssertGreaterThan(seen, 0)
    }

    func testImportsLandAtTheNearestPortAndAnInlandCountryUsesItsAirport() throws {
        let data = try BuildTestSupport.engine().data
        func profiles(_ code: String) throws -> [CityProfile] {
            let country = try XCTUnwrap(data.countries[code])
            return country.coreCities.map { CityProfile(countryCode: code, city: $0) }
        }
        let norway = try profiles("NO")
        let oslo = try XCTUnwrap(norway.first { $0.cityID == "oslo" })
        let port = CityPorts.importPort(for: oslo, others: norway)
        XCTAssertEqual(port.kind, .harbour)
        XCTAssertEqual(port.cityID, "oslo")
        XCTAssertNotNil(port.placeID)
        for code in ["CH", "LT", "US", "DE"] {
            for city in try profiles(code) {
                let found = CityPorts.importPort(for: city, others: try profiles(code))
                XCTAssertEqual(found.countryCode, code)
                if found.kind == .airport { XCTAssertEqual(found.cityID, city.cityID) }
                else { XCTAssertFalse(CityZones.isInland(country: code, city: found.cityID)) }
            }
        }
    }

    func testCityPointsAreRealDistancesAndCoverEveryNamedCity() throws {
        let data = try BuildTestSupport.engine().data
        for country in data.countries.countries {
            for city in country.cities where !city.id.hasPrefix("small") {
                XCTAssertNotNil(CityPoints.point(country: country.code, city: city.id), "\(country.code).\(city.id)")
            }
        }
        XCTAssertEqual(try XCTUnwrap(CityPoints.kilometres(country: "NO", city: "oslo", toCountry: "NO", toCity: "bergen")), 305, accuracy: 15)
        XCTAssertEqual(try XCTUnwrap(CityPoints.kilometres(country: "UK", city: "lon", toCountry: "FR", toCity: "par")), 344, accuracy: 15)
    }
}
