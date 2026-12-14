import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class MoneyLoopSpecialTests: XCTestCase {
    func testOilStakeSizesNeverPayTheBuyerOrRaiseNetWorth() throws {
        var base = try SpecialTradesTests.engine("NO")
        let id = SpecialTradesTests.start(&base, "oilgas")
        XCTAssertNotEqual(id, 0)
        for kbbl in [-10_000.0, -1.0, 0.0, 1e-9, 1.0, 100.0, 1e9] {
            var e = base
            let a = MoneyLoop.book(e)
            _ = e.buyOilStake(companyID: id, thousandBarrels: kbbl)
            let b = MoneyLoop.book(e)
            XCTAssertLessThanOrEqual(b.cash, a.cash + MoneyLoop.tolerance, "oil stake of \(kbbl) thousand barrels: cash rose \(MoneyLoop.money(b.cash - a.cash))")
            XCTAssertLessThanOrEqual(b.worth, a.worth + MoneyLoop.tolerance, "oil stake of \(kbbl) thousand barrels: paid \(MoneyLoop.money(a.cash - b.cash)), net worth rose \(MoneyLoop.money(b.worth - a.worth))")
        }
    }

    func testOilStakeBoughtThenFieldCountedAtNoMoreThanPrice() throws {
        var e = try SpecialTradesTests.engine("NO")
        let id = SpecialTradesTests.start(&e, "oilgas")
        let a = MoneyLoop.book(e)
        XCTAssertEqual(e.buyOilStake(companyID: id, thousandBarrels: 500), .ok)
        MoneyLoop.noGain("oil stake of 500 thousand barrels", from: a, to: MoneyLoop.book(e))
    }

    func testClubBoughtAtAnyCallerPriceIsNotWorthMoreThanThePrice() throws {
        var base = try SpecialTradesTests.engine("NO")
        var ran = 0
        if let first = base.clubsForSale(countryCode: "NO").first { _ = base.offerForClub(clubID: first.id, multiple: 1) }
        for club in base.clubsForSale(countryCode: "NO").filter({ !$0.isFixed && $0.owner != "you" }).prefix(4) {
            for price in [0.0, 1.0, club.value * 0.1, club.value] {
                var e = base
                let a = MoneyLoop.book(e)
                guard case .ok = e.buyClub(clubID: club.id, price: price, allowRetired: true) else { continue }
                ran += 1
                let b = MoneyLoop.book(e)
                XCTAssertLessThanOrEqual(b.worth, a.worth + max(MoneyLoop.tolerance, 0), "club valued \(MoneyLoop.money(club.value)) bought for the caller price \(MoneyLoop.money(price)): net worth rose \(MoneyLoop.money(b.worth - a.worth))")
            }
        }
        base.update { _, _, _ in }
        XCTAssertGreaterThan(ran, 0, "no club could be bought")
    }

    func testClubOfferMultipleNeverBuysBelowTheOwnersFloor() throws {
        var e = try SpecialTradesTests.engine("NO")
        for club in e.clubsForSale(countryCode: "NO").filter({ !$0.isFixed }).prefix(8) {
            for m in [-1.0, 0.0, 0.01, 0.5, 1.0] {
                let offer = e.offerForClub(clubID: club.id, multiple: m)
                if offer.answer == .accept, let p = offer.price {
                    XCTAssertGreaterThanOrEqual(p, club.value * 0.1 - 1, "club valued \(MoneyLoop.money(club.value)) accepted at multiple \(m) for \(MoneyLoop.money(p))")
                }
            }
        }
    }

    func testPolicyTurnedOnAndOffRepeatedlyIsNotPaid() throws {
        let (base, id) = try MoneyLoop.withShop()
        var e = base
        let a = MoneyLoop.book(e)
        let products = e.coverageOverview(companyID: id)?.policies.map(\.id) ?? []
        for product in products { for _ in 0..<6 { _ = e.state.company(id); e.update { s, _, _ in _ = Advisers.togglePolicy(&s, companyID: id, product: product) } } }
        let b = MoneyLoop.book(e)
        XCTAssertLessThanOrEqual(b.cash, a.cash + MoneyLoop.tolerance, "toggling policies paid cash \(MoneyLoop.money(b.cash - a.cash))")
    }

    func testClubBoughtForAPriceThatIsNotANumberIsRefused() throws {
        var e = try SpecialTradesTests.engine("NO")
        let club = try XCTUnwrap(e.clubsForSale(countryCode: "NO").first { !$0.isFixed && $0.owner != "you" })
        let a = MoneyLoop.book(e)
        for price in [Double.nan, -1_000_000, -Double.infinity] {
            guard case .notAvailable = e.buyClub(clubID: club.id, price: price, allowRetired: true) else { return XCTFail("club bought for \(price)") }
        }
        XCTAssertEqual(MoneyLoop.book(e).cash, a.cash, accuracy: 0.01)
    }
}
