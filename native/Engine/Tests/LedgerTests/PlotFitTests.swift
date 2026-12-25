import XCTest
import GameCore
import Countries
import Property
import Simulation

final class PlotFitTests: XCTestCase {
    private func emptyPlot(_ area: CityArea? = nil) throws -> (GameEngine, AssetRef, CityPlace, String, String) {
        var e = try BuildTestSupport.engine()
        e.update { s, _, _ in s.cash = 2_000_000_000 }
        let city = BuildTestSupport.cityID(e)
        let map = try XCTUnwrap(e.cityMap(cityID: city))
        let found = try XCTUnwrap(map.places.first {
            $0.status == .free && $0.place.isLandOnly && $0.place.role == .plot && !$0.place.starter && $0.place.landM2 < 600
                && (area == nil || $0.place.area == area)
                && PlotFit.refusal(.apartments, at: $0.place, country: map.countryCode, city: city) == nil
        })
        let ref = try XCTUnwrap(e.adoptCityDeed(CityDeed(placeID: found.place.id, countryCode: map.countryCode, cityID: city, tenure: .own, price: found.price)))
        return (e, ref, found.place, map.countryCode, city)
    }

    func testBuildOnItAndCollectMoneyAllowTheSameKindsOnOnePlot() throws {
        let (e, ref, place, country, city) = try emptyPlot()
        XCTAssertEqual(ref.kind, .plot)
        let kinds = e.buildKinds(forPlot: ref)
        for kind in BuildingKind.allCases {
            let build = try XCTUnwrap(kinds.first { $0.kind == kind })
            let collect = PlotFit.refusal(kind, at: place, country: country, city: city)
            XCTAssertEqual(build.fitsPlot && build.allowedOnPlot && build.zoneRefusal == nil, collect == nil, "\(kind)")
            XCTAssertEqual(build.zoneRefusal, collect, "\(kind)")
        }
    }

    func testAnAllowedBuildingLargerThanThePlotIsBuiltSmaller() throws {
        var (e, ref, _, _, _) = try emptyPlot()
        let needed = PropertyTuning.bundled.spec(for: .apartments).plotSizeM2
        let size = try XCTUnwrap(e.state.plot(ref)).sizeM2
        XCTAssertLessThan(size, needed)
        let floors = try XCTUnwrap(e.buildKinds(forPlot: ref).first { $0.kind == .apartments }).floorsMin
        var large = try XCTUnwrap(e.state.plot(ref))
        large.sizeM2 = needed
        let full = Building(id: 1, owner: e.state.playerOwner, kind: .apartments, plot: large, floors: floors, buildCost: 0)
        var small = try XCTUnwrap(e.state.plot(ref))
        small.compact = true
        let shrunk = Building(id: 2, owner: e.state.playerOwner, kind: .apartments, plot: small, floors: floors, buildCost: 0)
        XCTAssertLessThan(shrunk.capacity(), full.capacity())
        XCTAssertGreaterThan(shrunk.capacity(), 0)
        let whole = ConstructionPlanner.plan(kind: .apartments, scope: .newBuilding(floors: floors), luxury: 1, country: "NO")
        let part = ConstructionPlanner.plan(kind: .apartments, scope: .newBuilding(floors: floors), luxury: 1, country: "NO", share: small.share(.apartments))
        XCTAssertLessThan(part.buildCost, whole.buildCost)
        XCTAssertNoThrow(try e.startBuild(plot: ref, kind: .apartments, floors: floors, mode: .projectManager).get())
    }

    func testAKindTheTownForbidsIsRefusedWithTheSameWords() throws {
        var (e, ref, place, country, city) = try emptyPlot(.suburbs)
        let why = try XCTUnwrap(PlotFit.refusal(.casino, at: place, country: country, city: city))
        XCTAssertEqual(e.startBuild(plot: ref, kind: .casino, floors: 1, mode: .projectManager).failure, .zone(why))
    }

    func testAPlotSavedBeforeThisKeepsItsFullSizeBuilding() throws {
        let plot = Plot(id: 1, country: "NO", city: "oslo", district: "Centre", sizeM2: 100, price: 1)
        XCTAssertNil(plot.compact)
        XCTAssertEqual(plot.share(.apartments), 1)
    }

    func testPayingForTheBuildingAllAtOnceCostsThePriceAndOwesNothing() throws {
        var (e, ref, _, _, _) = try emptyPlot()
        let floors = try XCTUnwrap(e.buildKinds(forPlot: ref).first { $0.kind == .apartments }).floorsMin
        let spread = try e.quoteConstructionContract(plot: ref, kind: .apartments, floors: floors).get()
        let once = try e.quoteConstructionContract(plot: ref, kind: .apartments, floors: floors, atOnce: true).get()
        XCTAssertEqual(once.contractPrice, once.cashPrice)
        XCTAssertEqual(once.deposit, once.cashPrice)
        XCTAssertLessThan(once.contractPrice, spread.contractPrice)
        let before = e.state.cash
        let id = try e.signConstructionContract(plot: ref, kind: .apartments, floors: floors, atOnce: true).get()
        XCTAssertEqual(before - e.state.cash, once.cashPrice, accuracy: 1)
        XCTAssertEqual(e.state.paymentContract(id)?.remaining, 0)
        XCTAssertEqual(e.state.paymentContract(id)?.isOpen, false)
    }
}
