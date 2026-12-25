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
            XCTAssertEqual(CityLayout.openBlocks(town, area, current: 0, taken: places.count * 88 / 100), initial)
            let grown = CityLayout.openBlocks(town, area, current: initial, taken: (places.count * 89 + 99) / 100)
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

    func testEachCountryStartsWithItsLargestCityAndBusyMeansOccupied() throws {
        for country in try CountryBook.bundled().countries {
            let start = try XCTUnwrap(country.startCity)
            if let capital = country.cities.first(where: { CityLayout.isCapital(country: country.code, city: $0.id) }) {
                XCTAssertEqual(start.id, capital.id, country.code)
            } else {
                XCTAssertEqual(start.population, country.cities.map(\.population).max(), country.code)
            }
        }
        XCTAssertFalse(CityHoldingRules.isBusy(taken: 84, open: 100))
        XCTAssertTrue(CityHoldingRules.isBusy(taken: 85, open: 100))
        XCTAssertEqual(CityHoldingRules.monthlyLandTax(value: 1_200_000, held: 0, open: 200, areaTaxPercent: 150), 1500)
    }

    func testBuildingsHaveFloorUnitsWithStableIdsThatAddUp() throws {
        let places = CityLayout.places(try city("NO", "oslo"))
        for place in places {
            let units = place.units()
            XCTAssertEqual(units.reduce(0) { $0 + $1.floorM2 }, place.floorM2, place.id)
            XCTAssertEqual(units.count, place.floorM2 > 0 ? place.floors : 0, place.id)
            XCTAssertEqual(units, place.units())
        }
        XCTAssertEqual(Set(places.flatMap { $0.units().map(\.id) }).count, places.reduce(0) { $0 + $1.units().count })
    }

    func testEveryCountryHasItsOwnStylesAndEveryPlaceWearsAnAllowedOne() throws {
        let tuning = CityTuning.bundled
        for country in try CountryBook.bundled().countries {
            let styles = tuning.styles(country: country.code)
            XCTAssertTrue((2...3).contains(styles.count), country.code)
            XCTAssertEqual(Set(styles.map(\.id)).count, styles.count, country.code)
        }
        let places = CityLayout.places(try city("NO", "oslo"))
        XCTAssertTrue(places.allSatisfy { tuning.allows(style: $0.style, country: "NO") })
        XCTAssertFalse(tuning.allows(style: "victorian", country: "NO"))
    }

    func testAPlaceHasCustomerRoomAndAValueForLandAndBuilding() throws {
        let oslo = try city("NO", "oslo")
        for place in CityLayout.places(oslo) {
            XCTAssertEqual(place.landValue(in: oslo) + place.buildingValue(in: oslo), place.basePrice, place.id)
            XCTAssertGreaterThanOrEqual(place.buildingValue(in: oslo), 0, place.id)
            XCTAssertEqual(place.customerCapacity, place.floorM2 / 3, place.id)
        }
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
        XCTAssertEqual(e.cityRegistrationCompanies().count, e.state.companies.count, name)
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
            var e = try engine(loading: state)
            XCTAssertEqual(e.state.holdings, state.holdings, name)
            e.settleCity()
            placed += e.state.cityRecords().count
            try assertPlaced(e, name)
            XCTAssertEqual(e.state.cash, state.cash, name)
            XCTAssertEqual(e.state.loans, state.loans, name)
            XCTAssertEqual(e.state.leases, state.leases, name)
            XCTAssertEqual(cityKeysRemoved(e.state), cityKeysRemoved(state), name)
            var again = try engine(loading: e.state)
            again.settleCity()
            XCTAssertEqual(again.state.holdings, e.state.holdings, name)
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
        var loaded = try engine(loading: e.state)
        loaded.settleCity()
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

    func testCustomerInputsCarryWhoIsNearNeighboursTransportAndPrices() throws {
        let e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let map = try XCTUnwrap(e.cityMap(cityID: city))
        let shop = try XCTUnwrap(map.places.first { $0.place.area == .oldTown && !$0.place.isLandOnly })
        let neighbourhood = map.neighbourhood()
        let near = try XCTUnwrap(map.places.first { neighbourhood.walkable(shop.id, $0.id) })
        let seen = try XCTUnwrap(e.cityMap(cityID: city, holders: [CityHolder(placeID: near.id, name: "Ann", mine: false, tenure: .lease, trade: "cafe")]))
        let inputs = try XCTUnwrap(seen.customerInputs(for: shop.id, transportStops: [CityTransportStop(x: try XCTUnwrap(neighbourhood.plan.spots[shop.id]).x / CityPlan.cell, y: try XCTUnwrap(neighbourhood.plan.spots[shop.id]).y / CityPlan.cell, passengers: 500), CityTransportStop(x: 999, y: 999, passengers: 1)], priceLevels: [near.id: 1.2]))
        XCTAssertEqual(inputs.neighbours, [CityNeighbour(placeID: near.id, trade: "cafe", mine: false, priceLevel: 1.2)])
        XCTAssertEqual(inputs.transportStops.map(\.passengers), [500])
        XCTAssertGreaterThan(inputs.residents + inputs.workers, 0)
        XCTAssertEqual(inputs.hourlyPassing, shop.place.hourlyProfile())
    }

    func testARentedPlaceIsPutWhereTheRentIsAboutTheSame() throws {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        var loaded = try engine(loading: e.state)
        loaded.settleCity()
        let record = try XCTUnwrap(loaded.state.premisesRecord(ofBusiness: id))
        let rent = loaded.state.premises(of: record).monthlyRent
        XCTAssertGreaterThan(rent, 0)
        let profile = try XCTUnwrap(loaded.state.cityProfile(of: record, data: loaded.data))
        let place = try XCTUnwrap(CityLayout.place(id: try XCTUnwrap(loaded.state.cityPlaceID(of: record.ref)), city: profile))
        XCTAssertLessThan(abs(Double(place.baseRent) - rent) / rent, 0.25, "\(place.baseRent) for \(rent)")
    }

    func testAPlaceTheServerTakesBackLeavesTheGameAndItsMoneyIsBooked() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let map = try XCTUnwrap(e.cityMap(cityID: city))
        let plot = try XCTUnwrap(map.free().first { $0.place.kind == .emptyPlot })
        let ref = try XCTUnwrap(e.adoptCityDeed(CityDeed(placeID: plot.id, countryCode: map.countryCode, cityID: city, tenure: .own, price: plot.price)))
        let cash = e.state.cash
        let note = OnlineSettlement(id: "city-1", amount: 1000, currency: "NOK", kind: "city_sale", label: "Sold.", meta: .object(["release": .string(plot.id), "title": .string("Place sold")]))
        e.update { s, _, _ in _ = CitySettlements.book(&s, note, amount: 1000) }
        XCTAssertNil(e.state.holdings.record(ref))
        XCTAssertEqual(e.state.cash, cash + 1000)
    }

    func testOtherPlayersPlacesShowAsTakenAndServerPlacementsReplaceLocalOnes() throws {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.settleCity()
        let record = try XCTUnwrap(e.state.premisesRecord(ofBusiness: id))
        let local = try XCTUnwrap(e.state.cityPlaceID(of: record.ref))
        let city = try XCTUnwrap(e.state.company(id)?.cityID)
        let map = try XCTUnwrap(e.cityMap(cityID: city))
        let other = try XCTUnwrap(map.free().first)
        let seen = try XCTUnwrap(e.cityMap(cityID: city, holders: [CityHolder(placeID: other.id, name: "Ann", mine: false, tenure: .own, askPrice: other.place.basePrice)]))
        XCTAssertEqual(seen.place(other.id)?.status, .taken)
        XCTAssertEqual(seen.place(other.id)?.forSaleByPlayer, true)
        let next = try XCTUnwrap(map.free(suiting: "cafe").first { $0.id != other.id })
        XCTAssertEqual(e.cityRegistrationCompanies(), ["own.\(id)"])
        e.applyCityPlacements([CityPlacement(companyKey: "own.\(id)", placeID: next.id)])
        XCTAssertNotEqual(local, next.id)
        XCTAssertEqual(e.state.cityPlaceID(of: record.ref), next.id)
    }
}
