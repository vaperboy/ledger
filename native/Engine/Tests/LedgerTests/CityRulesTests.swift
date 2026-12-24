import XCTest
import GameCore
import Countries
import Property
import Simulation

final class CityRulesTests: XCTestCase {
    private let tuning = CityTuning.bundled
    private let property = PropertyTuning.bundled

    private func profile(_ country: String) throws -> CityProfile {
        let engine = try GameEngine.newGame(countryCode: country, playerName: "Tester", seed: 7)
        return try XCTUnwrap(engine.cityProfile(cityID: engine.state.player.cityID, countryCode: country))
    }

    func testEveryCountryWithStreetsHasRoadRulesAndFloorCaps() {
        for code in tuning.streets.keys {
            XCTAssertNotNil(tuning.road(country: code), code)
            for area in CityArea.allCases { XCTAssertGreaterThan(tuning.floorCap(country: code, area: area) ?? 0, 0, code) }
        }
    }

    func testNoLaidOutPlaceIsTallerThanItsCountryAllows() throws {
        for code in ["NO", "LT", "US", "UK"] {
            let city = try profile(code)
            for place in CityLayout.places(city) {
                XCTAssertLessThanOrEqual(place.floors, tuning.floorCap(country: code, area: place.area)!, place.id)
            }
        }
    }

    func testEveryFloorCountUpToTheLimitCanBeBuilt() {
        let office = property.spec(for: .office)
        XCTAssertEqual(office.floorRange(caps: 7, nil), office.floorsMin...7)
        XCTAssertEqual(office.floorRange(caps: 40, 16), office.floorsMin...16)
        XCTAssertEqual(office.floorRange(caps: 104, nil), office.floorsMin...office.floorsMax)
        XCTAssertEqual(office.floorRange(caps: 1), office.floorsMin...office.floorsMin)
    }

    func testTimberStylesEndLowerThanGlassTowers() throws {
        XCTAssertEqual(tuning.style("wooden", country: "NO")?.floorsMax, 5)
        XCTAssertEqual(tuning.style("hanok", country: "KR")?.floorsMax, 2)
        XCTAssertEqual(tuning.style("brick", country: "NO")?.floorsMax, 8)
        XCTAssertEqual(tuning.style("nordic", country: "NO")?.floorsMax, 16)
        XCTAssertNil(tuning.style("glasstower", country: "US")?.floorsMax)
        var (e, plot) = try engineWithPlot()
        e.setBuildStyle(plot: plot, style: "wooden")
        let open = try XCTUnwrap(e.buildKinds(forPlot: plot).first { $0.kind == .office })
        XCTAssertLessThanOrEqual(open.floorsMax, 5)
        for code in tuning.streets.keys where code == "NO" || code == "LT" {
            let city = try profile(code)
            for place in CityLayout.places(city) where place.floorM2 > 0 {
                XCTAssertLessThanOrEqual(place.floors, max(tuning.style(place.style, country: code)?.floorsMax ?? Int.max, 1), place.id)
            }
        }
    }

    func testEachAddedFloorCostsAtLeastAsMuchAsTheOneBefore() {
        for kind in BuildingKind.allCases {
            let spec = property.spec(for: kind)
            let oneUnit = GoodID.buildingMaterials.reduce(property.crewWeeklyWage * Double(spec.crewSize)) { $0 + property.materialPrice($1) }
            var total = 0.0, height = 0.0, lastStep = 0.0, lastHeightStep = 0.0
            for floors in 1...40 {
                let plan = ConstructionPlanner.plan(kind: kind, scope: .newBuilding(floors: floors), luxury: 1, country: "NO", tuning: property)
                let step = plan.buildCost - total
                let heightStep = (plan.heightCost ?? 0) - height
                if floors > 3 {
                    XCTAssertGreaterThanOrEqual(heightStep, lastHeightStep - 1, "\(kind) \(floors)")
                    XCTAssertGreaterThanOrEqual(step, lastStep - oneUnit, "\(kind) \(floors)")
                }
                (total, height, lastStep, lastHeightStep) = (plan.buildCost, plan.heightCost ?? 0, step, heightStep)
            }
            XCTAssertGreaterThan(height, 0, "\(kind)")
        }
    }

    func testPermitsAreShort() {
        let expected: [BuildingKind: Int] = [.house: 1, .restaurant: 1, .shop: 1, .farm: 1, .warehouse: 2, .parking: 2, .apartments: 2, .mansion: 2,
                                             .office: 3, .factory: 3, .hotel: 3, .dataCentre: 3, .casino: 6]
        for (kind, weeks) in expected { XCTAssertEqual(property.spec(for: kind).permit.baseWeeks, weeks, "\(kind)") }
        for value in property.permits.countryMultiplier.values { XCTAssertTrue((0.5...1.5).contains(value)) }
        for kind in BuildingKind.allCases {
            XCTAssertGreaterThanOrEqual(ConstructionPlanner.permitWeeks(rule: property.spec(for: kind).permit, country: "AE", tuning: property), 1)
        }
    }

    func testRunningPermitsAreShortenedAndNeverMadeLonger() throws {
        var (e, plot) = try engineWithPlot()
        _ = try e.startBuild(plot: plot, kind: .office, floors: 2, luxury: 1, mode: .projectManager).get()
        var state = e.state
        state.buildProjects[0].project.permitWeeksLeft = 20
        state.buildProjects[0].project.plan.permitWeeks = 28
        state.shortenRunningPermits()
        let weeks = ConstructionPlanner.permitWeeks(rule: property.spec(for: .office).permit, country: state.buildProjects[0].project.plot.country, tuning: property)
        XCTAssertEqual(state.buildProjects[0].project.permitWeeksLeft, weeks)
        XCTAssertEqual(state.buildProjects[0].project.plan.permitWeeks, weeks)
        state.buildProjects[0].project.permitWeeksLeft = 1
        state.shortenRunningPermits()
        XCTAssertEqual(state.buildProjects[0].project.permitWeeksLeft, 1)
    }

    private func engineWithPlot() throws -> (GameEngine, AssetRef) {
        var e = try GameEngine.newGame(countryCode: "NO", playerName: "Tester", seed: 7)
        e.update { s, _, _ in s.cash = 500_000_000 }
        let city = e.state.player.cityID
        let ref = try e.buyPlot(cityID: city, district: "Centre", intendedKind: .office).get()
        return (e, ref)
    }

    func testCityLandCostsTheSameAsAPlotOfItsUse() throws {
        for code in ["NO", "UK", "US"] {
            let city = try profile(code)
            var kinds: Set<BuildingKind> = []
            for area in CityArea.allCases {
                let rules = tuning.area(area)
                XCTAssertEqual(Double(rules.landMille) / 1000, property.spec(for: rules.landKind).landPriceFactor, accuracy: 0.0005)
                for place in CityLayout.places(city, area, blocks: 0..<CityLayout.initialBlocks(city, area)) where place.kind == .emptyPlot {
                    kinds.insert(rules.landKind)
                    let own = PlotPricing.pricePerM2(cityPriceLevel: Double(city.rentMille) / 1000, districtIndex: Double(rules.pricePercent) / 100,
                                                     landPriceFactor: property.spec(for: rules.landKind).landPriceFactor, tuning: property) * Double(place.landM2)
                    XCTAssertEqual(Double(place.basePrice), max(1000, own), accuracy: 1001, place.id)
                }
            }
            XCTAssertTrue(kinds.isSuperset(of: [.house, .warehouse, .farm]), "\(code) \(kinds)")
        }
    }

    private func plan(_ code: String) throws -> (CityPlan, [CityPlace]) {
        let city = try profile(code)
        let places = CityLayout.places(city)
        let made = CityPlan(countryCode: city.countryCode, cityID: city.cityID,
                            places: places.map { (id: $0.id, area: $0.area, block: $0.block, lot: $0.lot, landM2: $0.landM2) })
        return (made, places)
    }

    func testPlotSidesFollowLandSize() throws {
        XCTAssertEqual(CityPlace.side(landM2: 80), 1)
        XCTAssertEqual(CityPlace.side(landM2: 600), 2)
        XCTAssertEqual(CityPlace.side(landM2: 1500), 3)
        XCTAssertEqual(CityPlace.side(landM2: 2600), 4)
        XCTAssertEqual(CityPlace.side(landM2: 3600), 5)
        XCTAssertEqual(CityPlace.side(landM2: 14_400), 10)
        XCTAssertEqual(CityPlace.side(landM2: 500_000), 10)
        let places = try plan("NO").1
        XCTAssertTrue(places.filter { $0.area == .centre }.filter { $0.side <= 2 }.count * 10 >= places.filter { $0.area == .centre }.count * 8)
        XCTAssertGreaterThanOrEqual(places.map(\.side).max() ?? 0, 5)
    }

    func testEveryPlaceHasItsOwnGroundAndTheSamePlanEveryTime() throws {
        for code in ["NO", "LT"] {
            let (made, places) = try plan(code)
            XCTAssertEqual(made.spots.count, places.count)
            XCTAssertEqual(made.spots, try plan(code).0.spots)
            var taken: [Int: [CityPlanSpot]] = [:]
            for place in places {
                let spot = try XCTUnwrap(made.spots[place.id])
                XCTAssertEqual(spot.side, place.side)
                let near = (spot.y / 12_000 - 1...spot.y / 12_000 + 1).flatMap { taken[$0] ?? [] }
                for other in near {
                    let apart = spot.x + spot.side * 1000 <= other.x || other.x + other.side * 1000 <= spot.x
                        || spot.y + spot.side * 1000 <= other.y || other.y + other.side * 1000 <= spot.y
                    XCTAssertTrue(apart, "\(place.id) \(spot) \(other)")
                }
                taken[spot.y / 12_000, default: []].append(spot)
            }
        }
    }

    func testNorwayAndLithuaniaStreetsBendAndTheirJunctionsDiffer() throws {
        func shares(_ code: String) throws -> (roundabouts: Int, lights: Int, bent: Int) {
            let made = try plan(code).0
            let all = max(made.junctions.count, 1)
            return (made.junctions.filter { $0.kind == .roundabout }.count * 100 / all, made.junctions.filter { $0.kind == .lights }.count * 100 / all,
                    made.edges.filter { $0.from.x != $0.to.x && $0.from.y != $0.to.y }.count)
        }
        let norway = try shares("NO"), lithuania = try shares("LT")
        XCTAssertGreaterThan(norway.roundabouts, lithuania.roundabouts)
        XCTAssertGreaterThan(lithuania.lights, norway.lights)
        XCTAssertGreaterThan(norway.bent, 20)
        XCTAssertGreaterThan(lithuania.bent, 20)
    }

    private func samples(_ edge: CityStreetEdge) -> [(x: Double, y: Double)] {
        let from = (x: Double(edge.from.x), y: Double(edge.from.y)), to = (x: Double(edge.to.x), y: Double(edge.to.y))
        let control = (x: 2 * Double(edge.bend.x) - (from.x + to.x) / 2, y: 2 * Double(edge.bend.y) - (from.y + to.y) / 2)
        let length = abs(to.x - from.x) + abs(to.y - from.y)
        let steps = max(2, Int(length / 200))
        return (0...steps).map { step in
            let t = Double(step) / Double(steps), u = 1 - t
            return (u * u * from.x + 2 * u * t * control.x + t * t * to.x, u * u * from.y + 2 * u * t * control.y + t * t * to.y)
        }
    }

    private func streets(_ made: CityPlan) -> [Int: [(x: Double, y: Double)]] {
        var found: [Int: [(x: Double, y: Double)]] = [:]
        for point in made.edges.flatMap(samples) { found[Int(point.y) / 4000, default: []].append(point) }
        return found
    }

    func testEveryPlotReachesAStreetAndNoStreetRunsThroughAPlot() throws {
        for code in ["NO", "LT", "US", "UK", "FR", "KR"] {
            let (made, places) = try plan(code)
            let near = streets(made)
            for place in places {
                let spot = try XCTUnwrap(made.spots[place.id])
                let left = Double(spot.x), top = Double(spot.y), size = Double(spot.side * 1000)
                var closest = Double.greatestFiniteMagnitude
                var through = false
                for band in (spot.y / 4000 - 1)...((spot.y + spot.side * 1000) / 4000 + 1) {
                    for point in near[band] ?? [] {
                        let dx = max(left - point.x, 0, point.x - left - size), dy = max(top - point.y, 0, point.y - top - size)
                        closest = min(closest, (dx * dx + dy * dy).squareRoot())
                        if point.x > left + 150 && point.x < left + size - 150 && point.y > top + 150 && point.y < top + size - 150 { through = true }
                    }
                }
                XCTAssertLessThan(closest, 1200, "\(code) \(place.id) \(spot)")
                XCTAssertFalse(through, "\(code) \(place.id) \(spot)")
            }
        }
    }

    func testEveryCountryPlanKeepsPlotsApart() throws {
        for code in tuning.streets.keys.sorted() {
            let (made, places) = try plan(code)
            XCTAssertEqual(made.spots.count, places.count, code)
            let spots = places.compactMap { made.spots[$0.id] }.sorted { $0.y < $1.y }
            for (index, spot) in spots.enumerated() {
                XCTAssertGreaterThanOrEqual(min(spot.x, spot.y), 0, code)
                XCTAssertLessThanOrEqual(spot.x + spot.side * 1000, made.bounds.width, code)
                XCTAssertLessThanOrEqual(spot.y + spot.side * 1000, made.bounds.depth, code)
                for other in spots[(index + 1)...] {
                    if other.y >= spot.y + spot.side * 1000 { break }
                    XCTAssertTrue(spot.x + spot.side * 1000 <= other.x || other.x + other.side * 1000 <= spot.x, "\(code) \(spot) \(other)")
                }
            }
        }
    }

    func testAmericanCentreStreetsFormASquareGridAndNorwegianOnesDoNot() throws {
        func straightShare(_ code: String) throws -> Int {
            let made = try plan(code).0
            let centre = try XCTUnwrap(made.districts[.centre])
            let inside = made.edges.filter { $0.from.x > centre.x && $0.from.x < centre.x + centre.width && $0.from.y > centre.y && $0.from.y < centre.y + centre.depth }
            XCTAssertGreaterThan(inside.count, 4, code)
            let square = inside.filter { ($0.from.x == $0.to.x && $0.bend.x == $0.from.x) || ($0.from.y == $0.to.y && $0.bend.y == $0.from.y) }
            return square.count * 100 / inside.count
        }
        XCTAssertEqual(try straightShare("US"), 100)
        XCTAssertLessThan(try straightShare("NO"), 10)
        XCTAssertLessThan(try straightShare("LT"), 10)
    }

    func testTheRiversideOfLithuaniaRunsInRings() throws {
        let made = try plan("LT").0
        XCTAssertTrue(made.edges.contains { $0.pattern == .radial })
    }

    func testAPlotTooSmallForABuildingRefusesIt() throws {
        var (e, plot) = try engineWithPlot()
        let size = try XCTUnwrap(e.state.plot(plot)).sizeM2
        let large = try XCTUnwrap(e.buildKinds(forPlot: plot).first { $0.plotSizeM2 > size })
        XCTAssertFalse(large.fitsPlot)
        XCTAssertEqual(e.startBuild(plot: plot, kind: large.kind, floors: large.floorsMin, mode: .selfManaged).failure, .plotTooSmall)
    }
}
