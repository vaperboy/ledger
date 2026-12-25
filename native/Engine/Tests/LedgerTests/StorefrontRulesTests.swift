import XCTest
@testable import Simulation

final class StorefrontRulesTests: XCTestCase {
    func testBelgiumAndTheNetherlandsAreClosedByDefault() {
        for code in ["BEL", "NLD", "bel"] {
            XCTAssertFalse(StorefrontRules.rule(code).paidBoxes, code)
            XCTAssertFalse(StorefrontRules.rule(code).lookTrade, code)
        }
    }

    func testEverywhereElseIsOpen() {
        for code in ["NOR", "USA", "BRA", nil] {
            XCTAssertTrue(StorefrontRules.rule(code).paidBoxes)
            XCTAssertTrue(StorefrontRules.rule(code).lookTrade)
        }
    }

    func testAServerRuleReplacesTheBundledOnes() {
        let rules = [StorefrontRule(storefront: "BRA", paidBoxes: false, lookTrade: true)]
        XCTAssertFalse(StorefrontRules.rule("BRA", in: rules).paidBoxes)
        XCTAssertTrue(StorefrontRules.rule("BRA", in: rules).lookTrade)
        XCTAssertTrue(StorefrontRules.rule("BEL", in: rules).paidBoxes)
    }
}
