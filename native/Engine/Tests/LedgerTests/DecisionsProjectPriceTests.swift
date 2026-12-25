import XCTest
import Foundation
@testable import Businesses
@testable import Simulation
import GameCore

final class DecisionsProjectPriceTests: XCTestCase {
    func testAJobIsPricedAtThePriceTheOwnerSets() throws {
        let bd = try XCTUnwrap(DecisionsProbe.trades().first { $0.id == "electrician" })
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 101)
        let id = DecisionsProbe.found(&e, bd, Choices())
        func hourValue(_ price: Double) throws -> Double {
            var choice = Choices()
            choice.price = price
            var value = 0.0
            e.update { s, data, _ in
                DecisionsProbe.prices(&s, id, bd, choice, data: data)
                if let co = s.company(id) { value = ProjectModel.hourValue(co, bd, World(state: s, data: data)) }
            }
            return value
        }
        let fair = try hourValue(1)
        XCTAssertGreaterThan(fair, 0)
        XCTAssertEqual(try hourValue(1.25) / fair, 1.25, accuracy: 0.001)
    }
}
