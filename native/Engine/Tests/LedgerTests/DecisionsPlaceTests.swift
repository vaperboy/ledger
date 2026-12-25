import XCTest
import Foundation
@testable import Businesses
@testable import Simulation

final class DecisionsPlaceTests: XCTestCase {
    private static let seeds = (0..<8).map { 101 + $0 * 7 }

    private func meanProfit(_ bd: Trade, _ choices: Choices) throws -> Double {
        LeverResult.mean(try Self.seeds.map { try DecisionsProbe.play(bd, seed: $0, choices).profit })
    }

    func testPremiumAtAPremiumPriceSuitsThePrimeSpotAndNotThePoorOne() throws {
        let bd = try XCTUnwrap(DecisionsProbe.trades().first { $0.id == "barber" })
        let knob = try XCTUnwrap(DecisionsProbe.qualityKnob(bd))
        let ladder = DecisionsProbe.ladder(knob)
        func choices(premium: Bool, prime: Bool) -> Choices {
            var c = Choices()
            c.knob = premium ? ladder.last : ladder.first
            c.price = premium ? 1.25 : 0.8
            c.location = prime ? 2 : 0
            return c
        }
        let premiumPrime = try meanProfit(bd, choices(premium: true, prime: true)), cheapPrime = try meanProfit(bd, choices(premium: false, prime: true))
        let premiumPoor = try meanProfit(bd, choices(premium: true, prime: false)), cheapPoor = try meanProfit(bd, choices(premium: false, prime: false))
        XCTAssertGreaterThan(premiumPrime - cheapPrime, premiumPoor - cheapPoor, "premium gains more from a prime spot than cheap does")
    }
}
