import XCTest
import GameCore
import Countries
import Businesses
import Simulation
import Finance
@testable import Ledger

@MainActor
final class CompanyEnergyPageTests: XCTestCase {
    private func pens(_ list: [(Double, Double)], weeks: [Int?], harvesting: Bool = true) -> PensPageSummary {
        let cohorts: [SalmonModel.FishCohort] = list.enumerated().map { (i: Int, p: (Double, Double)) -> SalmonModel.FishCohort in
            let json: JSONValue = .object(["n": .number(p.0), "kg": .number(p.1)])
            var co = Company(raw: [:])
            co.set("fm", .object(["coh": .array([json])]))
            var c = SalmonModel.cohorts(co)[0]
            c.id = i
            return c
        }
        return PensPageSummary(pens: cohorts, weeksToRipe: weeks, biomass: 100, kiloPrice: 80, stockingCost: 1, stocking: true, harvesting: harvesting)
    }

    func testARipePenLeadsThePage() {
        let s = pens([(1000, 1.6), (1000, 5.2)], weeks: [40, 0])
        XCTAssertEqual(s.headline, "Pen 2 is ready")
        XCTAssertEqual(s.readyTonnes, 1000 * 5.2 * 0.88 / 1000, accuracy: 0.001)
        XCTAssertEqual(s.readyValue, s.readyTonnes * 1000 * 80, accuracy: 0.001)
    }

    func testTheNextPenIsNamedWhenNoneIsReady() {
        let s = pens([(1000, 1.6), (1000, 3.2)], weeks: [39, 17])
        XCTAssertEqual(s.headline, "Pen 2 is ready in 4 months")
        XCTAssertEqual(s.penText(s.pens[0]), "1.6 kg, 9 months left")
        XCTAssertEqual(s.readyValue, 0)
    }

    func testTheWorstPenAndTheSellablePenAreNamed() {
        var s = pens([(1000, 1.6), (1000, 5.2)], weeks: [40, 0])
        s.pens[0].illness = 0.2
        XCTAssertEqual(s.lousiest?.id, 0)
        XCTAssertEqual(s.sellable?.id, 1)
        s.pens[0].weeksOut = 2
        XCTAssertNil(s.lousiest)
    }

    private func founded(_ trade: String) throws -> (GameEngine, Int) {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 777)
        e.update { s, _, _ in Payments.playerReceives(&s, 5_000_000_000, label: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { throw CocoaError(.featureUnsupported) }
        _ = e.quickSetup(companyID: id)
        return (e, id)
    }

    func testThePlantPageSaysWhatTheEngineSays() throws {
        let (e, id) = try founded("power")
        let s = try XCTUnwrap(PlantPageSummary.make(e, companyID: id))
        XCTAssertEqual(s.plant, e.powerPlant(companyID: id))
        XCTAssertEqual(s.turbinePrice, e.turbinePrice(companyID: id))
        XCTAssertFalse(s.headline.isEmpty)
    }

    func testTheFieldsPageSaysWhatTheEngineSays() throws {
        let (e, id) = try founded("oilgas")
        let s = try XCTUnwrap(FieldsPageSummary.make(e, companyID: id))
        XCTAssertEqual(s.fields, e.oilFields(companyID: id))
        XCTAssertEqual(s.drillCost, e.explorationCost())
        XCTAssertEqual(s.odds, e.explorationOdds(companyID: id))
    }
}
