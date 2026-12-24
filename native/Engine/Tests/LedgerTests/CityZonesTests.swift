import XCTest
import GameCore
import Countries
import Businesses
import Property
@testable import Simulation

final class CityZonesTests: XCTestCase {
    private let tuning = CityTuning.bundled

    private func allCities() throws -> [CityProfile] {
        try CountryBook.bundled().countries.flatMap { country in country.cities.map { CityProfile(countryCode: country.code, city: $0) } }
    }

    private func city(_ code: String, _ id: String) throws -> CityProfile {
        try XCTUnwrap(allCities().first { $0.countryCode == code && $0.cityID == id })
    }

    private func refusal(_ place: CityPlace, _ trade: String, _ town: CityProfile) -> String? {
        CityZones.refusal(trade: trade, at: place, country: town.countryCode, city: town.cityID)
    }

    func testEveryZoneOfEveryCityOpensWithItsSharesOfUsedReadyAndFree() throws {
        for town in try allCities() {
            for area in CityArea.allCases {
                let places = CityLayout.places(town, area, blocks: 0..<CityLayout.initialBlocks(town, area))
                XCTAssertEqual(places.filter(\.role.used).count * 100, places.count * 45, "\(town.countryCode) \(town.cityID) \(area)")
                XCTAssertEqual(places.filter { $0.role == .ready }.count * 100, places.count * 25, "\(town.countryCode) \(town.cityID) \(area)")
                XCTAssertEqual(places.filter { $0.role == .plot }.count * 100, places.count * 30, "\(town.countryCode) \(town.cityID) \(area)")
            }
        }
    }

    func testEveryCityHasTwoEmptyAllowedPlacesForEveryTradeAndItsPublicBuildings() throws {
        for town in try allCities() {
            let places = CityLayout.places(town)
            let empty = places.filter { $0.role == .ready || $0.role == .plot }
            var byUse: [String: [CityPlace]] = [:]
            for place in empty { for use in place.uses { byUse[use, default: []].append(place) } }
            for need in tuning.needs {
                let fitting = (byUse[need.use] ?? []).lazy.filter { CityOpening.fits(need, $0) && self.refusal($0, need.trade, town) == nil }
                XCTAssertGreaterThanOrEqual(fitting.prefix(2).count, 2, "\(town.countryCode) \(town.cityID) \(need.trade)")
            }
            let civic = Set(places.compactMap(\.civic))
            XCTAssertTrue(civic.isSuperset(of: ["School", "Town hall", "Fire station", "Bus stop", "Park"]), "\(town.cityID) \(civic)")
        }
    }

    func testBuildingsOfTheStateKeepEveryZoneRule() throws {
        for town in try allCities() {
            for place in CityLayout.places(town) {
                let zone = CityZones.zone(place.area)
                if zone.maxSide > 0 { XCTAssertLessThanOrEqual(place.side, zone.maxSide, "\(town.cityID) \(place.id)") }
                if place.role == .firm || (place.role == .ready && !place.uses.isEmpty) {
                    XCTAssertTrue(tuning.needs.contains { place.uses.contains($0.use) && CityZones.check($0.category, area: place.area, m2: place.usableM2, side: place.side, country: town.countryCode, city: town.cityID) == nil },
                                  "\(town.cityID) \(place.area) \(place.uses) \(place.usableM2) \(place.side)")
                }
                if let most = CityZones.maxFloors(place.area, block: nil, lot: nil, country: town.countryCode, city: town.cityID), place.floorM2 > 0 {
                    XCTAssertLessThanOrEqual(place.floors, most, "\(town.cityID) \(place.id)")
                }
                if place.kind == .house { XCTAssertNotNil(zone.rules["house"] ?? zone.rules["flats"], place.id) }
                if place.area == .oldTown && place.floorM2 > 0 {
                    XCTAssertNotEqual(tuning.style(place.style, country: town.countryCode)?.modern, true, place.id)
                    XCTAssertLessThanOrEqual(place.floors, 5, place.id)
                }
            }
        }
    }

    func testAFactoryInTheOldTownHomesByIndustryAndANightclubBesideHomesAreRefusedWithAReason() throws {
        let town = try city("NO", "oslo")
        let places = CityLayout.places(town)
        let old = try XCTUnwrap(places.first { $0.area == .oldTown && $0.role == .plot })
        let works = try XCTUnwrap(refusal(old, "factory", town))
        XCTAssertTrue(works.hasPrefix("Factories: not allowed in Old town."), works)
        XCTAssertTrue(works.hasSuffix("Try Harbour and industry."), works)
        let homes = try XCTUnwrap(CityZones.refusal("house", area: .harbour, m2: 120, side: 1, country: "NO", city: "oslo"))
        XCTAssertTrue(homes.hasPrefix("Houses: not allowed in Harbour and industry."), homes)
        let beside = try XCTUnwrap(places.first { place in
            place.area == .centre && places.contains { $0.area == .centre && $0.block == place.block && $0.kind == .house } && place.kind != .house
        })
        XCTAssertEqual(CityZones.refusal("nightclub", at: beside, country: "NO", city: "oslo"), "Nightclubs: needs distance to homes, and a home is next door.")
        XCTAssertEqual(CityZones.name(.harbour, country: "DE", city: "muc"), "Industrial park")
        XCTAssertNil(CityZones.refusal("food", area: .oldTown, m2: 70, side: 1, country: "NO", city: "oslo"))
        XCTAssertNotNil(CityZones.refusal("market", area: .oldTown, m2: 1200, side: 2, country: "NO", city: "oslo"))
    }

    func testANewPlotIsZonedAndAnOldPlotKeepsWorking() throws {
        var e = try BuildTestSupport.engine()
        e.update { s, _, _ in s.cash = 2_000_000_000 }
        let city = BuildTestSupport.cityID(e)
        XCTAssertEqual(e.buyPlot(cityID: city, district: "Centre", intendedKind: .factory).failure.map(\.message)?.hasPrefix("Factories: not allowed in"), true)
        let ref = try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .factory).get()
        XCTAssertEqual(e.state.plot(ref)?.zoned, true)
        let home = try e.buyPlot(cityID: city, district: "Centre", intendedKind: .house).get()
        XCTAssertEqual(e.startBuild(plot: home, kind: .house, floors: 1, mode: .selfManaged).failure?.message.hasPrefix("Homes start on floor 2"), true)
        var old = try XCTUnwrap(e.state.plot(ref))
        old.district = "Old Town"
        XCTAssertNotNil(e.state.zoneRefusal(.factory, plot: old, of: AssetRef(kind: .plot, id: -5), floors: 1))
        old.zoned = nil
        XCTAssertNil(e.state.zoneRefusal(.factory, plot: old, of: AssetRef(kind: .plot, id: -5), floors: 1))
        let plain = try JSONDecoder().decode(Plot.self, from: try JSONEncoder().encode(old))
        XCTAssertNil(plain.zoned)
    }

    func testNobodyHoldsTwoStarterPlacesAndStatePlacesAreNotForTaking() throws {
        var e = try BuildTestSupport.engine()
        e.update { s, _, _ in s.cash = 2_000_000_000 }
        let city = BuildTestSupport.cityID(e)
        let map = try XCTUnwrap(e.cityMap(cityID: city))
        let home = try XCTUnwrap(map.places.first { $0.role == .home })
        XCTAssertEqual(home.status, .taken)
        XCTAssertEqual(e.buyCityPlace(placeID: home.id, cityID: city, countryCode: map.countryCode, price: home.price), .taken)
        let starters = map.places.filter { $0.place.starter && $0.status == .free }
        XCTAssertGreaterThanOrEqual(starters.count, 2)
        XCTAssertNotNil(e.adoptCityDeed(CityDeed(placeID: starters[0].id, countryCode: map.countryCode, cityID: city, tenure: .own, price: starters[0].price)))
        let profile = try XCTUnwrap(e.cityProfile(cityID: city, countryCode: map.countryCode))
        XCTAssertTrue(e.state.holdsStarter(besides: starters[1].place, profile: profile))
        XCTAssertFalse(e.state.holdsStarter(besides: starters[0].place, profile: profile))
    }

    func testTheFirstCompaniesAreAGoodMixAndNeverFillATown() throws {
        for code in ["NO", "UK", "JP"] {
            let country = try XCTUnwrap(CountryBook.bundled().countries.first { $0.code == code })
            let town = CityProfile(countryCode: code, city: try XCTUnwrap(country.startCity))
            let firms = CityOpening.firms(town)
            let places = CityLayout.places(town)
            XCTAssertEqual(firms.count, places.filter { $0.role == .firm }.count, code)
            var counts: [String: Int] = [:]
            for firm in firms { counts[firm.trade, default: 0] += 1 }
            XCTAssertGreaterThanOrEqual(counts.count, 25, "\(code) \(counts)")
            XCTAssertLessThanOrEqual((counts.values.max() ?? 0) * 100, firms.count * 12, "\(code) \(counts)")
            XCTAssertLessThan((firms.count + places.filter(\.role.heldByState).count) * 100, places.count * 85)
        }
    }

    func testATownStopsAtItsBorder() throws {
        let town = try city("NO", "small")
        for area in CityArea.allCases {
            let border = CityLayout.borderBlocks(town, area)
            XCTAssertGreaterThan(border, CityLayout.initialBlocks(town, area))
            XCTAssertEqual(CityLayout.openBlocks(town, area, current: 0, taken: 1_000_000), border)
        }
    }

    func testWalkingDistanceAndNeighboursFollowTheMapAndNotTheOldGrid() throws {
        let town = try city("NO", "oslo")
        let places = CityLayout.places(town)
        let map = CityNeighbourhood(countryCode: town.countryCode, cityID: town.cityID, places: places)
        let first = try XCTUnwrap(places.first { $0.area == .oldTown && $0.block == 0 && $0.lot == 0 })
        for other in places where other.area == first.area && other.block == first.block && other.id != first.id {
            XCTAssertTrue(map.walkable(first.id, other.id), other.id)
        }
        let a = try XCTUnwrap(map.plan.spots[first.id])
        var near = 0
        for other in places where other.id != first.id {
            let b = try XCTUnwrap(map.plan.spots[other.id])
            if map.walkable(first.id, other.id) {
                near += 1
                let x = max(0, max(b.x - a.x - a.side * CityPlan.cell, a.x - b.x - b.side * CityPlan.cell))
                let y = max(0, max(b.y - a.y - a.side * CityPlan.cell, a.y - b.y - b.side * CityPlan.cell))
                XCTAssertLessThanOrEqual(x + y, tuning.rules.walkDistance * CityPlan.cell, other.id)
            }
        }
        XCTAssertGreaterThan(near, 3)
        let apart = places.filter { abs($0.x - first.x) + abs($0.y - first.y) <= tuning.rules.walkDistance && $0.id != first.id }
            .filter { !map.walkable(first.id, $0.id) }
        XCTAssertFalse(apart.isEmpty)
    }

    private func overlap(_ a: CityPlanRect, _ b: CityPlanRect) -> Bool {
        a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.depth && b.y < a.y + a.depth
    }

    func testTownsAreBuiltClosedAlongTheirStreets() throws {
        for (code, id, most) in [("NO", "oslo", 11_500), ("NO", "small", 5_200), ("US", "nyc", 16_500)] {
            let town = try city(code, id)
            let places = CityLayout.places(town)
            let plan = CityNeighbourhood(countryCode: code, cityID: id, places: places).plan
            XCTAssertLessThan(plan.bounds.width / CityPlan.cell * (plan.bounds.depth / CityPlan.cell), most, id)
            let rects = plan.spots.mapValues { CityPlanRect(x: $0.x, y: $0.y, width: $0.side * CityPlan.cell, depth: $0.side * CityPlan.cell) }
            XCTAssertEqual(rects.count, places.count)
            var close = 0
            for place in places {
                let rect = try XCTUnwrap(rects[place.id])
                for ground in plan.grounds { XCTAssertFalse(overlap(rect, ground.rect), "\(id) \(place.id) \(ground)") }
                let near = plan.edges.contains { edge in
                    let box = CityPlanRect(x: min(edge.from.x, edge.to.x), y: min(edge.from.y, edge.to.y), width: max(abs(edge.to.x - edge.from.x), 1), depth: max(abs(edge.to.y - edge.from.y), 1))
                    return overlap(CityPlanRect(x: rect.x - 2000, y: rect.y - 2000, width: rect.width + 4000, depth: rect.depth + 4000), box)
                }
                if near { close += 1 }
            }
            XCTAssertGreaterThan(close * 100, places.count * 97, id)
            let list = Array(rects)
            for (i, a) in list.enumerated() {
                for b in list.dropFirst(i + 1) { XCTAssertFalse(overlap(a.value, b.value), "\(id) \(a.key) \(b.key)") }
            }
            XCTAssertTrue(plan.grounds.contains { $0.kind == .water } && plan.grounds.contains { $0.kind == .square })
        }
    }

    func testTheLandFollowsTheCountryAndTallBuildingsStandInTheCentre() throws {
        let norway = CityNeighbourhood(countryCode: "NO", cityID: "oslo", places: CityLayout.places(try city("NO", "oslo"))).plan
        let netherlands = tuning.geography["NL"]
        XCTAssertEqual(netherlands?.hills, 0)
        XCTAssertTrue(norway.grounds.contains { $0.kind == .hill } && norway.grounds.contains { $0.kind == .forest })
        for country in try CountryBook.bundled().countries { XCTAssertNotNil(tuning.geography[country.code], country.code) }
        let places = CityLayout.places(try city("US", "nyc"))
        XCTAssertGreaterThan(places.filter { $0.floorM2 > 0 && $0.floors <= 5 }.count * 100, places.filter { $0.floorM2 > 0 }.count * 90)
        XCTAssertTrue(places.contains { $0.floors > 5 })
        XCTAssertTrue(places.filter { $0.floors > 5 }.allSatisfy { $0.area == .centre || $0.area == .riverside })
    }

    func testNoTwoNeighboursLookTheSame() throws {
        for country in try CountryBook.bundled().countries {
            let town = CityProfile(countryCode: country.code, city: try XCTUnwrap(country.startCity))
            let places = CityLayout.places(town)
            let map = CityNeighbourhood(countryCode: town.countryCode, cityID: town.cityID, places: places)
            let looks = map.looks()
            XCTAssertEqual(looks.count, places.count)
            let spots = map.plan.spots
            let sorted = places.sorted { (spots[$0.id]!.y, $0.id) < (spots[$1.id]!.y, $1.id) }
            for (i, place) in sorted.enumerated() {
                for other in sorted.dropFirst(i + 1) {
                    if spots[other.id]!.y - spots[place.id]!.y > 12 * CityPlan.cell { break }
                    if place.style == other.style && map.nextTo(place.id, other.id) { XCTAssertNotEqual(looks[place.id], looks[other.id], "\(country.code) \(place.id) \(other.id)") }
                }
            }
        }
    }

    func testServerAndAppGiveTheSameAnswerForEveryTradeAreaAndSize() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../supabase/tests/city_zones.sql").standardized
        let sql = try String(contentsOf: root, encoding: .utf8)
        var verdicts = 7, firmSums: [String: Int] = [:]
        let categories = tuning.categories.keys.sorted()
        for (country, id) in [("NO", "oslo"), ("NO", "small"), ("DE", "muc"), ("JP", "tyo"), ("UK", "lon")] {
            for area in CityArea.allCases {
                for category in categories {
                    for m2 in [40, 250, 650, 5000] {
                        let answer = CityZones.refusal(category, area: area, m2: m2, side: CityPlace.side(landM2: m2), country: country, city: id) ?? "ok"
                        verdicts = "\(answer)\n".utf8.reduce(verdicts) { ($0 * 131 + Int($1)) % 2_147_483_647 }
                    }
                }
            }
        }
        for (country, id) in [("NO", "oslo"), ("UK", "lon")] {
            let town = try city(country, id)
            firmSums[id] = CityOpening.firms(town).sorted { $0.placeID < $1.placeID }.reduce(7) { sum, firm in
                "\(firm.placeID):\(firm.trade)\n".utf8.reduce(sum) { ($0 * 131 + Int($1)) % 2_147_483_647 }
            }
        }
        XCTAssertTrue(sql.contains("pg_temp.verdicts(\(verdicts))"), "pg_temp.verdicts(\(verdicts))")
        for (id, sum) in firmSums { XCTAssertTrue(sql.contains("'\(id)', \(sum))"), "'\(id)', \(sum))") }
    }
}
