import XCTest
import GameCore
import Finance
import Property
import Production
import Businesses
@testable import SaveSystem
@testable import Simulation

final class BuildSaveTests: XCTestCase {
    func testPlotsBuildingsProjectsLinesStockAndDistrictsSurviveASaveAndKeepWorking() throws {
        var e = try BuildTestSupport.engine()
        let setup = try ProductionTestSupport.setup(&e)
        let city = BuildTestSupport.cityID(e)
        let plot = try e.buyPlot(cityID: city, district: "Riverside", intendedKind: .house).get()
        let project = try e.startBuild(plot: plot, kind: .house, floors: 1, mode: .projectManager).get()
        let line = try ProductionTestSupport.runLine(&e, recipe: "extract-grain", in: setup.farm, machine: .harvester, workers: 2, company: setup.company)
        BuildTestSupport.week(&e, count: 3)
        let hired = e.hireBuilder(name: "Saved builder")
        XCTAssertGreaterThan(e.state.stockValue(), 0)

        let (store, dir) = try SaveVersionTests.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try store.save(e.state, summary: store.summary(of: e.state, trades: try TradeCatalog.bundled()))
        var loaded = try store.load()
        XCTAssertEqual(loaded, e.state)
        XCTAssertEqual(loaded.plotsOwned(), e.state.plotsOwned())
        XCTAssertEqual(loaded.buildingsOwned(), e.state.buildingsOwned())
        XCTAssertEqual(loaded.buildProjects, e.state.buildProjects)
        XCTAssertEqual(loaded.productionLines, e.state.productionLines)
        XCTAssertEqual(loaded.districts, e.state.districts)
        XCTAssertEqual(loaded.stockValue(), e.state.stockValue(), accuracy: 0.001)
        XCTAssertEqual(loaded.builderCrew().map(\.id), [hired])
        XCTAssertEqual(loaded.machineCount(inLine: line), 1)
        XCTAssertNotNil(loaded.buildProject(project))

        var reloaded = GameEngine(state: loaded, data: e.data, events: e.events, marketing: e.marketing)
        BuildTestSupport.week(&e, count: 2)
        BuildTestSupport.week(&reloaded, count: 2)
        XCTAssertEqual(reloaded.state.buildProjects, e.state.buildProjects)
        XCTAssertEqual(reloaded.state.cash, e.state.cash, accuracy: 0.001)
        XCTAssertEqual(reloaded.state.stockValue(), e.state.stockValue(), accuracy: 0.001)
        loaded = reloaded.state
        XCTAssertTrue(Ledger.gaps(loaded).isEmpty)
    }
}
