import XCTest
import GameCore
import Countries
import Businesses
import Property
import SaveSystem
@testable import Simulation

final class CityLayoutTests: XCTestCase {
    private func allCities() throws -> [CityProfile] {
        try CountryBook.bundled().countries.flatMap { country in country.cities.map { CityProfile(countryCode: country.code, city: $0) } }
    }

    private func city(_ code: String, _ id: String) throws -> CityProfile {
        try XCTUnwrap(allCities().first { $0.countryCode == code && $0.cityID == id })
    }

    func testTheSameCityAlwaysGetsTheSameLayoutAndUniqueIdsAndAddresses() throws {
        let oslo = try city("NO", "oslo")
        let first = CityLayout.places(oslo)
        XCTAssertEqual(first, CityLayout.places(oslo))
        XCTAssertEqual(Set(first.map(\.id)).count, first.count)
        XCTAssertEqual(Set(first.map(\.address)).count, first.count)
        XCTAssertEqual(Set(first.map { "\($0.x),\($0.y)" }).count, first.count)
        for place in first.prefix(40) { XCTAssertEqual(CityLayout.place(id: place.id, city: oslo), place) }
        XCTAssertNil(CityLayout.place(id: "NO.oslo.2.0.0.0", city: oslo))
        XCTAssertNil(CityLayout.place(id: first[0].id, city: try city("NO", "bergen")))
    }

    func testGrowthOpensNewBlocksAtTheEdgeAndKeepsEveryOldPlace() throws {
        let town = try city("NO", "small")
        for area in CityArea.allCases {
            let initial = CityLayout.initialBlocks(town, area)
            let places = CityLayout.places(town, area, blocks: 0..<initial)
            XCTAssertEqual(CityLayout.openBlocks(town, area, current: 0, taken: places.count * 84 / 100), initial)
            let grown = CityLayout.openBlocks(town, area, current: initial, taken: (places.count * 85 + 99) / 100)
            XCTAssertEqual(grown, initial + CityLayout.blocksPerCycle(area))
            let more = CityLayout.places(town, area, blocks: 0..<grown)
            XCTAssertEqual(Array(more.prefix(places.count)), places)
            let added = more.dropFirst(places.count)
            XCTAssertEqual(Set(added.flatMap(\.uses)), Set(places.flatMap(\.uses)), "\(area)")
            XCTAssertEqual(CityLayout.openBlocks(town, area, current: grown, taken: 0), grown)
        }
    }

    func testEveryCityHasEnoughSuitablePlacesForEveryBusinessType() throws {
        let tuning = CityTuning.bundled
        for city in try allCities() {
            let places = CityLayout.places(city)
            var byUse: [String: [CityPlace]] = [:]
            for place in places { for use in place.uses { byUse[use, default: []].append(place) } }
            for need in tuning.needs {
                let suitable = (byUse[need.use] ?? []).filter { $0.suits(trade: need.trade) }.count
                XCTAssertGreaterThanOrEqual(suitable, 4, "\(city.countryCode) \(city.cityID) \(need.trade)")
            }
        }
    }

    func testLargeCitiesHaveMorePlacesThanSmallOnes() throws {
        let small = CityLayout.places(try city("NO", "small")).count
        let middle = CityLayout.places(try city("NO", "bergen")).count
        let large = CityLayout.places(try city("JP", "tyo")).count
        XCTAssertLessThan(small, middle)
        XCTAssertLessThan(middle, large)
    }

    func testTheTableCoversEveryTradeThatNeedsAPlaceAndUsesThePremisesRates() throws {
        let data = try GameData.bundled()
        let tuning = CityTuning.bundled
        for trade in data.catalog.all where trade.family != "rent" {
            guard let use = PremisesExtras.wantedPlaceKind(trade) else { continue }
            XCTAssertEqual(tuning.need(trade: trade.id)?.use, use, trade.id)
        }
        for (use, premises) in data.catalog.tables.premises where use != "home" && use != "none" && use != "slope" {
            XCTAssertEqual(tuning.rates[use]?.price, Int(premises.pricePerM2), use)
            XCTAssertEqual(tuning.rates[use]?.rent, Int(premises.rentPerM2Year), use)
        }
        XCTAssertEqual(tuning.rates["land"]?.price, Int(PropertyTuning.bundled.plot.basePricePerM2))
        XCTAssertEqual(CityArea.allCases.count, tuning.areas.count)
        XCTAssertEqual(Set(tuning.areas.map(\.district)), ["Centre", "Old Town", "Riverside", "Outskirts"])
    }

    func testPeoplePassingFollowsTheHoursOfTheArea() throws {
        let place = try XCTUnwrap(CityLayout.places(try city("NO", "oslo")).first { $0.area == .suburbs })
        let profile = place.hourlyProfile()
        XCTAssertEqual(profile.count, 24)
        XCTAssertGreaterThan(profile[7], profile[2])
        XCTAssertLessThanOrEqual(profile.reduce(0, +), place.footfall)
        XCTAssertGreaterThan(profile.reduce(0, +), place.footfall - 24)
    }

    func testHoardingMakesThePriceAndTheLandTaxClimb() throws {
        let place = try XCTUnwrap(CityLayout.places(try city("NO", "oslo")).first)
        XCTAssertEqual(CityHoldingRules.askingPrice(place, heldAlready: 0, open: 200), place.basePrice)
        XCTAssertEqual(CityHoldingRules.priceMultiplierMille(held: 10, open: 200), 1000)
        XCTAssertEqual(CityHoldingRules.priceMultiplierMille(held: 40, open: 200), Int((exp(0.15 * 7) * 1000).rounded()))
        XCTAssertEqual(CityHoldingRules.priceMultiplierMille(held: 100, open: 200), Int((exp(0.45 * 7) * 1000).rounded()))
        XCTAssertEqual(CityHoldingRules.priceMultiplierMille(held: 2, open: 10), 1000)
        XCTAssertEqual(CityHoldingRules.landTaxPpm(held: 0, open: 200), 10_000)
        XCTAssertEqual(CityHoldingRules.landTaxPpm(held: 100, open: 200), 40_000)
        XCTAssertEqual(CityHoldingRules.monthlyLandTax(value: 1_200_000, held: 0, open: 200), 1000)
        XCTAssertEqual(CityHoldingRules.monthlyLandTax(value: 1_200_000, held: 0, open: 200, emptyMonths: 4), 2000)
        XCTAssertEqual(CityHoldingRules.monthlyLandTax(value: 1_200_000, held: 0, open: 200, emptyMonths: 100), 4000)
        XCTAssertEqual(CityHoldingRules.sellBackPrice(value: 1000), 850)
        let engine = try BuildTestSupport.engine()
        XCTAssertTrue(engine.cityResaleAllowed(price: place.basePrice * 2, place: place))
        XCTAssertFalse(engine.cityResaleAllowed(price: place.basePrice * 2 + 1, place: place))
        XCTAssertFalse(engine.cityResaleAllowed(price: place.basePrice / 3, place: place))
    }

    func testEngineAndServerLayoutsAgreeOnASampleOfCities() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../supabase/tests/city_layout.sql").standardized
        let sql = try String(contentsOf: root, encoding: .utf8)
        var checked = 0
        for line in sql.split(separator: "\n") where line.contains("pg_temp.expect('") {
            let parts = line.components(separatedBy: CharacterSet(charactersIn: "'(), ;")).filter { !$0.isEmpty }
            let at = try XCTUnwrap(parts.firstIndex(of: "pg_temp.expect"))
            let profile = try city(parts[at + 1], parts[at + 2])
            let places = CityArea.allCases.flatMap { area in
                CityLayout.places(profile, area, blocks: 0..<(CityLayout.initialBlocks(profile, area) + CityLayout.blocksPerCycle(area)))
            }
            XCTAssertEqual(places.count, Int(parts[at + 3]), "\(profile.countryCode) \(profile.cityID) count")
            XCTAssertEqual(CityLayout.digest(places), Int(parts[at + 4]), "\(profile.countryCode) \(profile.cityID) digest")
            checked += 1
        }
        XCTAssertGreaterThanOrEqual(checked, 6)
    }
}

final class CityDeedTests: XCTestCase {
    private func cityKeysRemoved(_ state: GameState) -> [HoldingRecord] {
        state.holdings.records.map { record in
            var copy = record
            copy.detail[BuildingDetail.cityPlace] = nil
            return copy
        }.sorted { ($0.ref.kind.rawValue, $0.ref.id) < ($1.ref.kind.rawValue, $1.ref.id) }
    }

    private func engine(loading state: GameState) throws -> GameEngine {
        let (data, events, marketing) = try GameEngine.loadResources()
        return GameEngine(state: state, data: data, events: events, marketing: marketing)
    }

    private func assertPlaced(_ e: GameEngine, _ name: String) throws {
        let records = e.state.cityRecords()
        var seen: Set<String> = []
        for record in records {
            let id = try XCTUnwrap(record.detail[BuildingDetail.cityPlace]?.string, "\(name) \(record.ref)")
            XCTAssertTrue(seen.insert(id).inserted, "\(name) \(id) twice")
            let profile = try XCTUnwrap(e.state.cityProfile(of: record, data: e.data))
            XCTAssertNotNil(CityLayout.place(id: id, city: profile), "\(name) \(id)")
        }
        XCTAssertEqual(e.cityRegistrationItems().count, records.count, name)
    }

    func testEverySaveOfEveryVersionLoadsWithAPlaceForEverythingAndNothingPaidOrLost() throws {
        let golden = try XCTUnwrap(Bundle.module.resourceURL?.appendingPathComponent("Golden"))
        let names = try FileManager.default.contentsOfDirectory(atPath: golden.path).filter { $0.hasPrefix("save_") && !$0.hasPrefix("save_player") }.sorted()
        var versions = 0, placed = 0
        for name in names {
            let data = try Data(contentsOf: golden.appendingPathComponent(name))
            let state: GameState
            if name.hasSuffix(".ledgersave") {
                let envelope = try JSONDecoder().decode(JSONValue.self, from: data)
                state = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(envelope["state"]))
                versions += 1
            } else {
                guard let imported = try? LegacyImporter.importText(String(decoding: data, as: UTF8.self)) else { continue }
                state = imported
            }
            let e = try engine(loading: state)
            placed += e.state.cityRecords().count
            try assertPlaced(e, name)
            XCTAssertEqual(e.state.cash, state.cash, name)
            XCTAssertEqual(e.state.loans, state.loans, name)
            XCTAssertEqual(e.state.leases, state.leases, name)
            XCTAssertEqual(cityKeysRemoved(e.state), cityKeysRemoved(state), name)
            XCTAssertEqual(try engine(loading: e.state).state.holdings, e.state.holdings, name)
        }
        XCTAssertGreaterThanOrEqual(versions, 21)
        XCTAssertGreaterThan(placed, 0)
    }

    func testPlotsBuildingsAndPremisesGetPlacesInTheRightAreaWithoutMoneyMoving() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let plot = try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .warehouse).get()
        let central = try e.buyPlot(cityID: city, district: "Centre", intendedKind: .shop).get()
        let house = BuildTestSupport.addBuilding(&e, kind: .house, district: "Old Town")
        let factory = BuildTestSupport.addBuilding(&e, kind: .factory, district: "Outskirts")
        _ = ScenarioTests.start(&e, "cafe")
        let before = e.state
        let loaded = try engine(loading: e.state)
        try assertPlaced(loaded, "built")
        XCTAssertEqual(loaded.state.cash, before.cash)
        XCTAssertEqual(loaded.state.loans, before.loans)
        XCTAssertEqual(cityKeysRemoved(loaded.state), cityKeysRemoved(before))
        func area(_ ref: AssetRef) throws -> CityArea {
            let record = try XCTUnwrap(loaded.state.holdings.record(ref))
            let id = try XCTUnwrap(loaded.state.cityPlaceID(of: ref))
            return try XCTUnwrap(CityLayout.place(id: id, city: try XCTUnwrap(loaded.state.cityProfile(of: record, data: loaded.data)))).area
        }
        XCTAssertEqual(try area(plot), .harbour)
        XCTAssertEqual(try area(central), .centre)
        XCTAssertEqual(try area(house), .oldTown)
        XCTAssertEqual(try area(factory), .harbour)
        XCTAssertEqual(loaded.state.building(factory), before.building(factory))
    }

    func testAdoptingAndReleasingACityDeedIsRepeatableAndMovesNoMoney() throws {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        let city = try XCTUnwrap(e.state.company(id)?.cityID)
        let map = try XCTUnwrap(e.cityMap(cityID: city))
        let premisesBefore = e.state.locationCount(ofBusiness: id)
        let cash = e.state.cash
        let shop = try XCTUnwrap(map.free(suiting: "cafe").first)
        let deed = CityDeed(placeID: shop.id, countryCode: map.countryCode, cityID: city, tenure: .lease, companyID: id)
        let ref = try XCTUnwrap(e.adoptCityDeed(deed))
        XCTAssertEqual(e.adoptCityDeed(deed), ref)
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertEqual(e.state.locationCount(ofBusiness: id), premisesBefore + 1)
        XCTAssertEqual(e.cityMap(cityID: city)?.place(shop.id)?.status, .mine)

        let plot = try XCTUnwrap(map.free().first { $0.place.kind == .emptyPlot })
        let bought = try XCTUnwrap(e.adoptCityDeed(CityDeed(placeID: plot.id, countryCode: map.countryCode, cityID: city, tenure: .own, price: plot.price)))
        XCTAssertEqual(bought.kind, .plot)
        XCTAssertEqual(e.state.plot(bought)?.price, Double(plot.price))
        let home = try XCTUnwrap(map.free().first { $0.place.kind == .house })
        let built = try XCTUnwrap(e.adoptCityDeed(CityDeed(placeID: home.id, countryCode: map.countryCode, cityID: city, tenure: .own, price: home.price)))
        XCTAssertNotNil(e.state.building(built))
        XCTAssertEqual(e.state.cash, cash)

        XCTAssertTrue(e.releaseCityDeed(placeID: shop.id))
        XCTAssertFalse(e.releaseCityDeed(placeID: shop.id))
        XCTAssertNil(e.state.holdings.record(ref))
        XCTAssertEqual(e.state.locationCount(ofBusiness: id), premisesBefore)
        XCTAssertEqual(e.cityMap(cityID: city)?.place(shop.id)?.status, .free)
    }

    func testOtherPlayersPlacesShowAsTakenAndServerPlacementsReplaceLocalOnes() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let plot = try e.buyPlot(cityID: city, district: "Centre", intendedKind: .shop).get()
        var loaded = try engine(loading: e.state)
        let local = try XCTUnwrap(loaded.state.cityPlaceID(of: plot))
        let map = try XCTUnwrap(loaded.cityMap(cityID: city))
        let other = try XCTUnwrap(map.free().first)
        let seen = try XCTUnwrap(loaded.cityMap(cityID: city, holders: [CityHolder(placeID: other.id, name: "Ann", mine: false, tenure: .own, askPrice: other.place.basePrice)]))
        XCTAssertEqual(seen.place(other.id)?.status, .taken)
        XCTAssertEqual(seen.place(other.id)?.forSaleByPlayer, true)
        let next = try XCTUnwrap(map.free().first { $0.place.kind == .emptyPlot })
        loaded.applyCityPlacements([CityPlacement(kind: "plot", itemID: plot.id, placeID: next.id)])
        XCTAssertNotEqual(local, next.id)
        XCTAssertEqual(loaded.state.cityPlaceID(of: plot), next.id)
    }
}
