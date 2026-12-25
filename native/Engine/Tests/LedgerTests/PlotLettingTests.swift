import XCTest
import GameCore
import Finance
import Businesses
import Property
import PlayerMarket
@testable import SaveSystem
@testable import Simulation

final class PlotLettingTests: XCTestCase {
    private func game() throws -> GameEngine { try BuildTestSupport.engine() }

    private func buy(_ e: inout GameEngine, kind: BuildingKind = .house, district: String = "Riverside") throws -> AssetRef {
        try e.buyPlot(cityID: BuildTestSupport.cityID(e), district: district, intendedKind: kind).get()
    }

    private func read(_ e: GameEngine, _ plot: AssetRef, _ use: PlotUse) throws -> PlotUseRead {
        try XCTUnwrap(e.plotUses(plot).first { $0.use == use })
    }

    private func let_(_ e: inout GameEngine, _ plot: AssetRef, use: PlotUse = .parking, share: Double = 0.8) throws -> Double {
        let rent = try read(e, plot, use).fairRent * share
        try e.letPlot(plot, use: use, monthlyRent: rent).get()
        return rent
    }

    private func wait(_ e: inout GameEngine) {
        for _ in 0..<(70 * 7) where e.state.leases.isEmpty { e.nextDay() }
    }

    func testFairRentIsAShareOfThePlotsValueAYear() throws {
        var e = try game()
        let plot = try buy(&e)
        let value = try XCTUnwrap(e.buildPlot(plot.id)).value
        XCTAssertEqual(try read(e, plot, .parking).fairRent, value * 0.04 / 12, accuracy: 0.01)
        XCTAssertEqual(try read(e, plot, .storageYard).fairRent, value * 0.035 / 12, accuracy: 0.01)
        XCTAssertEqual(try read(e, plot, .grazing).fairRent, value * 0.02 / 12, accuracy: 0.01)
    }

    func testEachUseSuitsOnlyItsKindOfLand() throws {
        var e = try game()
        let town = try buy(&e)
        let field = try buy(&e, kind: .farm, district: "Outskirts")
        XCTAssertNil(try read(e, town, .parking).blocked)
        XCTAssertNil(try read(e, town, .storageYard).blocked)
        XCTAssertEqual(try read(e, town, .grazing).blocked, BuildRefusal.wrongPlotUse.message)
        XCTAssertNil(try read(e, field, .grazing).blocked)
        XCTAssertEqual(try read(e, field, .parking).blocked, BuildRefusal.wrongPlotUse.message)
        XCTAssertEqual(e.letPlot(town, use: .grazing, monthlyRent: 100).failure, .wrongPlotUse)
        XCTAssertEqual(e.letPlot(town, use: .parking, monthlyRent: try read(e, town, .parking).fairRent * 3).failure, .rentOutsideBand)
        XCTAssertNil(e.plotLetting(town))
    }

    func testAnOfferIsTakenByAGuestAndTheRentIsBooked() throws {
        var e = try game()
        let plot = try buy(&e)
        let rent = try let_(&e, plot)
        XCTAssertEqual(e.plotLetting(plot), PlotLetRead(use: .parking, monthlyRent: rent, state: .offered, tenantName: nil))
        XCTAssertEqual(e.myPlaceListings().map(\.kind), [.plotForRent])
        XCTAssertTrue(e.myMarketListings().isEmpty)
        wait(&e)
        let letting = try XCTUnwrap(e.plotLetting(plot))
        XCTAssertEqual(letting.state, .let)
        XCTAssertEqual(letting.monthlyRent, rent, accuracy: 0.01)
        XCTAssertNotNil(letting.tenantName)
        XCTAssertEqual(e.marketLeases().count, 1)
        let due = try XCTUnwrap(e.state.leases.first).nextRentDueDay
        let income = e.state.books.year["rev", default: 0]
        for _ in 0..<70 { e.nextDay() }
        let lease = try XCTUnwrap(e.state.leases.first)
        XCTAssertGreaterThan(lease.nextRentDueDay, due + 30)
        XCTAssertEqual(lease.missedPayments, 0)
        XCTAssertGreaterThanOrEqual(e.state.books.year["rev", default: 0], income + rent * 2 - 1)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testAnOverpricedOfferStaysOpen() throws {
        var e = try game()
        let plot = try buy(&e)
        let dear = try read(e, plot, .parking).fairRent * 1.9
        _ = try let_(&e, plot)
        e.update { s, _, _ in
            var world = s.marketWorld
            for i in world.market.listings.indices where world.market.listings[i].kind == .plotForRent { world.market.listings[i].unitPrice = dear }
            s.marketWorld = world
        }
        for _ in 0..<(30 * 7) { e.nextDay() }
        XCTAssertTrue(e.state.leases.isEmpty)
    }

    func testARentNoGuestCanPayIsNotOffered() throws {
        var e = try game()
        let plot = try buy(&e)
        let fair = try read(e, plot, .parking).fairRent
        XCTAssertEqual(e.letPlot(plot, use: .parking, monthlyRent: fair * 1.3).failure, .rentNobodyPays)
        XCTAssertNil(e.plotLetting(plot))
        let rule = try XCTUnwrap(e.guestRent(plot: plot, use: .parking))
        try e.letPlot(plot, use: .parking, monthlyRent: rule.highestRent).get()
    }

    func testTheRuleSaysWhatARentWillDo() {
        let rule = GuestRentRule(fairRent: 1000)
        XCTAssertEqual(rule.outlook(900), .soon)
        XCTAssertEqual(rule.outlook(1000), .fewWeeks)
        XCTAssertEqual(rule.outlook(1150), .slow)
        XCTAssertEqual(rule.outlook(1200), .never)
        XCTAssertEqual(rule.weeklyChance(900), 0.6, accuracy: 0.001)
        XCTAssertTrue(rule.takes(rule.highestRent, draw: GuestRentRule.highestDraw))
        XCTAssertFalse(rule.takes(rule.highestRent + 0.01, draw: GuestRentRule.highestDraw))
    }

    func testTheChanceOfALetInTwoWeeksIsGivenOutOfTen() {
        let rule = GuestRentRule(fairRent: 1000)
        XCTAssertEqual(rule.chanceOfTen(900, weeks: 2), 8)
        XCTAssertEqual(rule.chanceOfTen(1000, weeks: 2), 6)
        XCTAssertEqual(rule.chanceOfTen(1150, weeks: 2), 2)
        XCTAssertEqual(rule.chanceOfTen(1200, weeks: 2), 0)
        XCTAssertEqual(rule.chanceOfTen(900, weeks: 0), 0)
    }

    func testAnOfferedRentCanBeChangedAndAnOldDearOfferLowered() throws {
        var e = try game()
        let plot = try buy(&e)
        let fair = try read(e, plot, .parking).fairRent
        _ = try let_(&e, plot)
        XCTAssertEqual(e.changePlotRent(plot, monthlyRent: fair * 1.5).failure, .rentNobodyPays)
        try e.changePlotRent(plot, monthlyRent: fair).get()
        XCTAssertEqual(try XCTUnwrap(e.plotLetting(plot)).monthlyRent, fair, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(e.rentOffer(plot)).monthlyRent, fair, accuracy: 0.01)
        try e.endPlotLetting(plot).get()
        XCTAssertNil(e.rentOffer(plot))
    }

    func testAnOfferedOrLetPlotCannotBeBuiltOnSoldOrLetAgain() throws {
        var e = try game()
        let plot = try buy(&e)
        let value = try XCTUnwrap(e.buildPlot(plot.id)).value
        _ = try let_(&e, plot)
        for stage in ["offered", "let"] {
            if stage == "let" { wait(&e) }
            XCTAssertEqual(e.startBuild(plot: plot, kind: .house, floors: 1, mode: .selfManaged).failure, .plotLet, stage)
            XCTAssertEqual(e.startBuildRefusal(plot: plot, kind: .house, floors: 1, luxury: 1, mode: .projectManager), .plotLet, stage)
            XCTAssertEqual(e.quoteConstructionContract(plot: plot, kind: .house, floors: 1).failure, .build(.plotLet), stage)
            XCTAssertEqual(e.listPlotForSale(plot: plot, price: value), .refused(BuildRefusal.plotLet.message), stage)
            XCTAssertEqual(e.letPlot(plot, use: .storageYard, monthlyRent: value * 0.035 / 12).failure, .plotLet, stage)
            XCTAssertEqual(try read(e, plot, .storageYard).blocked, BuildRefusal.plotLet.message, stage)
        }
    }

    func testAPlotListedForSaleOrBeingBuiltOnCannotBeLet() throws {
        var e = try game()
        let listed = try buy(&e)
        XCTAssertFalse(e.listPlotForSale(plot: listed, price: try XCTUnwrap(e.buildPlot(listed.id)).value).isRefused)
        XCTAssertEqual(e.letPlot(listed, use: .parking, monthlyRent: try read(e, listed, .parking).fairRent).failure, .plotListedForSale)
        let busy = try buy(&e, district: "Old Town")
        _ = try e.startBuild(plot: busy, kind: .house, floors: 1, mode: .projectManager).get()
        XCTAssertEqual(e.letPlot(busy, use: .parking, monthlyRent: try read(e, busy, .parking).fairRent).failure, .plotBusy)
    }

    func testEndingALettingTakesFourWeeksWithRentAndThenThePlotIsFree() throws {
        var e = try game()
        let plot = try buy(&e)
        let rent = try let_(&e, plot)
        wait(&e)
        try e.endPlotLetting(plot).get()
        XCTAssertEqual(try XCTUnwrap(e.plotLetting(plot)).state, .ending(weeksLeft: 4))
        XCTAssertEqual(e.endPlotLetting(plot).failure, .lettingAlreadyEnding)
        XCTAssertEqual(e.startBuild(plot: plot, kind: .house, floors: 1, mode: .selfManaged).failure, .plotLet)
        let income = e.state.books.year["rev", default: 0]
        for _ in 0..<21 { e.nextDay() }
        XCTAssertNotNil(e.plotLetting(plot))
        for _ in 0..<14 { e.nextDay() }
        XCTAssertNil(e.plotLetting(plot))
        XCTAssertTrue(e.state.leases.isEmpty)
        XCTAssertGreaterThanOrEqual(e.state.books.year["rev", default: 0], income + rent - 1)
        XCTAssertNil(try read(e, plot, .parking).blocked)
        _ = try e.startBuild(plot: plot, kind: .house, floors: 1, mode: .projectManager).get()
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testAnOfferNobodyTookIsWithdrawnAtOnce() throws {
        var e = try game()
        let plot = try buy(&e)
        XCTAssertEqual(e.endPlotLetting(plot).failure, .plotNotLet)
        _ = try let_(&e, plot)
        try e.endPlotLetting(plot).get()
        XCTAssertNil(e.plotLetting(plot))
        XCTAssertTrue(e.myPlaceListings().isEmpty)
        XCTAssertNil(try read(e, plot, .parking).blocked)
    }

    func testAFrozenPlotCannotBeLetButAPlotStillBeingPaidForCan() throws {
        var e = try game()
        let id = try e.signPlotContract(cityID: BuildTestSupport.cityID(e), district: "Centre", intendedKind: .shop).get()
        let plot = try XCTUnwrap(e.state.paymentContract(id)?.assets.first)
        var paid = e
        _ = try let_(&paid, plot)
        e.update { s, _, _ in
            Ledger.set(&s, to: 0)
            for _ in 0...PaymentContractTuning.graceDays {
                s.day += 1
                if s.day > 6 { s.day = 0; s.week += 1 }
                ContractPayments.collectDay(&s)
            }
        }
        XCTAssertEqual(e.letPlot(plot, use: .parking, monthlyRent: try read(e, plot, .parking).fairRent).failure, .assetFrozen)
        XCTAssertEqual(try read(e, plot, .parking).blocked, BuildRefusal.assetFrozen.message)
    }

    func testLettingsSurviveASaveAndASaveWithoutThemLoadsUnchanged() throws {
        var e = try game()
        let plot = try buy(&e)
        let (store, dir) = try SaveVersionTests.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        try store.save(e.state, summary: store.summary(of: e.state, trades: try TradeCatalog.bundled()))
        let untouched = try store.load()
        XCTAssertEqual(untouched, e.state)
        XCTAssertNil(GameEngine(state: untouched, data: e.data, events: e.events, marketing: e.marketing).plotLetting(plot))

        let rent = try let_(&e, plot)
        wait(&e)
        try e.endPlotLetting(plot).get()
        try store.save(e.state, summary: store.summary(of: e.state, trades: try TradeCatalog.bundled()))
        let loaded = GameEngine(state: try store.load(), data: e.data, events: e.events, marketing: e.marketing)
        XCTAssertEqual(loaded.plotLetting(plot), e.plotLetting(plot))
        XCTAssertEqual(try XCTUnwrap(loaded.plotLetting(plot)).monthlyRent, rent, accuracy: 0.01)
        XCTAssertEqual(loaded.state.leases, e.state.leases)
    }

    func testThePropertyMapListsEverythingOnceAndItsTotalsMatch() throws {
        var e = try game()
        let empty = try buy(&e, district: "Riverside")
        let offered = try buy(&e, district: "Old Town")
        _ = try let_(&e, offered)
        let lettable = try buy(&e)
        _ = try let_(&e, lettable, use: .storageYard)
        wait(&e)
        let building = BuildTestSupport.addBuilding(&e, kind: .apartments, floors: 3)
        let site = try buy(&e, district: "Outskirts")
        _ = try e.startBuild(plot: site, kind: .house, floors: 2, mode: .projectManager).get()
        let contract = try e.signPlotContract(cityID: BuildTestSupport.cityID(e), district: "Centre", intendedKind: .shop).get()
        let bought = try XCTUnwrap(e.state.paymentContract(contract)?.assets.first)
        var premises = AssetRef(kind: .building, id: 0)
        e.update { s, _, _ in premises = s.addHolding(.building, owner: s.playerOwner, detail: ["pk": "shop", "m2": 40, "value": 2_000_000, "cc": "NO", "city": "oslo"]) }

        let map = e.propertyMap()
        let refs = map.items.map(\.ref)
        XCTAssertEqual(refs.count, Set(refs).count)
        XCTAssertEqual(Set(refs), Set(e.state.holdings.held(by: e.state.playerOwner, kind: .plot).map(\.ref) + e.state.holdings.held(by: e.state.playerOwner, kind: .building).map(\.ref)))
        XCTAssertEqual(Set(refs), [empty, offered, lettable, building, site, bought, premises])
        XCTAssertEqual(map.cities.first?.id, e.state.player.cityID)
        XCTAssertTrue(map.cities.contains { $0.countryCode == "NO" })

        func item(_ ref: AssetRef) throws -> PropertyItemRead { try XCTUnwrap(map.items.first { $0.ref == ref }) }
        XCTAssertEqual(try item(empty).status, .emptyPlot)
        XCTAssertEqual(try item(building).status, .empty)
        let leasedPlots = Set(e.state.leases.map(\.building))
        for plot in [offered, lettable] {
            let use = try XCTUnwrap(e.plotLetting(plot)).use
            XCTAssertEqual(try item(plot).status, leasedPlots.contains(plot) ? .plotLet(use) : .emptyPlot)
        }
        guard case .building(_, let weeks) = try item(site).status else { return XCTFail("no project") }
        XCTAssertGreaterThan(weeks, 0)
        XCTAssertEqual(try item(site).floors, 2)
        XCTAssertNotNil(try item(site).projectID)

        let overview = e.buildOverview()
        let plotValue = overview.plots.reduce(0) { $0 + $1.value }
        let buildingValue = overview.buildings.reduce(0) { $0 + $1.value }
        XCTAssertEqual(map.totalValue, plotValue + buildingValue + 2_000_000, accuracy: 0.01)
        let leased = e.state.leases.reduce(0) { $0 + $1.monthlyRent }
        XCTAssertGreaterThan(leased, 0)
        XCTAssertEqual(map.monthlyRent, leased + overview.buildings.reduce(0) { $0 + $1.monthlyRent }, accuracy: 0.01)
        XCTAssertEqual(map.dailyPayments, try XCTUnwrap(e.state.paymentContract(contract)).dailyPayment)
    }
}
