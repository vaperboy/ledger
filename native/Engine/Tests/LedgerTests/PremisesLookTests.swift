import XCTest
import GameCore
import Countries
import Finance
import Property
@testable import Businesses
@testable import Simulation

final class PremisesLookTests: XCTestCase {
    private func game() throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 7)
        e.update { s, _, _ in Ledger.move(&s, 900_000_000, why: "Test funds") }
        return e
    }

    private func cafe(_ e: inout GameEngine, buy: Bool = false) throws -> Int {
        guard case .success(let out) = e.startCompanyChoosingPremises(tradeID: "cafe", cityID: e.state.player.cityID, size: 1, name: nil, pick: .init(listingIndex: 2, buy: buy)) else { throw SetupFailure("not started") }
        return out.companyID
    }

    private func choice(_ e: GameEngine, _ company: Int, _ item: String) throws -> PremisesLookChoice {
        try XCTUnwrap(e.premisesLookRead(companyID: company)?.choices.first { $0.id == item })
    }

    private func pass(_ e: inout GameEngine, weeks: Int) {
        e.update { s, _, _ in s.week += weeks }
    }

    func testBuyingTakesThePriceOnceAndSwitchingBackIsFree() throws {
        var e = try game()
        let id = try cafe(&e)
        let price = try choice(e, id, "wall.plaster.1").price
        XCTAssertGreaterThan(price, 0)
        let cash = e.state.cash
        XCTAssertEqual(e.usePremisesLook(companyID: id, itemID: "wall.plaster.1"), .applied)
        XCTAssertEqual(e.state.cash, cash - price.rounded(), accuracy: 1)
        XCTAssertEqual(e.usePremisesLook(companyID: id, itemID: "wall.plaster.3"), .applied)
        let after = e.state.cash
        XCTAssertEqual(e.usePremisesLook(companyID: id, itemID: "wall.plaster.1"), .applied)
        XCTAssertEqual(e.state.cash, after)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testWhatIsSpentOnABuildingIsRemembered() throws {
        var e = try game()
        let id = try cafe(&e)
        let building = try XCTUnwrap(e.premisesLookRead(companyID: id)?.building)
        let before = e.state.buildingSpend(building)
        let price = try choice(e, id, "wall.plaster.1").price
        XCTAssertEqual(e.usePremisesLook(companyID: id, itemID: "wall.plaster.1"), .applied)
        XCTAssertEqual(e.state.buildingSpend(building), before + price, accuracy: 1)
        XCTAssertEqual(e.usePremisesLook(companyID: id, itemID: "wall.plaster.3"), .applied)
        let both = e.state.buildingSpend(building)
        XCTAssertEqual(e.usePremisesLook(companyID: id, itemID: "wall.plaster.1"), .applied)
        XCTAssertEqual(e.state.buildingSpend(building), both, accuracy: 0.01)
    }

    func testABuildingBoughtStartsFromItsPrice() throws {
        var e = try game()
        let id = try cafe(&e, buy: true)
        let building = try XCTUnwrap(e.premisesLookRead(companyID: id)?.building)
        XCTAssertEqual(e.state.buildingSpend(building), e.state.building(building)?.buildCost ?? 0, accuracy: 0.01)
    }

    func testNoCashNoLook() throws {
        var e = try game()
        let id = try cafe(&e)
        e.update { s, _, _ in Ledger.move(&s, -s.cash, why: "Test funds") }
        XCTAssertTrue(e.usePremisesLook(companyID: id, itemID: "roof.green").isRefused)
        XCTAssertNil(e.premisesLookRead(companyID: id)?.look.chosen["roof"])
    }

    func testAStyleOnlyFitsItsCountries() throws {
        var e = try game()
        let id = try cafe(&e)
        XCTAssertNil(e.premisesLookRead(companyID: id)?.choices.first { $0.id == "style.eastern" })
        XCTAssertTrue(e.usePremisesLook(companyID: id, itemID: "style.eastern").isRefused)
        XCTAssertNotNil(e.premisesLookRead(companyID: id)?.choices.first { $0.id == "style.paris" })
    }

    func testNoStyleEverEarnsAnything() {
        let special = PremisesLooks.items.filter(\.isSpecial)
        XCTAssertFalse(special.isEmpty)
        XCTAssertTrue(special.allSatisfy { $0.seats == nil && $0.powerCut == nil })
        XCTAssertEqual(Set(PremisesLooks.items.map(\.id)).count, PremisesLooks.items.count)
    }

    func testBuildingWorkTakesItsWeeksBeforeItShowsOrCounts() throws {
        var e = try game()
        let id = try cafe(&e)
        XCTAssertEqual(e.usePremisesLook(companyID: id, itemID: "roof.green"), .applied)
        let building = try XCTUnwrap(e.premisesLookRead(companyID: id)?.building)
        XCTAssertNil(e.premisesLook(of: building)?.roof)
        XCTAssertEqual(PremisesLooks.powerFactor(e.state, businessID: id), 1)
        XCTAssertEqual(try choice(e, id, "roof.green").weeksLeft, 2)
        pass(&e, weeks: 2)
        XCTAssertEqual(e.premisesLook(of: building)?.roof?.id, "roof.green")
        XCTAssertEqual(PremisesLooks.powerFactor(e.state, businessID: id), 0.85, accuracy: 0.0001)
    }

    func testTheTerraceGivesAVenueAFewMoreSeats() throws {
        var e = try game()
        let id = try cafe(&e)
        let co = try XCTUnwrap(e.state.company(id))
        let bd = try XCTUnwrap(e.data.catalog[co.type])
        XCTAssertEqual(PremisesLooks.spaceFactor(e.state, co, bd, squareMetres: 100), 1)
        e.usePremisesLook(companyID: id, itemID: "roof.terrace")
        pass(&e, weeks: 2)
        XCTAssertEqual(PremisesLooks.spaceFactor(e.state, co, bd, squareMetres: 200), 1.09, accuracy: 0.0001)
        XCTAssertEqual(PremisesLooks.spaceFactor(e.state, co, bd, squareMetres: 40), 1.15, accuracy: 0.0001)
    }

    func testEverythingStaysWithTheLandlordWhenTheTenantLeaves() throws {
        var e = try game()
        let id = try cafe(&e)
        e.usePremisesLook(companyID: id, itemID: "wall.plaster.2")
        let building = try XCTUnwrap(e.premisesLookRead(companyID: id)?.building)
        XCTAssertEqual(e.premisesLookRead(companyID: id)?.rented, true)
        XCTAssertTrue(e.windUpCompany(companyID: id))
        XCTAssertEqual(e.premisesLook(of: building)?.wall?.id, "wall.plaster.2")
    }

    func testClearingAndTheSceneAreKeptThroughASave() throws {
        var e = try game()
        let id = try cafe(&e)
        e.usePremisesLook(companyID: id, itemID: "plants.hedge")
        XCTAssertEqual(e.setPremisesScene(companyID: id, scene: .evening, autoLights: false, followSeason: false), .applied)
        XCTAssertEqual(e.setPremisesScene(companyID: id, scene: .evening, autoLights: false, followSeason: false), .unchanged)
        let data = try JSONEncoder().encode(e.state)
        let back = try JSONDecoder().decode(GameState.self, from: data)
        let look = PremisesLooks.look(back, businessID: id)
        XCTAssertEqual(look.scene, .evening)
        XCTAssertFalse(look.autoLights)
        XCTAssertEqual(look.chosen["plants"], "plants.hedge")
        XCTAssertEqual(e.clearPremisesLook(companyID: id, slot: .plants), .applied)
        XCTAssertNil(e.premisesLookRead(companyID: id)?.look.chosen["plants"])
    }

    func testAnOldBuildingHasNoLook() throws {
        var e = try game()
        let id = try cafe(&e)
        let building = try XCTUnwrap(e.premisesLookRead(companyID: id)?.building)
        XCTAssertNil(e.premisesLook(of: building))
        XCTAssertEqual(e.premisesLookRead(companyID: id)?.look, PremisesLook())
    }

    func testAStyleNeedsToBeOwnedAndCostsNoGameMoney() throws {
        var e = try game()
        let id = try cafe(&e)
        let cash = e.state.cash
        XCTAssertTrue(e.usePremisesLook(companyID: id, itemID: "style.paris").isRefused)
        XCTAssertEqual(e.usePremisesLook(companyID: id, itemID: "style.paris", styles: ["style.paris"]), .applied)
        XCTAssertEqual(e.state.cash, cash)
    }

    func testEveryStyleIsAStoreCosmetic() {
        let styles = PremisesLooks.items.filter(\.isSpecial).map(\.id)
        let cosmetics = GoldCosmetics.everything.filter { $0.item.kind == .buildingStyle }.map(\.item.id)
        XCTAssertEqual(Set(styles), Set(cosmetics))
        XCTAssertEqual(GoldCosmetics.cosmetic("style.coppercrown").flatMap(StoreRotation.price), GoldCosmetics.storePrice(.epic))
    }

    func testSolarPanelsLowerPowerAndOutsideTablesAddSeats() throws {
        var e = try game()
        let id = try cafe(&e)
        XCTAssertEqual(e.usePremisesLook(companyID: id, itemID: "roof.solar"), .applied)
        XCTAssertEqual(e.usePremisesLook(companyID: id, itemID: "tables.deck"), .applied)
        pass(&e, weeks: 2)
        XCTAssertEqual(PremisesLooks.powerFactor(e.state, businessID: id), 0.75, accuracy: 0.0001)
        let co = try XCTUnwrap(e.state.company(id))
        let bd = try XCTUnwrap(e.data.catalog[co.type])
        XCTAssertEqual(PremisesLooks.spaceFactor(e.state, co, bd, squareMetres: 200), 1.06, accuracy: 0.0001)
    }

    func testTheSeasonChoosesTheDecorations() {
        XCTAssertEqual(PremisesSeason.decorations(scene: .day, followSeason: true, month: 11), PremisesSeason.snow + PremisesSeason.holiday(month: 11))
        XCTAssertEqual(PremisesSeason.decorations(scene: .day, followSeason: true, month: 9), ["look.season.pumpkins"])
        XCTAssertEqual(PremisesSeason.decorations(scene: .winter, followSeason: false, month: 6), PremisesSeason.snow)
        XCTAssertEqual(PremisesSeason.decorations(scene: .holidays, followSeason: false, month: 6), ["look.season.bunting", "look.season.stall"])
        XCTAssertTrue(PremisesSeason.decorations(scene: .evening, followSeason: false, month: 11).isEmpty)
    }

    private var lShape: [PlotPoint] {
        [(0, 1), (15, 0), (21, 6), (20, 17), (9, 18), (9, 13), (0, 12)].map { PlotPoint(x: $0.0, y: $0.1) }
    }

    func testTheOwnerDressesAnEmptyPlotAndItOnlyCostsOnce() throws {
        var e = try game()
        guard case .success(let plot) = e.buyPlot(cityID: e.state.player.cityID, district: CityArea.oldTown.district(), intendedKind: .house) else { throw SetupFailure("no plot") }
        let price = try XCTUnwrap(e.plotLookRead(plot: plot)?.choices.first { $0.id == "trees.linden" }?.price)
        let cash = e.state.cash
        XCTAssertEqual(e.usePlotLook(plot: plot, itemID: "trees.linden"), .applied)
        XCTAssertEqual(e.state.cash, cash - price, accuracy: 1)
        XCTAssertEqual(e.clearPlotLook(plot: plot, slot: .trees), .applied)
        let after = e.state.cash
        XCTAssertEqual(e.usePlotLook(plot: plot, itemID: "trees.linden"), .applied)
        XCTAssertEqual(e.state.cash, after)
        XCTAssertTrue(e.usePlotLook(plot: plot, itemID: "roof.green").isRefused)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testSomeoneElsesPlotCannotBeDressed() throws {
        var e = try game()
        XCTAssertTrue(e.usePlotLook(plot: AssetRef(kind: .plot, id: 987_654), itemID: "lawn.mown").isRefused)
    }

    func testAnUndressedPlotIsNeverBare() {
        for area in CityArea.allCases { XCTAssertEqual(PlotDressing.cityDefault(area: area).filter { $0.slot == .lawn }.count, 1) }
        XCTAssertEqual(PlotDressing.cityDefault(area: .countryside).first?.id, "lawn.meadow")
        XCTAssertEqual(PlotDressing.cityDefault(area: .centre).first?.id, "lawn.mown")
        var look = PremisesLook()
        look.chosen["fence"] = "fence.hedge"
        XCTAssertEqual(PlotDressing.shown(look: look, week: 0, area: .suburbs).map(\.id), ["lawn.meadow", "fence.hedge"])
    }

    func testChoosingOnlyTheGroundKeepsTheTrees() {
        var look = PremisesLook()
        look.chosen["lawn"] = "lawn.mown"
        XCTAssertEqual(Set(PlotDressing.shown(look: look, week: 0, area: .countryside).map(\.id)), ["lawn.mown", "trees.linden"])
    }

    func testPiecesStayInsideThePlotAndDoNotMove() {
        let pieces = ["trees.linden", "tables.bench", "lights.lamps", "plants.boxes", "sign.logo", "fence.wood"].compactMap(PremisesLooks.item)
        let spots = PlotLayout.place(polygon: lShape, pieces: pieces, seed: "UK.london.3.4")
        XCTAssertEqual(spots, PlotLayout.place(polygon: lShape, pieces: pieces.reversed(), seed: "UK.london.3.4"))
        XCTAssertNotEqual(spots, PlotLayout.place(polygon: lShape, pieces: pieces, seed: "UK.london.3.5"))
        XCTAssertEqual(Set(spots.map(\.item)), Set(pieces.map(\.id)))
        for spot in spots where spot.item != "fence.wood" {
            XCTAssertTrue(PlotLayout.contains(lShape, PlotPoint(x: spot.x, y: spot.y), margin: 0.9), spot.item)
        }
    }

    func testAHouseInTheMiddleKeepsPiecesOnTheFreeGround() {
        let house = [(5.0, 5.0), (15.0, 5.0), (15.0, 13.0), (5.0, 13.0)].map { PlotPoint(x: $0.0, y: $0.1) }
        let pieces = ["trees.linden", "tables.bench", "lights.lamps", "plants.boxes"].compactMap(PremisesLooks.item)
        let empty = PlotLayout.place(polygon: lShape, pieces: pieces, seed: "a")
        let built = PlotLayout.place(polygon: lShape, pieces: pieces, seed: "a", footprint: house)
        for spot in built { XCTAssertFalse(PlotLayout.contains(house, PlotPoint(x: spot.x, y: spot.y), margin: 0)) }
        for spot in empty where !PlotLayout.contains(house, PlotPoint(x: spot.x, y: spot.y), margin: 0) && PlotLayout.clear(house, PlotPoint(x: spot.x, y: spot.y), margin: 2.2) {
            XCTAssertTrue(built.contains(spot), spot.item)
        }
        let all = [(-5.0, -5.0), (30.0, -5.0), (30.0, 30.0), (-5.0, 30.0)].map { PlotPoint(x: $0.0, y: $0.1) }
        let covered = PlotLayout.place(polygon: lShape, pieces: pieces, seed: "a", footprint: all)
        XCTAssertTrue(covered.isEmpty)
        XCTAssertEqual(PlotLayout.unplaced(pieces, in: covered).map(\.id), pieces.map(\.id))
    }

    func testBuildingOnADressedPlotKeepsTheDressing() throws {
        var e = try game()
        guard case .success(let plot) = e.buyPlot(cityID: e.state.player.cityID, district: CityArea.oldTown.district(), intendedKind: .house) else { throw SetupFailure("no plot") }
        XCTAssertEqual(e.usePlotLook(plot: plot, itemID: "trees.linden"), .applied)
        _ = try e.startBuild(plot: plot, kind: .house, floors: 1, mode: .projectManager).get()
        for _ in 0..<80 where !e.state.buildProjects.isEmpty { BuildTestSupport.week(&e) }
        let built = e.state.buildingsOwned().first?.assetRef
        let ref = try XCTUnwrap(built)
        XCTAssertEqual(e.plotLookRead(plot: ref)?.look.chosen["trees"], "trees.linden")
    }
}
