import XCTest
import GameCore
@testable import Businesses
import Events
import Simulation
@testable import Ledger

@MainActor final class OwnerMoneyTests: XCTestCase {
    func testTheRingArcsCoverTheWholeCircleByShare() {
        let parts: [OwnerPart] = [OwnerPart(id: "you", name: "You", percent: 70), OwnerPart(id: "a", name: "Nora", percent: 20), OwnerPart(id: "b", name: "Omar", percent: 10)]
        let arcs: [ClosedRange<Double>] = OwnerRing.arcs(parts)
        XCTAssertEqual(arcs.count, 3)
        XCTAssertEqual(arcs[0].upperBound, 0.7, accuracy: 0.0001)
        XCTAssertEqual(arcs[1].lowerBound, 0.7, accuracy: 0.0001)
        XCTAssertEqual(arcs[2].upperBound, 1, accuracy: 0.0001)
    }

    func testEveryDividendPolicyHasItsOwnWords() {
        let words: [String] = Shareholders.policies.map { (p: String) -> String in DividendWords.headline(p) }
        XCTAssertEqual(Set(words).count, Shareholders.policies.count)
    }

    func testInvestorsShowNoMadeUpFace() {
        XCTAssertFalse(OwnerFace.isPerson("Public investors"))
        XCTAssertFalse(OwnerFace.isPerson("Other shareholders"))
        XCTAssertTrue(OwnerFace.isPerson("Nora Hale"))
    }

    func testASoleOwnerHasNothingToPayOut() throws {
        let e: GameEngine = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 11, story: .fresh, tradeID: "cafe", tutorial: true)
        let s: OwnershipSummary = OwnershipSummary.make(e, companyID: e.state.companies[0].id)
        XCTAssertTrue(s.holders.isEmpty)
        XCTAssertFalse(s.paysOwners)
        XCTAssertFalse(s.listed)
    }

    func testEveryShareEventSaysWhatHappened() {
        let public_: ShareEvent = ShareEvent(id: 0, week: 0, day: 0, kind: .youSold, name: PublicCompany.investors, from: "", percent: 30, amount: 5)
        let gift: ShareEvent = ShareEvent(id: 1, week: 0, day: 0, kind: .youSold, name: "Nora", from: "", percent: 5, amount: 0)
        XCTAssertTrue(ShareWords.title(public_).hasPrefix("You went public"))
        XCTAssertTrue(ShareWords.title(gift).hasPrefix("You gave Nora"))
    }
}
