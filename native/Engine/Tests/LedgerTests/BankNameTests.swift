import XCTest
@testable import Countries
@testable import Simulation

final class BankNameTests: XCTestCase {
    func testEveryCountryHasItsOwnBankName() throws {
        let e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Bank", seed: 3)
        let names = e.data.countries.countries.map(\.bankName)
        XCTAssertFalse(names.contains(""))
        XCTAssertEqual(Set(names).count, names.count)
        XCTAssertFalse(names.contains("Union Bank"))
        XCTAssertEqual(e.homeCountry.bankName, "Harrowmere Bank")
    }
}
