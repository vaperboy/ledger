import XCTest
import GameCore
import Finance
import Businesses
@testable import Simulation

final class AddOnChoiceTests: XCTestCase {
    private func open(_ trade: String) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 61, computerPlayers: .full)
        e.update { s, _, _ in Ledger.move(&s, 2_000_000, why: "Test funds"); s.rest["ldr"] = nil }
        let id = ScenarioTests.start(&e, trade)
        _ = e.openCompany(companyID: id)
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        return (e, id)
    }

    func testEveryOptionALicenceUnlocksCanBeSwitchedOn() throws {
        for trade in ["cafe", "restaurant", "hotel", "kiosk", "grocery", "brewery"] {
            let (e, id) = try open(trade)
            let offered = Set(e.addOnChoices(companyID: id).map(\.name))
            for licence in e.licences(companyID: id) {
                for name in licence.unlocks {
                    let multi = e.data.catalog[trade]?.knobs.contains { $0.isMulti && $0.options.contains { $0.name == name } } == true
                    if multi { XCTAssertTrue(offered.contains(name), "\(trade) \(name)") }
                }
            }
        }
    }

    func testSwitchingAnExtraOnSellsIt() throws {
        var (e, id) = try open("cafe")
        let choice = try XCTUnwrap(e.addOnChoices(companyID: id).first { !$0.isOn && $0.blocked == nil })
        XCTAssertEqual(e.toggleKnobOption(companyID: id, knob: choice.knobID, option: choice.option, on: true), .done)
        XCTAssertEqual(e.addOnChoices(companyID: id).first { $0.id == choice.id }?.isOn, true)
    }
}
