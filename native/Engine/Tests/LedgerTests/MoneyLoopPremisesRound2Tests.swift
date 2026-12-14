import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Events
@testable import Simulation

final class MoneyLoopPremisesRound2Tests: XCTestCase {
    private func homeCompany(trade: String = "cons") throws -> (GameEngine, Int, [CompanySetup.Listing]) {
        var e = try MoneyLoop.rich(seed: 7, country: "UK")
        guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { throw SetupFailure("could not start \(trade)") }
        let listings = e.premisesListings(companyID: id)
        guard listings.count > 2 else { throw SetupFailure("only \(listings.count) premises listings") }
        return (e, id, listings)
    }

    func testPremisesLeasedOrBoughtNeverRaiseNetWorth() throws {
        let (base, id, listings) = try homeCompany()
        var ran = 0
        for (index, listing) in listings.enumerated() {
            for buy in [false, true] {
                var e = base
                let a = MoneyLoop.book(e)
                guard e.takePremises(companyID: id, listing: listing, buy: buy) == .ok else { continue }
                ran += 1
                MoneyLoop.noGain("listing \(index) \(buy ? "bought" : "leased")", from: a, to: MoneyLoop.book(e))
                XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
            }
        }
        XCTAssertGreaterThan(ran, 0, "no premises could be taken, probe did not run")
    }

    func testPremisesTakenThenGivenUpTheSameWeekNeverReturnsMoreThanItCost() throws {
        let (base, id, listings) = try homeCompany()
        var ran = 0
        for (index, listing) in listings.enumerated() {
            for buy in [false, true] {
                var e = base
                let a = MoneyLoop.book(e)
                guard e.takePremises(companyID: id, listing: listing, buy: buy) == .ok else { continue }
                ran += 1
                _ = e.giveUpPremises(companyID: id)
                MoneyLoop.noGain("listing \(index) \(buy ? "bought" : "leased") then given up", from: a, to: MoneyLoop.book(e))
                XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
            }
        }
        XCTAssertGreaterThan(ran, 0, "no premises could be taken, probe did not run")
    }

    func testMovingBetweenPremisesRepeatedlyInOneWeekIsNotAFreeLoop() throws {
        let (base, id, listings) = try homeCompany()
        for buy in [false, true] {
            var e = base
            let a = MoneyLoop.book(e)
            var moves = 0
            for round in 0..<3 {
                for listing in listings where e.takePremises(companyID: id, listing: listing, buy: buy && round % 2 == 0) == .ok { moves += 1 }
            }
            XCTAssertGreaterThan(moves, 0, "no move worked, probe did not run")
            MoneyLoop.noGain("\(moves) moves between the listed premises (buy \(buy))", from: a, to: MoneyLoop.book(e))
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        }
    }

    func testPremisesBoughtThenLeasedElsewhereNeverReturnsMoreThanThePrice() throws {
        let (base, id, listings) = try homeCompany()
        var e = base
        let a = MoneyLoop.book(e)
        guard e.takePremises(companyID: id, listing: listings[0], buy: true) == .ok else { throw XCTSkip("the first premises could not be bought") }
        guard e.takePremises(companyID: id, listing: listings[1], buy: false) == .ok else { throw XCTSkip("the second premises could not be leased") }
        MoneyLoop.noGain("premises bought then left for a lease", from: a, to: MoneyLoop.book(e))
        guard e.takePremises(companyID: id, listing: listings[0], buy: false) == .ok else { return }
        MoneyLoop.noGain("premises bought, left, and leased back", from: a, to: MoneyLoop.book(e))
    }

    func testTakingTheSamePremisesTwiceChargesNothingTheSecondTime() throws {
        let (base, id, listings) = try homeCompany()
        for buy in [false, true] {
            var e = base
            guard e.takePremises(companyID: id, listing: listings[0], buy: buy) == .ok else { continue }
            let a = MoneyLoop.book(e)
            let again = e.takePremises(companyID: id, listing: listings[0], buy: buy)
            XCTAssertNotEqual(again, .ok, "taking premises already held was accepted")
            MoneyLoop.noGain("taking the same premises again (buy \(buy))", from: a, to: MoneyLoop.book(e))
        }
    }

    func testLeaseCancelledByGivingUpRentOnAClosedCompanyReturnsAtMostTheDepositPaid() throws {
        var e = try MoneyLoop.rich(seed: 7, country: "UK")
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no cafe") }
        let listings = e.premisesListings(companyID: id)
        for (index, listing) in listings.enumerated() {
            var c = e
            let a = MoneyLoop.book(c)
            guard c.takePremises(companyID: id, listing: listing, buy: false) == .ok else { continue }
            _ = c.closeCompany(companyID: id, weeks: 2, giveUpRent: true)
            _ = c.reopenCompany(companyID: id)
            MoneyLoop.noGain("cafe listing \(index) leased, closed with rent given up, reopened", from: a, to: MoneyLoop.book(c))
            XCTAssertTrue(Ledger.gaps(c.state).isEmpty)
        }
    }
}
