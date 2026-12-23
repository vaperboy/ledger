import XCTest
import GameCore
import Countries
import Finance
import Property
import PlayerMarket
@testable import Simulation

final class BuildRealDataTests: XCTestCase {
    private let districts = ["Centre", "Old Town", "Riverside", "Outskirts"]
    private let letToTown: [BuildingKind] = [.house, .apartments, .mansion, .shop, .office, .parking]

    func testSizesFollowTheAreaAndStayTheSameForTheSamePlot() throws {
        var e = try BuildTestSupport.engine()
        for kind in BuildingKind.allCases {
            let spec = PropertyTuning.bundled.spec(for: kind)
            let land = GroundSize.plot(country: "UK", city: "lon", district: "Centre", sizeM2: spec.plotSizeM2)
            XCTAssertEqual(land, GroundSize.plot(country: "UK", city: "lon", district: "Centre", sizeM2: spec.plotSizeM2))
            XCTAssertEqual(Double(land.width * land.depth), spec.plotSizeM2, accuracy: spec.plotSizeM2 * 0.02, "\(kind)")
            XCTAssertLessThanOrEqual(spec.footprintM2, spec.plotSizeM2, "\(kind)")
            if spec.capacity.unit == .squareMetres { XCTAssertEqual(spec.footprintM2, Double(spec.capacity.perFloor), "\(kind)") }
        }
        let ref = try e.buyPlot(cityID: BuildTestSupport.cityID(e), district: "Centre", intendedKind: .apartments).get()
        let read = try XCTUnwrap(e.buildPlot(ref.id))
        let plot = try XCTUnwrap(e.state.plot(ref))
        XCTAssertEqual(read.ground, GroundSize.plot(plot))
        let size = BuildingSize.make(plot, kind: .apartments, floors: 6)
        XCTAssertEqual(size.footprintM2, 360)
        XCTAssertEqual(size.floorAreaM2, 2160)
        XCTAssertEqual(size.heightM, 19.2, accuracy: 0.001)
        XCTAssertEqual(Double(size.ground.width * size.ground.depth), 360, accuracy: 18)
        XCTAssertLessThanOrEqual(size.ground.width, read.ground.width)
        XCTAssertLessThanOrEqual(size.ground.depth, read.ground.depth)
    }

    func testStagesFollowTheProjectsOwnWeeksAndProgress() {
        let stages = BuildStages.read(permitWeeksLeft: 4, hasPermit: true, progress: 0, weeks: 40, floors: 6, week: 10)
        XCTAssertEqual(stages.map(\.kind), BuildStageKind.allCases)
        XCTAssertEqual(stages[0].status, .now)
        XCTAssertEqual(stages[0].endWeek, 14)
        XCTAssertEqual(stages[1].startWeek, 14)
        XCTAssertEqual(stages[2].startWeek, 20)
        XCTAssertEqual(stages[5].endWeek, 54)
        let frame = BuildStages.read(permitWeeksLeft: 0, hasPermit: true, progress: 0.45, weeks: 40, floors: 6, week: 10)
        let now = frame.first { $0.status == .now }
        XCTAssertEqual(now?.kind, .frame)
        XCTAssertEqual(now?.floor, 4)
        XCTAssertEqual(now?.floors, 6)
        XCTAssertEqual(now?.endWeek, 18)
        XCTAssertEqual(frame.filter { $0.status == .done }.map(\.kind), [.permit, .groundWorks])
        XCTAssertEqual(BuildStages.current(permitWeeksLeft: 0, progress: 0.66, floors: 6), .windowsAndRoof)
        XCTAssertEqual(BuildStages.current(permitWeeksLeft: 0, progress: 0.9, floors: 6), .insideWork)
        XCTAssertEqual(BuildStages.current(permitWeeksLeft: 0, progress: 1, floors: 6), .handover)
        XCTAssertEqual(BuildStages.read(permitWeeksLeft: 0, hasPermit: false, progress: 0.2, weeks: 4, floors: 0, week: 1).map(\.kind), [.insideWork, .handover])
    }

    func testAProjectReadsStagesAndMaterialPrices() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let own = try e.buyPlot(cityID: city, district: "Centre", intendedKind: .house).get()
        let hired = try e.buyPlot(cityID: city, district: "Old Town", intendedKind: .house).get()
        let selfRun = try e.startBuild(plot: own, kind: .house, floors: 2, mode: .selfManaged).get()
        let contract = try e.signConstructionContract(plot: hired, kind: .house, floors: 1).get()
        var read = try XCTUnwrap(e.buildProject(selfRun))
        XCTAssertFalse(read.priceFixed)
        XCTAssertEqual(try XCTUnwrap(read.marketPriceChange), 0, accuracy: 1e-9)
        XCTAssertEqual(read.currentStage?.kind, .permit)
        XCTAssertEqual(read.floors, 2)
        e.update { s, _, _ in s.economy.inflationIndex *= 1.06 }
        read = try XCTUnwrap(e.buildProject(selfRun))
        XCTAssertEqual(try XCTUnwrap(read.marketPriceChange), 0.06, accuracy: 1e-9)
        let other = try XCTUnwrap(e.state.paymentContracts.first { $0.id == contract }?.projectID)
        let fixed = try XCTUnwrap(e.buildProject(other))
        XCTAssertTrue(fixed.priceFixed)
        XCTAssertNil(fixed.marketPriceChange)
    }

    private func best(_ e: GameEngine, city: String, kind: BuildingKind, code: String) -> [Double] {
        let spec = PropertyTuning.bundled.spec(for: kind)
        var out: [Double] = []
        for district in districts {
            for floors in Set([spec.floorsMin, (spec.floorsMin + spec.floorsMax) / 2, spec.floorsMax]) {
                for luxury in 1...3 {
                    let worth = e.buildWorth(cityID: city, district: district, kind: kind, floors: floors, luxury: luxury, countryCode: code)
                    out.append(worth?.paybackYears ?? 999)
                }
            }
        }
        return out
    }

    func testAWellChosenBuildingPaysBackInTwelveToTwentyFiveYearsAndABadOneDoesNot() throws {
        let base = try BuildTestSupport.engine()
        for country in base.data.countries.countries {
            let e = try GameEngine.newTestGame(countryCode: country.code, playerName: "T", seed: 7)
            let city = try XCTUnwrap(country.cities.filter { !$0.isExtra }.max { $0.rent < $1.rent })
            var bad = false
            for kind in letToTown {
                let years = best(e, city: city.id, kind: kind, code: country.code)
                let shortest = try XCTUnwrap(years.min())
                XCTAssertGreaterThanOrEqual(shortest, 10, "\(country.code) \(kind)")
                XCTAssertLessThanOrEqual(shortest, 22, "\(country.code) \(kind)")
                if years.contains(where: { $0 > 25 }) { bad = true }
            }
            XCTAssertTrue(bad, country.code)
        }
    }

    func testTheSixFloorLondonFlatsPayBackInTheCentre() throws {
        let e = try BuildTestSupport.engine()
        let centre = try XCTUnwrap(e.buildWorth(cityID: "lon", district: "Centre", kind: .apartments, floors: 6, luxury: 2))
        XCTAssertEqual(try XCTUnwrap(centre.paybackYears), 18, accuracy: 3)
        let outskirts = try XCTUnwrap(e.buildWorth(cityID: "lon", district: "Outskirts", kind: .apartments, floors: 6, luxury: 2))
        XCTAssertGreaterThan(try XCTUnwrap(outskirts.paybackYears), 25)
        XCTAssertEqual(centre.income, .townTenants)
        XCTAssertEqual(try XCTUnwrap(e.buildWorth(cityID: "lon", district: "Centre", kind: .warehouse, floors: 1)).income, .wholeBuilding)
    }

    func testWorthMatchesWhatTheFinishedBuildingEarns() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let ref = try e.buyPlot(cityID: city, district: "Centre", intendedKind: .house).get()
        let worth = try XCTUnwrap(e.buildWorth(plot: ref, kind: .house, floors: 1))
        let quote = try e.quoteConstructionContract(plot: ref, kind: .house, floors: 1).get()
        XCTAssertEqual(worth.buildPrice, quote.cashPrice, accuracy: 2)
        _ = try e.signConstructionContract(plot: ref, kind: .house, floors: 1).get()
        for _ in 0..<80 where !e.state.buildProjects.isEmpty { BuildTestSupport.week(&e) }
        let built = try XCTUnwrap(e.state.buildingsOwned().first)
        _ = try e.setTownRent(building: built.assetRef).get()
        BuildTestSupport.week(&e, count: 30)
        let read = try XCTUnwrap(e.buildBuilding(built.id))
        XCTAssertEqual(read.monthlyRent, worth.monthlyRent, accuracy: worth.monthlyRent * 0.08)
        XCTAssertEqual(read.weeklyUpkeep * 52 / 12, worth.monthlyUpkeep, accuracy: 1)
    }

    func testPremisesWithoutADistrictGetTheSameOneEveryTimeAndAreCounted() throws {
        var e = try BuildTestSupport.engine()
        e.update { s, _, _ in
            for id in 900_001...900_012 {
                try? s.holdings.add(HoldingRecord(ref: AssetRef(kind: .building, id: id), owner: s.playerOwner,
                                                  detail: ["val": .number(1000), BuildingDetail.squareMetres: .number(80)]))
            }
        }
        let map = e.propertyMap()
        XCTAssertEqual(map.items.filter { $0.ref.id > 900_000 }.count, 12)
        XCTAssertEqual(map.totalValue, map.items.reduce(0) { $0 + $1.value })
        let found = map.cities.flatMap(\.districts)
        XCTAssertTrue(found.allSatisfy { districts.contains($0.name) })
        XCTAssertGreaterThan(found.filter { $0.items.contains { $0.ref.id > 900_000 } }.count, 1)
        XCTAssertEqual(e.propertyMap(), map)
    }

    func testAnOldSaveWithoutTheNewFieldsLoadsAndKeepsItsTerms() throws {
        let tenancy = try JSONDecoder().decode(TownTenancy.self, from: Data(#"{"rentPerUnitMonthly":500,"occupancy":0.5}"#.utf8))
        XCTAssertNil(tenancy.marketTerms)
        var e = try BuildTestSupport.engine()
        let ref = BuildTestSupport.addBuilding(&e, kind: .apartments, floors: 3)
        e.update { s, _, _ in
            var building = s.building(ref)!
            building.use = .rentedToTown(tenancy)
            s.writeBuilding(building, value: s.buildingValue(ref))
        }
        let rules = BuildTestSupport.rules(e)
        let old = try XCTUnwrap(e.state.building(ref))
        XCTAssertGreaterThanOrEqual(rules.tenancyRentLevel(of: old, data: e.data), rules.cityRent(country: old.plot.country, city: old.plot.city, data: e.data))
        _ = try e.setTownRent(building: ref, rentPerUnit: 600).get()
        guard case .rentedToTown(let updated) = try XCTUnwrap(e.state.building(ref)).use else { return XCTFail() }
        XCTAssertEqual(updated.marketTerms, TownTenancy.currentTerms)

        let record = try JSONDecoder().decode(BuildProjectRecord.self, from: JSONEncoder().encode(
            BuildProjectRecord(project: ConstructionProject(id: 1, owner: e.state.playerOwner, plot: old.plot, kind: .house, scope: .newBuilding(floors: 1), luxury: 1, mode: .selfManaged), crewIDs: [])))
        XCTAssertNil(record.quotedPriceIndex)
    }

    func testALetPlotShowsNextToTheOtherLettings() throws {
        var e = try BuildTestSupport.engine()
        let plot = try e.buyPlot(cityID: BuildTestSupport.cityID(e), district: "Centre", intendedKind: .house).get()
        let fair = try XCTUnwrap(e.plotUses(plot).first { $0.use == .parking }).fairRent
        try e.letPlot(plot, use: .parking, monthlyRent: fair * 0.8).get()
        XCTAssertEqual(e.myPlaceListings().map(\.title), ["Plot in Centre"])
        for _ in 0..<(70 * 7) where e.state.leases.isEmpty { e.nextDay() }
        XCTAssertEqual(e.marketLeases().map(\.title), ["Plot in Centre"])
    }
}
