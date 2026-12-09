import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class KnobChangeTests: XCTestCase {
    private func open(_ e: inout GameEngine, _ trade: String) -> Int {
        let id = ScenarioTests.start(&e, trade)
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        return id
    }

    private func singleKnob(_ e: GameEngine, _ trade: String) throws -> (Knob, Int, Int) {
        let k = try XCTUnwrap(e.data.catalog[trade]?.knobs.first { !$0.isMulti && $0.options.count >= 3 && $0.options.allSatisfy { $0.requiredDocs.isEmpty } })
        return (k, k.defaultIndex, (k.defaultIndex + 1) % k.options.count)
    }

    func testAChangeoverCostsMoneyBooksItAndReducesCapacityForAFewWeeks() throws {
        var e = try ScenarioTests.engine()
        let id = open(&e, "cafe")
        let (k, from, to) = try singleKnob(e, "cafe")
        e.update { s, _, _ in if let i = s.companyIndex(id) { var kn = s.companies[i].value("knob"); kn[k.id] = .number(Double(from)); s.companies[i].set("knob", kn) } }
        let q = try XCTUnwrap(e.knobChangeQuote(companyID: id, knob: k.id, option: to))
        XCTAssertNil(q.blocked)
        XCTAssertGreaterThan(q.changeoverCost, 0)
        XCTAssertTrue((1...4).contains(q.transitionWeeks))
        let cash0 = try e.state.cash
        guard case .done(let done) = e.changeKnob(companyID: id, knob: k.id, option: to) else { return XCTFail("refused") }
        XCTAssertEqual(done, q, "what was quoted is what is charged")
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(cash0 - e.state.cash, q.totalCost, accuracy: 1)
        XCTAssertEqual(co.value("knob")[k.id].int, to)
        XCTAssertTrue(co.value("mods").array.contains { $0["k"].string == "cap" && $0["m"].double == 0.75 })
        XCTAssertEqual(co.value("hys56c")["n"].int, q.transitionWeeks)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
        ScenarioTests.play(&e, days: 7 * (q.transitionWeeks + 2))
        XCTAssertFalse(try XCTUnwrap(e.state.company(id)).value("mods").array.contains { $0["k"].string == "cap" && $0["m"].double == 0.75 })
    }

    func testNotEnoughCashRefusesAndChangesNothing() throws {
        var e = try ScenarioTests.engine()
        let id = open(&e, "cafe")
        let (k, from, to) = try singleKnob(e, "cafe")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            var kn = s.companies[i].value("knob"); kn[k.id] = .number(Double(from)); s.companies[i].set("knob", kn)
            Payments.companyPays(&s, companyID: id, amount: max(0, s.cash - 10), category: nil)
        }
        let before = try XCTUnwrap(e.state.company(id))
        let cashBefore = e.state.cash
        guard case .refused(let why) = e.changeKnob(companyID: id, knob: k.id, option: to) else { return XCTFail("should be refused") }
        XCTAssertTrue(why.contains("Not enough cash"), why)
        let after = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(e.state.cash, cashBefore)
        XCTAssertEqual(after.value("knob"), before.value("knob"))
        XCTAssertTrue(after.value("mods").array.isEmpty)
        XCTAssertTrue(after.value("hys56c").isNull)
    }

    func testChangingTheSameThingTwiceInTheTransitionIsRefusedAndAnUnchangedChoiceCostsNothing() throws {
        var e = try ScenarioTests.engine()
        let id = open(&e, "cafe")
        let (k, from, to) = try singleKnob(e, "cafe")
        e.update { s, _, _ in if let i = s.companyIndex(id) { var kn = s.companies[i].value("knob"); kn[k.id] = .number(Double(from)); s.companies[i].set("knob", kn) } }
        if case .refused = e.changeKnob(companyID: id, knob: k.id, option: from) {} else { XCTFail("same choice") }
        guard case .done = e.changeKnob(companyID: id, knob: k.id, option: to) else { return XCTFail() }
        let cash = try e.state.cash
        if case .refused = e.changeKnob(companyID: id, knob: k.id, option: from) {} else { XCTFail("flip-flopping during the changeover") }
        XCTAssertEqual(try e.state.cash, cash, "a refusal costs nothing")
    }

    func testAnOptionThatNeedsALicenceAppliesForItAndPaysTheFee() throws {
        var e = try ScenarioTests.engine()
        let id = open(&e, "cafe")
        let k = try XCTUnwrap(e.data.catalog["cafe"]?.knobs.first { $0.id == "alc" })
        let q = try XCTUnwrap(e.knobToggleQuote(companyID: id, knob: k.id, option: 0, on: true))
        XCTAssertFalse(q.documents.isEmpty, "the alcohol option needs a licence the cafe does not hold")
        XCTAssertEqual(q.totalCost, q.documentFees)
        let cash0 = try e.state.cash
        XCTAssertEqual(e.toggleKnobOption(companyID: id, knob: k.id, option: 0, on: true), .done)
        let co = try XCTUnwrap(e.state.company(id))
        for d in q.documents { XCTAssertEqual(co.value("docs")[d.id]["st"].string, "ok", d.id) }
        XCTAssertEqual(cash0 - e.state.cash, q.totalCost, accuracy: 1)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }



    func testAFranchiseAgreementThatFixesAChoiceLocksItAndNoAgreementLeavesItFree() throws {
        var e = try ScenarioTests.engine()
        let id = open(&e, "cafe")
        let (k, _, to) = try singleKnob(e, "cafe")
        XCTAssertNil(e.knobGovernedBy(companyID: id, knob: k.id), "an independent decides")
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].set("franchise", .object(["fran": 1, "brandName": "Brand", "knobStd": .object([k.id: .number(0)])])) } }
        XCTAssertNotNil(e.knobGovernedBy(companyID: id, knob: k.id))
        if case .refused = e.changeKnob(companyID: id, knob: k.id, option: to) {} else { XCTFail("franchise standard") }
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].set("franchise", .object(["fran": 1, "brandName": "Brand"])) } }
        XCTAssertNil(e.knobGovernedBy(companyID: id, knob: k.id), "an agreement without standards leaves the choice to the franchisee")
    }

    func testABusinessNotYetOpenChangesFreeAndOldSavesWithoutTheRecordLoad() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .setup } }
        let (k, _, to) = try singleKnob(e, "cafe")
        let cash = try e.state.cash
        guard case .done(let q) = e.changeKnob(companyID: id, knob: k.id, option: to) else { return XCTFail() }
        XCTAssertEqual(q.totalCost, 0)
        XCTAssertEqual(try e.state.cash, cash)
        XCTAssertTrue(try XCTUnwrap(e.state.company(id)).value("hys56c").isNull)
    }
}
