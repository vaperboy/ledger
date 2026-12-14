import XCTest
import GameCore
import Countries
import Finance
import PlayerMarket
@testable import Businesses
@testable import Simulation

final class MoneyLoopMachineFinanceTests: XCTestCase {
    private func setup() throws -> (GameEngine, [Listing]) {
        var e = try MarketTestSupport.engine(country: "UK", seed: 7)
        e.update { s, _, _ in Ledger.move(&s, 50_000_000, why: "Test funds"); s.credit = 90 }
        let offers = e.state.marketWorld.market.listings.filter { $0.kind == .equipmentOrVehicle && $0.countryCode == "UK" && $0.unitPrice > 20_000 && $0.quantity == 1 }.sorted { $0.unitPrice < $1.unitPrice }
        XCTAssertFalse(offers.isEmpty)
        return (e, Array(offers.prefix(5)))
    }

    private func days(_ e: inout GameEngine, _ n: Int) { for _ in 0..<n { e.nextDay() } }

    func testMachineLeasedThenBoughtOutTheSameWeekCostsAtLeastItsValue() throws {
        let (base, offers) = try setup()
        var ran = 0
        for offer in offers {
            var e = base
            let ref = try XCTUnwrap(offer.assets.first)
            let a = MoneyLoop.book(e)
            guard !e.buyMachineFromMarket(listingID: offer.id, payment: .lease).isRefused else { continue }
            ran += 1
            MoneyLoop.noGain("lease of a \(MoneyLoop.money(offer.unitPrice)) machine", from: a, to: MoneyLoop.book(e))
            _ = e.buyOutLeasedMachine(ref)
            let b = MoneyLoop.book(e)
            XCTAssertLessThanOrEqual(b.worth, a.worth + MoneyLoop.tolerance, "machine listed at \(MoneyLoop.money(offer.unitPrice)): leased and bought out in the same week, cash fell \(MoneyLoop.money(a.cash - b.cash)), net worth rose \(MoneyLoop.money(b.worth - a.worth))")
        }
        XCTAssertGreaterThan(ran, 0, "no machine could be financed or leased, probe did not run")
    }

    func testMachineLeasedBoughtOutAndSoldAgainEarnsNoMore() throws {
        let (base, offers) = try setup()
        var ran = 0
        var control = base
        days(&control, 38)
        for offer in offers {
            var e = base
            let ref = try XCTUnwrap(offer.assets.first)
            let a = MoneyLoop.book(e)
            guard !e.buyMachineFromMarket(listingID: offer.id, payment: .lease).isRefused else { continue }
            ran += 1
            _ = e.buyOutLeasedMachine(ref)
            days(&e, 2)
            guard let band = e.marketReference(asset: ref), !e.listMachineForSale(asset: ref, unitPrice: band.referencePrice).isRefused else { continue }
            days(&e, 36)
            let got = e.state.cash - control.state.cash
            XCTAssertLessThanOrEqual(got, MoneyLoop.tolerance, "machine listed at \(MoneyLoop.money(offer.unitPrice)): leased, bought out, resold at \(MoneyLoop.money(band.referencePrice)); cash is \(MoneyLoop.money(got)) above a run that did nothing (start \(MoneyLoop.money(a.cash)))")
        }
        XCTAssertGreaterThan(ran, 0, "no machine could be financed or leased, probe did not run")
    }

    func testLeasedMachineCannotBeListedForSaleWhileTheLessorOwnsIt() throws {
        let (base, offers) = try setup()
        var ran = 0
        for offer in offers {
            var e = base
            let ref = try XCTUnwrap(offer.assets.first)
            guard !e.buyMachineFromMarket(listingID: offer.id, payment: .lease).isRefused else { continue }
            ran += 1
            days(&e, 2)
            guard let band = e.marketReference(asset: ref) else { continue }
            let r = e.listMachineForSale(asset: ref, unitPrice: band.referencePrice)
            XCTAssertTrue(r.isRefused, "a machine still on lease (listed at \(MoneyLoop.money(offer.unitPrice))) was put on the market: \(r)")
        }
        XCTAssertGreaterThan(ran, 0, "no machine could be financed or leased, probe did not run")
    }

    func testFinancedMachineLeavesNetWorthNoHigherAndGivingBackALeaseCostsMoney() throws {
        let (base, offers) = try setup()
        var ran = 0
        for offer in offers {
            var e = base
            let a = MoneyLoop.book(e)
            guard !e.buyMachineFromMarket(listingID: offer.id, payment: .finance).isRefused else { continue }
            ran += 1
            MoneyLoop.noGain("financed machine at \(MoneyLoop.money(offer.unitPrice))", from: a, to: MoneyLoop.book(e))
            var l = base
            let ref = try XCTUnwrap(offer.assets.first)
            guard !l.buyMachineFromMarket(listingID: offer.id, payment: .lease).isRefused else { continue }
            _ = l.giveBackLeasedMachine(ref)
            MoneyLoop.noGain("lease at \(MoneyLoop.money(offer.unitPrice)) given back at once", from: a, to: MoneyLoop.book(l))
        }
        XCTAssertGreaterThan(ran, 0, "no machine could be financed or leased, probe did not run")
    }

    func testLeaseBoughtOutTwiceChargesTwiceOrOnce() throws {
        let (base, offers) = try setup()
        var e = base
        let offer = try XCTUnwrap(offers.first)
        let ref = try XCTUnwrap(offer.assets.first)
        guard !e.buyMachineFromMarket(listingID: offer.id, payment: .lease).isRefused else { return XCTFail("lease refused") }
        XCTAssertTrue(e.buyOutLeasedMachine(ref))
        let a = MoneyLoop.book(e)
        XCTAssertFalse(e.buyOutLeasedMachine(ref))
        XCTAssertFalse(e.giveBackLeasedMachine(ref))
        XCTAssertEqual(MoneyLoop.book(e).cash, a.cash, accuracy: 0.01)
    }
}
