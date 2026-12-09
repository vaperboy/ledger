import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class KnobMultiTests: XCTestCase {
    func testSeveralAddOnsRunTogetherAndSwitchOffIndependently() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "barber")
        let bd = try XCTUnwrap(e.data.catalog["barber"])
        let k = try XCTUnwrap(bd.knobs.first { $0.isMulti })
        XCTAssertGreaterThanOrEqual(k.options.count, 3)
        XCTAssertEqual(e.toggleKnobOption(companyID: id, knob: k.id, option: 0, on: true), .done)
        XCTAssertEqual(e.toggleKnobOption(companyID: id, knob: k.id, option: 2, on: true), .done)
        var co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(Knobs.activeOptions(co, k).map { $0.id }, [k.options[0].id, k.options[2].id])
        XCTAssertEqual(e.toggleKnobOption(companyID: id, knob: k.id, option: 0, on: false), .done)
        co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(Knobs.activeOptions(co, k).map { $0.id }, [k.options[2].id])
        e.toggleKnobOption(companyID: id, knob: k.id, option: 2, on: true)
        XCTAssertEqual(Knobs.activeOptions(try XCTUnwrap(e.state.company(id)), k).count, 1)
    }

    func testRefusesSingleChoiceKnobsAndBadOptions() throws {
        var e = try ScenarioTests.engine()
        let id = ScenarioTests.start(&e, "cafe")
        let single = try XCTUnwrap(e.data.catalog["cafe"]?.knobs.first { !$0.isMulti })
        if case .refused = e.toggleKnobOption(companyID: id, knob: single.id, option: 1, on: true) {} else { XCTFail("single-choice knob must use changeKnob") }
        if case .refused = e.toggleKnobOption(companyID: id, knob: "nope", option: 0, on: true) {} else { XCTFail("unknown knob") }
        let bid = ScenarioTests.start(&e, "barber")
        let k = try XCTUnwrap(e.data.catalog["barber"]?.knobs.first { $0.isMulti })
        if case .refused = e.toggleKnobOption(companyID: bid, knob: k.id, option: 99, on: true) {} else { XCTFail("bad option") }
    }


    func testMaskHelper() {
        XCTAssertEqual(Knobs.mask(0, option: 1, on: true), 2)
        XCTAssertEqual(Knobs.mask(7, option: 1, on: false), 5)
        XCTAssertEqual(Knobs.mask(5, option: -1, on: true), 5)
    }
}
