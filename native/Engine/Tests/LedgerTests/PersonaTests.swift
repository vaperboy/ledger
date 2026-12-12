import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class PersonaTests: XCTestCase {
    private let anonymous: Set<String> = ["Private seller", "Used-equipment dealer", "Online marketplace", "Closing-down sale", "Auction house",
                                          "An independent garage", "The bank", "A large buyer", "Market"]

    private func game(_ trade: String, seed: Int = 7) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 900_000_000, why: "Test funds"); s.rest["ldr"] = nil }
        guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        _ = e.quickSetup(companyID: id)
        _ = e.openCompany(companyID: id)
        return (e, id)
    }

    private func assertNamed(_ p: Persona?, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        guard let p else { return XCTFail("\(what) has no persona", file: file, line: line) }
        XCTAssertTrue(p.isNamed, "\(what): \(p)", file: file, line: line)
        XCTAssertFalse(anonymous.contains(p.name), "\(what) is anonymous: \(p.name)", file: file, line: line)
        XCTAssertTrue(p.name.contains(" "), "\(what) has a first and last name: \(p.name)", file: file, line: line)
    }

    func testTendersGaragesAndLoansHaveAContact() throws {
        let (e, id) = try game("usedcar")
        let t = ProjectTenders.Tender(raw: ["id": .number(5), "buyer": .string("The county council"), "cc": .string("UK"), "bk": .string("county")])
        let c = ProjectTenders.contact(t, countries: e.data.countries, home: e.state.homeCountryCode)
        assertNamed(c, "tender")
        XCTAssertEqual(c.company, "The county council")
        let co = try XCTUnwrap(e.state.company(id))
        let garage = UsedCarDealer.repairOffer(e.state, company: co, need: 1_000, data: e.data)
        assertNamed(garage.contact, "garage")
        XCTAssertEqual(garage.supplierName, garage.contact?.company)
        assertNamed(e.loanOfficer(), "loan officer")
    }
}
