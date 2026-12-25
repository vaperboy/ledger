import XCTest
import GameCore
import Countries
import LateGame
import Property
import PlayerMarket
@testable import Businesses
@testable import Simulation

final class CitySharedRulesTests: XCTestCase {
    private func shop(_ trade: String) throws -> (engine: GameEngine, company: Int, town: String, place: String) {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, trade)
        e.settleCity()
        let company = try XCTUnwrap(e.state.company(id))
        let record = try XCTUnwrap(e.state.premisesRecord(ofBusiness: id))
        return (e, id, JobMarket.townKey(company), try XCTUnwrap(e.state.cityPlaceID(of: record.ref)))
    }

    private func refreshed(_ engine: GameEngine) -> GameEngine {
        var out = engine
        out.update { s, d, _ in s.refreshCityFootfall(companies: Array(s.companies.indices), data: d, engine: engine) }
        return out
    }

    private func footfall(_ e: GameEngine, _ id: Int) -> Double { e.state.company(id)?.value(CompanyKey.cityFootfall).double ?? 0 }

    func testTheWeekOfWeatherIsSplitOverItsDaysWithoutChangingTheWeek() throws {
        let e = try BuildTestSupport.engine()
        let tables = e.data.balance.weather
        let cafe = try XCTUnwrap(e.data.catalog["cafe"]), kiosk = try XCTUnwrap(e.data.catalog["kiosk"])
        let found = try shop("cafe")
        var company = try XCTUnwrap(found.engine.state.company(found.company))
        var cafeWet = 0.0, cafeDry = 0.0, kioskWet = 0.0, kioskDry = 0.0
        for week in 0..<60 {
            let whole = Weather.draw(country: company.countryCode, week: week, seed: 5, tables: tables)
            let days = Weather.days(country: company.countryCode, week: week, seed: 5, tables: tables)
            XCTAssertEqual(days.count, 7)
            XCTAssertEqual(Double(days.reduce(0) { $0 + Int($1.temperature) }) / 7, whole.temperature, accuracy: 1)
            if whole.kind == "rain" || whole.kind == "mixed" { XCTAssertEqual(days.filter { $0.kind == "rain" }.count, whole.rainyDays) }
            for trade in [cafe, kiosk] {
                company.type = trade.id
                let shares = DailyTrade.weekShares(trade, week: week)
                let moved = Weather.dayMultipliers(for: company, trade: trade, week: week, seed: 5, shares: shares, tables: tables)
                XCTAssertEqual(zip(moved, shares).reduce(0) { $0 + $1.0 * $1.1 }, shares.reduce(0, +), accuracy: 0.000001)
                guard whole.kind == "rain" || whole.kind == "mixed", let wet = days.first(where: { $0.kind == "rain" }), let dry = days.first(where: { $0.kind == "sun" }) else { continue }
                if trade.id == "cafe" { cafeWet += moved[wet.day]; cafeDry += moved[dry.day] } else { kioskWet += moved[wet.day]; kioskDry += moved[dry.day] }
            }
        }
        XCTAssertGreaterThan(cafeWet, cafeDry)
        XCTAssertLessThan(kioskWet, kioskDry)
        let ahead = Weather.forecast(country: "NO", week: 4, day: 5, seed: 5, tables: tables)
        XCTAssertEqual(ahead.map(\.day), [5, 6, 0, 1, 2])
        XCTAssertEqual(ahead.map(\.week), [4, 4, 5, 5, 5])
    }

    func testSnowMakesASupplierDeliveryComeADayLate() throws {
        let e = try BuildTestSupport.engine()
        let tables = e.data.balance.weather
        let snow = try XCTUnwrap((0..<520).lazy.flatMap { Weather.days(country: "NO", week: $0, seed: e.state.seed, tables: tables) }.first { $0.kind == "snow" })
        let clear = try XCTUnwrap((0..<520).lazy.flatMap { Weather.days(country: "NO", week: $0, seed: e.state.seed, tables: tables) }.first { $0.kind == "sun" })
        func wait(_ day: DayWeather, weather: Bool) throws -> Int {
            var game = e
            var days: Int?
            game.update { s, d, _ in
                s.week = day.week
                s.day = day.day
                let catalog = MarketCatalog(state: s, data: d)
                var world = s.marketWorld
                s.ensureComputerPlayers(world: &world, catalog: catalog)
                let good = GoodID(rawValue: "coffee")
                guard let listing = s.supplierOpenListing(sellerID: MarketFiller.owner.computerID ?? "", good: good, countryCode: "NO", quantity: 10, price: 1, world: &world, catalog: catalog),
                      case .success = s.supplierBuy(listing: listing, quantity: 1, unitPrice: listing.unitPrice, companyID: 1, buyerCountryCode: "NO", world: &world, catalog: catalog, weather: weather ? d.balance.weather : nil),
                      let last = world.deliveries.last else { return }
                days = last.arrivesOnDay - s.marketToday
            }
            return try XCTUnwrap(days)
        }
        XCTAssertEqual(try wait(snow, weather: true), try wait(snow, weather: false) + 1)
        XCTAssertEqual(try wait(clear, weather: true), try wait(clear, weather: false))
    }

    func testAFinishedBridgeShortensCrossRiverTripsAndBringsPeopleFromTheOtherBank() throws {
        var e = try BuildTestSupport.engine()
        let key = "UK." + e.state.player.cityID
        let map = try XCTUnwrap(e.state.cityTown(key, engine: e)).map
        let ids = map.places.map(\.id)
        let near = try XCTUnwrap(ids.first { map.plan.nearRiverCrossing($0, reach: LateTuning.bundled.landmarks.bridgeReach) })
        let other = try XCTUnwrap(ids.first { map.plan.across(near, $0) })
        let same = try XCTUnwrap(ids.first { $0 != near && !map.plan.across(near, $0) })
        XCTAssertEqual(e.state.cityTripMinutes(key, from: near, to: other, minutes: 40, map: map), 40)
        XCTAssertEqual(e.state.cityBridgeLift(key, placeID: near, map: map), 1)
        e.noteCityLandmarks(key, open: [CityLandmarkOpen(kind: "bridge", upkeepPaid: true)], eventThisWeek: false)
        XCTAssertEqual(e.state.cityTripMinutes(key, from: near, to: other, minutes: 40, map: map), 30)
        XCTAssertEqual(e.state.cityTripMinutes(key, from: near, to: same, minutes: 40, map: map), 40)
        XCTAssertGreaterThan(e.state.cityBridgeLift(key, placeID: near, map: map), 1)
        let far = try XCTUnwrap(ids.first { !map.plan.nearRiverCrossing($0, reach: LateTuning.bundled.landmarks.bridgeReach) })
        XCTAssertEqual(e.state.cityBridgeLift(key, placeID: far, map: map), 1)
        let paid = e.state.cityBridgeLift(key, placeID: near, map: map)
        e.noteCityLandmarks(key, open: [CityLandmarkOpen(kind: "bridge", upkeepPaid: false)], eventThisWeek: false)
        XCTAssertLessThan(e.state.cityBridgeLift(key, placeID: near, map: map), paid)
        XCTAssertGreaterThan(e.state.cityTripMinutes(key, from: near, to: other, minutes: 40, map: map), 30)
    }

    func testATramStopBringsPeopleOnlyFromItsOpeningDateAndIsAnnouncedBefore() throws {
        let game = try shop("cafe")
        let plain = refreshed(game.engine)
        var soon = game.engine
        soon.rememberCityAdditions(game.town, additions: [CityAddition(id: 1, placeID: game.place, kind: "tram", opensAt: Date().timeIntervalSince1970 + 5 * 86_400)])
        XCTAssertEqual(footfall(refreshed(soon), game.company), footfall(plain, game.company))
        let company = try XCTUnwrap(soon.state.company(game.company))
        let read = try XCTUnwrap(soon.cityMap(cityID: company.cityID, countryCode: company.countryCode))
        let notice = try XCTUnwrap(soon.cityStreetNotices(in: read).first { $0.tram })
        XCTAssertGreaterThan(notice.percent, 0)
        XCTAssertNotNil(notice.opensAt)
        XCTAssertTrue(soon.cityMapTags(in: read, layer: nil).contains { $0.placeID == game.place && $0.text.hasPrefix("Tram stop opens") })
        var open = game.engine
        open.rememberCityAdditions(game.town, additions: [CityAddition(id: 1, placeID: game.place, kind: "tram", opensAt: Date().timeIntervalSince1970 - 60)])
        XCTAssertGreaterThan(footfall(refreshed(open), game.company), footfall(plain, game.company))
        XCTAssertTrue(open.upcomingTramStops(in: read).isEmpty)
    }

    func testAStopStoredBeforeOpeningDatesIsStillOpen() throws {
        let decoded = try JSONDecoder().decode(CityAddition.self, from: Data(#"{"id":1,"placeID":"a","kind":"tram"}"#.utf8))
        XCTAssertNil(decoded.opensAt)
        XCTAssertTrue(decoded.isOpen())
        var e = try BuildTestSupport.engine()
        e.update { s, _, _ in s.rest["cityAdds"] = .object(["NO.oslo": .array([.object(["id": .number(1), "place": .string("a"), "kind": .string("tram")])])]) }
        XCTAssertTrue(try XCTUnwrap(e.cityAdditions("NO.oslo").first).isOpen())
    }

    func testAFactorysPowerIsLoweredBySolarFiltersAndAParkAndTheBillFollows() throws {
        XCTAssertEqual(AreaEnvironment.powerPercent(solar: false, filtered: false, park: false), 100)
        XCTAssertEqual(AreaEnvironment.powerPercent(solar: true, filtered: false, park: false), 65)
        XCTAssertLessThan(AreaEnvironment.powerPercent(solar: true, filtered: true, park: true), 65)
        let game = try shop("factory")
        var e = game.engine
        let before = try XCTUnwrap(e.companyAreaPower(game.company))
        XCTAssertFalse(before.solar)
        let record = try XCTUnwrap(e.state.premisesRecord(ofBusiness: game.company))
        let cash = e.state.cash
        XCTAssertTrue(e.fitAreaMeasure(.solarRoof, on: record.ref))
        XCTAssertLessThan(e.state.cash, cash)
        let after = try XCTUnwrap(e.companyAreaPower(game.company))
        XCTAssertGreaterThan(after.savedPercent, before.savedPercent)
        XCTAssertLessThanOrEqual(after.homeDropPercent, before.homeDropPercent)
        let stored = try XCTUnwrap(e.state.company(game.company)).value(CompanyKey.areaPower).double
        XCTAssertLessThan(stored, 1)
        func bill(_ clean: Bool) -> Double {
            var copy = e
            var total = 0.0
            copy.update { s, d, _ in
                guard let i = s.companyIndex(game.company), let bd = d.catalog[s.companies[i].type] else { return }
                if clean { s.companies[i].set(CompanyKey.areaPower, JSONValue.null) }
                total = OverheadShape.settle(&s, i, bd, base: 100_000, util: 0.6, World(state: s, data: d))
            }
            return total
        }
        XCTAssertLessThan(bill(false), bill(true))
    }

    func testFairRentCountsAndTheReadSaysWhatRaisedAndLoweredTheName() throws {
        var e = try BuildTestSupport.engine()
        let flats = BuildTestSupport.addBuilding(&e, kind: .apartments, floors: 3)
        let city = BuildTestSupport.cityID(e), country = e.state.homeCountryCode
        let empty = e.state.areaReputationRead(cityID: city, countryCode: country)
        XCTAssertEqual(empty.lines.map(\.id), ["jobs", "streets", "rent"])
        XCTAssertEqual(empty.lines[2].points, 0)
        let fair = try e.setTownRent(building: flats).get()
        let good = e.state.areaReputationRead(cityID: city, countryCode: country)
        XCTAssertGreaterThan(good.lines[2].points, 0)
        XCTAssertEqual(good.score, e.state.areaReputation(cityID: city, countryCode: country))
        try e.setTownRent(building: flats, rentPerUnit: fair * 1.5).get()
        let dear = e.state.areaReputationRead(cityID: city, countryCode: country)
        XCTAssertLessThan(dear.lines[2].points, 0)
        XCTAssertLessThan(dear.score, good.score)
    }

    func testASurveyCostsMoneyTakesAWeekAndZonesNameWhoGains() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let read = try XCTUnwrap(e.cityMap(cityID: city))
        let plot = try XCTUnwrap(read.places.first { $0.place.area == .countryside })
        let ref = BuildTestSupport.addBuilding(&e, kind: .warehouse)
        e.update { s, _, _ in s.setBuildingDetail(ref, BuildingDetail.cityPlace, .string(plot.id)) }
        let status = try XCTUnwrap(e.areaStatus(ref))
        XCTAssertTrue(status.canSurvey)
        let cash = e.state.cash
        XCTAssertTrue(e.surveyLand(ref))
        XCTAssertEqual(e.state.cash, cash - Double(status.surveyCost), accuracy: 0.01)
        let waiting = try XCTUnwrap(e.areaStatus(ref))
        XCTAssertFalse(waiting.canSurvey)
        XCTAssertEqual(waiting.surveyReadyInWeeks, 1)
        XCTAssertFalse(waiting.deposits.contains { $0.found })
        XCTAssertFalse(e.surveyLand(ref))
        let seen = e
        e.update { s, d, _ in
            s.week += 1
            s.refreshAreaLife(data: d, engine: seen)
        }
        let done = try XCTUnwrap(e.areaStatus(ref))
        XCTAssertNil(done.surveyReadyInWeeks)
        XCTAssertFalse(done.canSurvey)
        let zones = e.cityResourceZones(in: read)
        XCTAssertFalse(zones.isEmpty)
        for zone in zones {
            XCTAssertTrue(zone.placeIDs.contains(zone.bestPlaceID))
            XCTAssertFalse(zone.goods.isEmpty)
        }
        XCTAssertTrue(zones.first { $0.resource == .soil }?.trades.contains("farm") == true)
    }

    func testASurveySharedByTheCityShowsForEveryone() throws {
        var e = try BuildTestSupport.engine()
        let read = try XCTUnwrap(e.cityMap(cityID: e.state.player.cityID))
        let town = read.countryCode + "." + read.cityID
        let plots = read.places.filter { $0.place.area == .countryside }.map(\.id)
        let before = plots.flatMap { e.cityLand($0, in: read) }.filter { $0.yieldPercent != nil }.count
        e.rememberCitySurveys(town, placeIDs: plots)
        XCTAssertGreaterThan(plots.flatMap { e.cityLand($0, in: read) }.filter { $0.yieldPercent != nil }.count, before)
        XCTAssertTrue(plots.flatMap { e.cityLand($0, in: read) }.allSatisfy { $0.chancePercent == nil })
    }
}
