import XCTest
@testable import Ledger

@MainActor
final class PlanNameTests: XCTestCase {
    private func name(plus: Bool = false, founder: Bool = false, pro: Bool = false, pass: Bool = false) -> String {
        Entitlements.planName(plus: plus, founder: founder, pro: pro, pass: pass)
    }

    func testTheHighestPlanOwnedIsNamed() {
        XCTAssertEqual(name(), "Free")
        XCTAssertEqual(name(pass: true), "No ads for a day")
        XCTAssertEqual(name(pro: true, pass: true), "Plus for life")
        XCTAssertEqual(name(founder: true, pro: true), "Founder")
        XCTAssertEqual(name(plus: true, founder: true, pro: true), "Plus")
    }
}
