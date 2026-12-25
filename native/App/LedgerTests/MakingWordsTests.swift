import XCTest
import Production
import Simulation
@testable import Ledger

final class MakingWordsTests: XCTestCase {
    private func facts(slowest: ProductionStep.Kind?, demand: Bool = false, working: Int = 1, workers: Int = 2, stock: Double = 5) -> MakingFacts {
        MakingFacts(demand: demand, slowest: slowest, working: working, workers: workers, inputStock: stock, freeSpace: 10,
                    output: "Flour", input: "Grain", machine: "Mill")
    }

    func testTheHeadlineNamesTheBottleneck() {
        XCTAssertEqual(MakingWords.headline(facts(slowest: .machines), limit: .machines), "The mill holds everything back")
        XCTAssertEqual(MakingWords.headline(facts(slowest: .machines, working: 0), limit: .noMachines), "No working mill")
        XCTAssertEqual(MakingWords.headline(facts(slowest: .workers, workers: 0), limit: .noWorkers), "Nobody works on this line")
        XCTAssertEqual(MakingWords.headline(facts(slowest: .inputs, stock: 0), limit: .noInputs), "Waiting for grain")
        XCTAssertEqual(MakingWords.headline(facts(slowest: nil, demand: true), limit: .demand), "Demand holds this line back")
    }

    func testTheSlowestStepFillsItsBar() {
        let slow = MakingWords.bar(kind: .machines, batches: 4, have: 1, need: 1, flowBatches: 4, slowest: true,
                                   input: "Grain", inputUnit: "kg", inputWeeks: nil, machine: "Mill", output: "340 kg a week")
        XCTAssertEqual(slow.value, "Full, 340 kg a week")
        XCTAssertEqual(slow.fraction, 1)
        XCTAssertEqual(slow.tone, .full)
        let other = MakingWords.bar(kind: .workers, batches: 8, have: 2, need: 2, flowBatches: 4, slowest: false,
                                    input: "Grain", inputUnit: "kg", inputWeeks: nil, machine: "Mill", output: "")
        XCTAssertEqual(other.fraction, 0.5)
        XCTAssertEqual(other.value, "2 of 2")
    }

    func testAFieldWithNoYieldRests() {
        XCTAssertEqual(MakingWords.fieldValue(seasonYield: 0, perWeek: 0, unit: "kg", limit: .demand), "Resting")
        XCTAssertEqual(MakingWords.resting("Grain", .winter), "Grain rests this winter")
        XCTAssertEqual(MakingWords.inputLasts(stock: 40, weeks: 6.4, unit: "kg"), "Enough for 6 weeks")
    }

    func testSoftwareWords() {
        XCTAssertEqual(SoftwareWords.readiness(live: false, weeksLeft: 5), "Ready in 5 weeks")
        XCTAssertEqual(SoftwareWords.saving(weeks: 1), "One more saves 1 week")
        XCTAssertEqual(SoftwareWords.ownTitle(companies: 4), "4 of your companies use it")
    }

    func testFieldAndOrderWords() {
        XCTAssertEqual(MakingWords.fieldTitle(name: "North field", crop: "Grain"), "North field, grain")
        XCTAssertEqual(MakingWords.fieldTitle(name: nil, crop: "Grain"), "Grain")
        XCTAssertEqual(MakingWords.harvest(days: 1), "Harvest tomorrow")
        XCTAssertEqual(MakingWords.soil(1.15), "rested soil")
        XCTAssertEqual(MakingWords.soil(0.92), "tired soil")
        XCTAssertEqual(MakingWords.weather(kind: "storm"), "Storm")
        XCTAssertEqual(MakingWords.due(weeks: 0), "Due now")
    }

    func testSoftwareTesterWords() {
        XCTAssertEqual(SoftwareWords.testers(type: "shop"), "caf\u{00E9}s")
        XCTAssertEqual(SoftwareWords.testSplit(own: 2, others: 8), "2 of yours, 8 outside")
        XCTAssertEqual(SoftwareWords.testSplit(own: 0, others: 10), "All outside companies")
    }
}
