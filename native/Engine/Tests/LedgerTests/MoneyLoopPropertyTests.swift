import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class MoneyLoopPropertyTests: XCTestCase {
    private let trades = ["resrent", "comrent", "parking"]

    private func landlord(_ trade: String, seed: Int = 6) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 20_000_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID, allowRetired: true) else { throw SetupFailure("no \(trade)") }
        return (e, id)
    }

    func testPropertyBoughtThenSoldTheSameWeekLosesMoney() throws {
        for trade in trades {
            let (base, id) = try landlord(trade)
            for index in 0..<4 {
                var e = base
                let a = MoneyLoop.book(e)
                guard e.buyProperty(companyID: id, listingIndex: index, loanToValue: 0) == .ok, let row = e.propertyPortfolio(companyID: id)?.rows.last else { continue }
                MoneyLoop.noGain("\(trade) listing \(index) after buying", from: a, to: MoneyLoop.book(e))
                _ = e.sellProperty(companyID: id, propertyID: row.id)
                MoneyLoop.noGain("\(trade) listing \(index) bought and sold", from: a, to: MoneyLoop.book(e))
            }
        }
    }

    func testPropertyBoughtThenSoldToATenantOfferLosesMoney() throws {
        var offered = 0
        for trade in trades {
            let (base, id) = try landlord(trade)
            for index in 0..<4 {
                var e = base
                let a = MoneyLoop.book(e)
                guard e.buyProperty(companyID: id, listingIndex: index, loanToValue: 0) == .ok, let row = e.propertyPortfolio(companyID: id)?.rows.last else { continue }
                let offers = e.tenantOffers(companyID: id, propertyID: row.id)
                for k in offers.indices {
                    var c = e
                    let net = c.sellBuilding(companyID: id, propertyID: row.id, offerIndex: k)
                    guard net > 0 else { continue }
                    offered += 1
                    MoneyLoop.noGain("\(trade) listing \(index) bought, sold to tenant offer \(k) (multiple \(offers[k].buyMultiple))", from: a, to: MoneyLoop.book(c))
                }
            }
        }
        XCTAssertGreaterThan(offered, 0, "no tenant offers were produced, probe did not run")
    }

    func testPropertyLoanToValueExtremesNeverPayTheBuyer() throws {
        for trade in trades {
            let (base, id) = try landlord(trade)
            for ltv in [-1.0, 0.6, 0.9, 1.0, 1.5, 5.0, 100.0, Double.infinity] {
                var e = base
                let a = MoneyLoop.book(e)
                guard e.buyProperty(companyID: id, listingIndex: 0, loanToValue: ltv) == .ok else { continue }
                MoneyLoop.noGain("\(trade) property bought with loan to value \(ltv)", from: a, to: MoneyLoop.book(e))
            }
        }
    }

    func testPropertyRenovatedRepeatedlyNeverRaisesNetWorth() throws {
        let (base, id) = try landlord("comrent")
        var e = base
        XCTAssertEqual(e.buyProperty(companyID: id, listingIndex: 0, loanToValue: 0), .ok)
        let pid = try XCTUnwrap(e.propertyPortfolio(companyID: id)?.rows.last?.id)
        let a = MoneyLoop.book(e)
        for _ in 0..<12 { _ = e.renovateProperty(companyID: id, propertyID: pid) }
        let b = MoneyLoop.book(e)
        XCTAssertLessThanOrEqual(b.worth, a.worth + MoneyLoop.tolerance, "twelve renovations cost \(MoneyLoop.money(a.cash - b.cash)) and raised net worth by \(MoneyLoop.money(b.worth - a.worth))")
    }

    func testSellingAPropertyTwiceInTheSameWeekPaysOnce() throws {
        let (base, id) = try landlord("comrent")
        var e = base
        XCTAssertEqual(e.buyProperty(companyID: id, listingIndex: 0, loanToValue: 0), .ok)
        let pid = try XCTUnwrap(e.propertyPortfolio(companyID: id)?.rows.last?.id)
        _ = e.sellProperty(companyID: id, propertyID: pid)
        let a = MoneyLoop.book(e)
        XCTAssertEqual(e.sellProperty(companyID: id, propertyID: pid), 0)
        MoneyLoop.noGain("selling the same property again", from: a, to: MoneyLoop.book(e))
    }

    func testPropertyListingIndexOutsideTheShelfBuysNothing() throws {
        let (base, id) = try landlord("comrent")
        var e = base
        let a = MoneyLoop.book(e)
        for index in [-1, 4, 99, Int.max] { _ = e.buyProperty(companyID: id, listingIndex: index, loanToValue: 0) }
        XCTAssertEqual(MoneyLoop.book(e).cash, a.cash, accuracy: 0.01)
    }

    func testBuyingAndSellingToTenantOffersFiveTimesInOneWeekNeverNetsMoney() throws {
        let (base, id) = try landlord("comrent")
        var e = base
        let a = MoneyLoop.book(e)
        var cycles = 0
        for _ in 0..<5 {
            guard e.buyProperty(companyID: id, listingIndex: 3, loanToValue: 0) == .ok, let row = e.propertyPortfolio(companyID: id)?.rows.last else { break }
            let offers = e.tenantOffers(companyID: id, propertyID: row.id)
            guard let best = offers.indices.max(by: { offers[$0].buyMultiple < offers[$1].buyMultiple }), e.sellBuilding(companyID: id, propertyID: row.id, offerIndex: best) > 0 else { break }
            cycles += 1
        }
        XCTAssertGreaterThan(cycles, 0)
        MoneyLoop.noGain("\(cycles) buy and sell-to-tenant cycles of one listing in one week", from: a, to: MoneyLoop.book(e))
    }

    func testABoughtListingDoesNotComeBackInTheSameWindow() throws {
        let (base, id) = try landlord("comrent")
        var e = base
        let before = e.propertyListings(companyID: id)
        XCTAssertEqual(e.buyProperty(companyID: id, listingIndex: 3, loanToValue: 0), .ok)
        let after = e.propertyListings(companyID: id)
        XCTAssertEqual(after.count, before.count - 1)
        XCTAssertFalse(after.contains { $0.index == 3 })
        XCTAssertEqual(e.buyProperty(companyID: id, listingIndex: 3, loanToValue: 0), .unknown)
    }

    func testTenantOfferPaysThePremiumOnlyAfterTheHoldingPeriod() throws {
        let (base, id) = try landlord("comrent")
        var e = base
        XCTAssertEqual(e.buyProperty(companyID: id, listingIndex: 3, loanToValue: 0), .ok)
        let row = try XCTUnwrap(e.propertyPortfolio(companyID: id)?.rows.last)
        for offer in e.tenantOffers(companyID: id, propertyID: row.id) { XCTAssertLessThanOrEqual(offer.buyMultiple, 1) }
        for _ in 0..<(7 * (RentalModel.tenantHoldWeeks + 1)) { e.nextDay() }
        let later = e.tenantOffers(companyID: id, propertyID: row.id)
        XCTAssertTrue(later.contains { $0.buyMultiple > 1 }, "no premium offer after the holding period")
    }
}

final class MoneyLoopPropertySeedTests: XCTestCase {
    func testRenovatingRepeatedlyNeverRaisesNetWorthForAnySeedOrCompanyId() throws {
        for trade in ["resrent", "comrent", "parking"] {
            for seed in 1...12 {
                var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
                e.update { s, _, _ in Ledger.move(&s, 20_000_000_000, why: "Test funds") }
                for _ in 0..<(seed % 4) { _ = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) }
                guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID, allowRetired: true) else { throw SetupFailure("no \(trade)") }
                for index in 0..<4 {
                    var f = e
                    guard f.buyProperty(companyID: id, listingIndex: index, loanToValue: 0) == .ok, let pid = f.propertyPortfolio(companyID: id)?.rows.last?.id else { continue }
                    let a = MoneyLoop.book(f)
                    for _ in 0..<12 { _ = f.renovateProperty(companyID: id, propertyID: pid) }
                    let b = MoneyLoop.book(f)
                    XCTAssertLessThanOrEqual(b.worth, a.worth + MoneyLoop.tolerance, "\(trade) seed \(seed) listing \(index): renovations raised net worth by \(MoneyLoop.money(b.worth - a.worth))")
                }
            }
        }
    }
}
