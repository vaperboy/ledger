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

    private func founded(_ trade: String) throws -> (GameEngine, Int) {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 777)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 500_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: trade, cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6 + 3_000_000)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
        }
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
