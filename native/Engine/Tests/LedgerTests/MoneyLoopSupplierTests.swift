import XCTest
import GameCore
import Countries
import Finance
import PlayerMarket
@testable import Businesses
@testable import Simulation

final class MoneyLoopSupplierTests: XCTestCase {
    private func days(_ e: inout GameEngine, _ n: Int) { for _ in 0..<n { e.nextDay() } }

    func testSupplierOrdersResoldAtTheTopOfTheBandNeverEarnMore() throws {
        var (base, id) = try MoneyLoop.withShop()
        base.update { s, _, _ in s.rest["ldr"] = nil }
        let co = try XCTUnwrap(base.state.company(id))
        let needs = base.state.supplierNeeds(of: co, data: base.data)
        XCTAssertFalse(needs.isEmpty)
        base.update { s, _, _ in
            for need in needs { s.addMarketStock(owner: s.playerOwner, good: need.good, quantity: Int(need.weekly * 20) + 1, unitCost: 0, countryCode: co.countryCode, forBusiness: id) }
        }
        var control = base
        days(&control, 35)
        var ran = 0
        for need in needs.prefix(6) {
            let catalog = MarketCatalog(state: base.state, data: base.data)
            var world = base.state.marketWorld
            var probe = base.state
            probe.ensureComputerPlayers(world: &world, catalog: catalog)
            let sellers = probe.supplierOfferListings(good: need.good, countryCode: co.countryCode, world: world).prefix(3)
            for listing in sellers {
                var e = base
                let cash0 = e.state.cash, worth0 = e.netWorth.total
                let result = e.supplierOrderOnce(companyID: id, good: need.good, sellerID: listing.seller.computerID, quantity: 60)
                guard result == .done else { continue }
                ran += 1
                let paid = cash0 - e.state.cash
                XCTAssertLessThanOrEqual(e.netWorth.total, worth0 + MoneyLoop.tolerance, "\(need.good.rawValue) from \(listing.seller.computerID): paid \(MoneyLoop.money(paid)), net worth rose \(MoneyLoop.money(e.netWorth.total - worth0))")
                days(&e, 3)
                let held = e.stock(need.good, country: co.countryCode)
                if held > 0, let band = e.marketReference(good: need.good, countryCode: co.countryCode) { _ = e.listGoodsForSale(good: need.good, quantity: held, unitPrice: band.highestPrice, countryCode: co.countryCode) }
                days(&e, 32)
                let got = e.state.cash - control.state.cash + paid
                XCTAssertLessThanOrEqual(got, paid + MoneyLoop.tolerance, "\(need.good.rawValue): bought from a supplier for \(MoneyLoop.money(paid)), got back \(MoneyLoop.money(got)) listing the stock at the top of the band")
            }
        }
        XCTAssertGreaterThan(ran, 0, "no supplier order went through, probe did not run")
    }

    func testSupplierOrderQuantityExtremesNeverPayTheBuyer() throws {
        let (base, id) = try MoneyLoop.withShop()
        let co = try XCTUnwrap(base.state.company(id))
        let need = try XCTUnwrap(base.state.supplierNeeds(of: co, data: base.data).first)
        let catalog = MarketCatalog(state: base.state, data: base.data)
        var world = base.state.marketWorld
        var probe = base.state
        probe.ensureComputerPlayers(world: &world, catalog: catalog)
        let listing = try XCTUnwrap(probe.supplierOfferListings(good: need.good, countryCode: co.countryCode, world: world).first)
        for q in [-100, 0, Int.min, Int.max] {
            var e = base
            let a = MoneyLoop.book(e)
            _ = e.supplierOrderOnce(companyID: id, good: need.good, sellerID: listing.seller.computerID, quantity: q)
            let b = MoneyLoop.book(e)
            XCTAssertLessThanOrEqual(b.cash, a.cash + MoneyLoop.tolerance, "supplier quantity \(q): cash rose \(MoneyLoop.money(b.cash - a.cash))")
        }
    }
}
