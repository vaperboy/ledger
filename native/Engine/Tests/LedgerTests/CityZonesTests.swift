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
        XCTAssertEqual(e.buyPlot(cityID: city, district: "Centre", intendedKind: .house).failure.map(\.message)?.hasPrefix("Houses: not allowed in"), true)
        let home = try e.buyPlot(cityID: city, district: "Centre", intendedKind: .apartments).get()
        XCTAssertEqual(e.startBuild(plot: home, kind: .apartments, floors: 1, mode: .selfManaged).failure?.message.hasPrefix("Homes start on floor 2"), true)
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

    static func corners(_ spot: CityPlanSpot) -> [(x: Double, y: Double)] {
        let half = Double(spot.side * CityPlan.cell) / 2
        let turn = Double(spot.turn) * Double.pi / 180
        let x = Double(spot.x) + half, y = Double(spot.y) + half
        let along: Double = cos(turn) * half, aside: Double = sin(turn) * half
        var found: [(x: Double, y: Double)] = []
        for (dx, dy) in [(-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)] {
            found.append((x: x + dx * along - dy * aside, y: y + dx * aside + dy * along))
        }
        return found
    }

    static func overlap(_ a: CityPlanSpot, _ b: CityPlanSpot) -> Bool {
        let first = corners(a), second = corners(b)
        for turn in [a.turn, a.turn + 90, b.turn, b.turn + 90] {
            let angle = Double(turn) * Double.pi / 180
            let left = first.map { $0.x * cos(angle) + $0.y * sin(angle) }, right = second.map { $0.x * cos(angle) + $0.y * sin(angle) }
            if left.max()! <= right.min()! + 320 || right.max()! <= left.min()! + 320 { return false }
        }
        return true
    }

    static func holds(_ outline: [CityStreetPoint], _ x: Int, _ y: Int) -> Bool {
        var inside = false
        for (i, a) in outline.enumerated() {
            let b = outline[(i + 1) % outline.count]
            if (a.y > y) != (b.y > y) && Double(x) < Double(b.x - a.x) * Double(y - a.y) / Double(b.y - a.y) + Double(a.x) { inside.toggle() }
        }
        return inside
    }

    private func made(_ code: String, _ id: String) throws -> (CityPlan, [CityPlace]) {
        let places = CityLayout.places(try city(code, id))
        return (CityNeighbourhood(countryCode: code, cityID: id, places: places).plan, places)
    }

    private func hullShare(_ points: [(x: Int, y: Int)]) -> Int {
        func turn(_ o: (x: Int, y: Int), _ a: (x: Int, y: Int), _ b: (x: Int, y: Int)) -> Int { (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
        let sorted = points.sorted { ($0.x, $0.y) < ($1.x, $1.y) }
        func half(_ list: [(x: Int, y: Int)]) -> [(x: Int, y: Int)] {
            var out: [(x: Int, y: Int)] = []
            for point in list {
                while out.count > 1 && turn(out[out.count - 2], out[out.count - 1], point) <= 0 { out.removeLast() }
                out.append(point)
            }
            return Array(out.dropLast())
        }
        let hull = half(sorted) + half(sorted.reversed())
        var twice = 0
        for (i, a) in hull.enumerated() {
            let b = hull[(i + 1) % hull.count]
            twice += a.x * b.y - b.x * a.y
        }
        let width = sorted.last!.x - sorted.first!.x, depth = points.map(\.y).max()! - points.map(\.y).min()!
        return abs(twice) * 50 / max(width * depth, 1)
    }

    func testEveryTownHasAnIrregularOutlineAndUnevenZonesAndARoadHierarchy() throws {
        var seen: Set<[Int]> = []
        for (code, id, type) in [("NO", "oslo", CityPlanType.bay), ("LT", "vln", .ringRadial), ("UK", "lon", .river), ("US", "nyc", .river), ("US", "phx", .grid), ("CH", "brn", .valley), ("NL", "ams", .canal), ("SE", "sthlm", .islands), ("CH", "zrh", .lake), ("UK", "bir", .villages)] {
            let (plan, places) = try made(code, id)
            XCTAssertEqual(plan.type, type, id)
            XCTAssertEqual(plan.spots.count, places.count, id)
            let points = plan.spots.values.map { (x: $0.x / CityPlan.cell, y: $0.y / CityPlan.cell) }
            XCTAssertLessThan(hullShare(points), 82, id)
            for area in CityArea.allCases {
                let mine = places.filter { $0.area == area }.map { plan.spots[$0.id]! }
                let width = (mine.map(\.x).max()! - mine.map(\.x).min()!) * 100 / plan.bounds.width
                let depth = (mine.map(\.y).max()! - mine.map(\.y).min()!) * 100 / plan.bounds.depth
                XCTAssertFalse(width > 75 && depth < 18 || depth > 75 && width < 18, "\(id) \(area) \(width) \(depth)")
            }
            XCTAssertGreaterThan(Set(plan.neighbourhoods.map(\.radius)).count, 5, id)
            XCTAssertTrue(plan.junctions.allSatisfy { $0.levels.count < 2 || $0.levels[1] - $0.levels[0] <= 1 }, id)
            XCTAssertTrue(Set(plan.edges.map(\.level)).isSuperset(of: [2, 3, 4]), id)
            var cells = [Int](repeating: 0, count: 36)
            for spot in plan.spots.values { cells[min(5, spot.y * 6 / plan.bounds.depth) * 6 + min(5, spot.x * 6 / plan.bounds.width)] += 1 }
            XCTAssertTrue(seen.insert(cells).inserted, id)
        }
    }

    func testTownsAreBuiltClosedAlongTheirStreets() throws {
        for (code, id) in [("NO", "oslo"), ("NO", "small"), ("US", "nyc"), ("LT", "vln")] {
            let (plan, places) = try made(code, id)
            let list = plan.spots.sorted { ($0.value.y, $0.key) < ($1.value.y, $1.key) }
            for (i, a) in list.enumerated() {
                for b in list.dropFirst(i + 1) {
                    if b.value.y - a.value.y > 12 * CityPlan.cell { break }
                    XCTAssertFalse(Self.overlap(a.value, b.value), "\(id) \(a.key) \(b.key)")
                }
            }
            var buckets: [Int: [CityStreetPoint]] = [:]
            for edge in plan.edges {
                for step in 0...4 {
                    let point = CityStreetPoint(x: edge.from.x + (edge.to.x - edge.from.x) * step / 4, y: edge.from.y + (edge.to.y - edge.from.y) * step / 4)
                    buckets[point.y / 5000, default: []].append(point)
                }
            }
            var close = 0
            for spot in plan.spots.values {
                let x = spot.x + spot.side * CityPlan.cell / 2, y = spot.y + spot.side * CityPlan.cell / 2
                let reach = (spot.side + 9) * CityPlan.cell / 2
                if (y / 5000 - 2...y / 5000 + 2).contains(where: { (buckets[$0] ?? []).contains { abs($0.x - x) <= reach && abs($0.y - y) <= reach } }) { close += 1 }
            }
            XCTAssertGreaterThan(close * 100, places.count * 95, id)
            let water = plan.grounds.filter { $0.kind == .water }, land = plan.grounds.filter { $0.kind == .island }
            XCTAssertTrue(plan.grounds.contains { $0.kind == .square }, id)
            var dry = 0, packed = 0
            for spot in plan.spots.values {
                let x = spot.x + spot.side * CityPlan.cell / 2, y = spot.y + spot.side * CityPlan.cell / 2
                if !water.contains(where: { Self.holds($0.outline, x, y) }) || land.contains(where: { Self.holds($0.outline, x, y) }) { dry += 1 }
            }
            XCTAssertEqual(dry, places.count, id)
            for (i, a) in list.enumerated() {
                let near = list[max(0, i - 80)..<min(list.count, i + 80)].contains { b in
                    b.key != a.key && max(0, abs(a.value.x - b.value.x) - max(a.value.side, b.value.side) * CityPlan.cell) + max(0, abs(a.value.y - b.value.y) - max(a.value.side, b.value.side) * CityPlan.cell) <= 2 * CityPlan.cell
                }
                if near { packed += 1 }
            }
            XCTAssertGreaterThan(packed * 100, places.count * 85, id)
        }
    }

    func testGrowthDoesNotMoveWhatStandsAlready() throws {
        let town = try city("NO", "small")
        let first = CityLayout.places(town)
        let more = CityLayout.places(town, openBlocks: Dictionary(uniqueKeysWithValues: CityArea.allCases.map { ($0, CityLayout.borderBlocks(town, $0)) }))
        XCTAssertGreaterThan(more.count, first.count)
        let before = CityNeighbourhood(countryCode: "NO", cityID: "small", places: first).plan
        let after = CityNeighbourhood(countryCode: "NO", cityID: "small", places: more).plan
        let anchor = first[0].id
        let dx = after.spots[anchor]!.x - before.spots[anchor]!.x, dy = after.spots[anchor]!.y - before.spots[anchor]!.y
        for place in first {
            let was = before.spots[place.id]!, now = after.spots[place.id]!
            XCTAssertLessThanOrEqual(abs(now.x - was.x - dx) + abs(now.y - was.y - dy), 2, place.id)
        }
    }

    func testTheLandFollowsTheCountryAndTallBuildingsStandInTheCentre() throws {
        let norway = CityNeighbourhood(countryCode: "NO", cityID: "oslo", places: CityLayout.places(try city("NO", "oslo"))).plan
        let netherlands = tuning.geography["NL"]
        XCTAssertEqual(netherlands?.hills, 0)
        XCTAssertTrue(norway.grounds.contains { $0.kind == .hill } && norway.grounds.contains { $0.kind == .forest })
        for country in try CountryBook.bundled().countries { XCTAssertNotNil(tuning.geography[country.code], country.code) }
        for (code, id, centre, low) in [("NO", "oslo", 2...7, 4), ("LT", "vln", 2...9, 5), ("UK", "lon", 2...6, 4), ("US", "nyc", 2...11, 8), ("FR", "par", 5...7, 7)] {
            let places = CityLayout.places(try city(code, id)).filter { $0.floorM2 > 0 }
            let middle = places.filter { $0.area == .centre }
            XCTAssertTrue(middle.allSatisfy { centre.contains($0.floors) }, code)
            XCTAssertGreaterThan(middle.filter { $0.floors <= low }.count * 100, middle.count * 60, code)
            let mix = try XCTUnwrap(tuning.floorMix[code])
            XCTAssertEqual(Set(mix[0]).count, Set(mix[0]).max()! - Set(mix[0]).min()! + 1 - (code == "LT" ? 1 : 0), code)
            XCTAssertTrue(places.filter { $0.area == .suburbs }.allSatisfy { $0.floors <= mix[4].max()! }, code)
        }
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
