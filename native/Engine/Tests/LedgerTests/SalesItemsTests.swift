import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Simulation

private extension GameEngine {
    mutating func week() { for _ in 0..<7 { _ = nextDay() } }
}

final class SalesItemsTests: XCTestCase {
    func engine(_ trade: String = "bakery", weeks: Int = 3, opened: Bool = false) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 7)
        e.update { s, _, _ in Ledger.move(&s, 60_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { throw SetupFailure("could not start") }
        e.update { s, d, _ in
            if let i = s.companyIndex(id), let bd = d.catalog[s.companies[i].type] { SalesItems.offerEverything(&s, companyIndex: i, bd) }
        }
        for _ in 0..<weeks { e.week() }
        if opened {
            var extra = 0
            while e.state.company(id)?.status != .open, extra < 40 { e.week(); extra += 1 }
            XCTAssertEqual(e.state.company(id)?.status, .open, "\(trade) should have opened")
        }
        return (e, id)
    }

    func testNamesAreCompanySpecificAndStable() throws {
        let (e, id) = try engine(weeks: 0)
        let items = e.salesItems(companyID: id)
        XCTAssertGreaterThanOrEqual(items.count, 3)
        let first = e.state.company(id)!.name.split(separator: " ").first.map(String.init)!
        XCTAssertTrue(items.allSatisfy { $0.name.hasPrefix(first) })
        XCTAssertTrue(items.contains { $0.name.contains("sourdough") })
        XCTAssertEqual(items.map { $0.name }, e.salesItems(companyID: id).map { $0.name })
        XCTAssertEqual(items.reduce(0.0) { $0 + $1.revenueWeight }, 1, accuracy: 1e-9)
        XCTAssertFalse(items[0].isService)
    }

    func testServiceTradesNameWhatTheySell() throws {
        let filler = ["standard service", "extended service", "premium service"]
        let data = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 7).data
        for bd in ["tutor", "carclean", "photo", "handy", "cleaning", "mktg", "law", "acctfirm", "staffing", "drivsk", "physio", "estate", "pets",
                   "carrepair", "dental", "gamestudio", "security", "travel", "insbroker", "finbroker", "optician", "vet"].compactMap({ data.catalog[$0] }) {
            let names = SalesItems.tradeNouns[bd.id]?.map { $0.0 } ?? []
            XCTAssertEqual(names.count, 3, bd.id)
            XCTAssertTrue(Set(names).isDisjoint(with: filler), bd.id)
        }
        let (e, id) = try engine("tutor", weeks: 0)
        XCTAssertTrue(e.salesItems(companyID: id).contains { $0.name.hasSuffix(" one-to-one lesson") })
    }

    func testOldSavesWithFillerNamesAreRenamed() throws {
        var (e, id) = try engine("tutor", weeks: 0)
        let before = e.salesItems(companyID: id)
        e.update { s, d, _ in
            guard let i = s.companyIndex(id), let bd = d.catalog[s.companies[i].type] else { return }
            var old = SalesItems.defaults(s.companies[i], bd)
            for (k, noun) in ["standard service", "extended service", "premium service"].enumerated() { old[k].name = "Fjordlund " + noun }
            SalesItems.store(&s, i, old)
        }
        let after = e.salesItems(companyID: id)
        XCTAssertEqual(after.map { $0.name }, ["Fjordlund one-to-one lesson", "Fjordlund group class", "Fjordlund exam course"])
        XCTAssertEqual(after.map { $0.id }, before.map { $0.id })
        XCTAssertEqual(after.map { $0.price }, before.map { $0.price })
    }

    func testBoughtInHoursAreMarkedAsServicesInTheStockOutlook() throws {
        let (e, id) = try engine("tutor", weeks: 3)
        let hours = e.supplierGoods(companyID: id).filter { $0.isService && $0.weeklyUnits > 0 }
        XCTAssertFalse(hours.isEmpty)
        let rows = e.stockOutlook(companyID: id, supplies: true).filter { $0.kind == .supply }
        XCTAssertEqual(Set(rows.filter { $0.isService }.map { $0.id }), Set(hours.map { "supply." + $0.good.rawValue }))
    }

    func testDefaultsAreRevenueNeutral() throws {
        let (e, id) = try engine("estate", weeks: 12)
        let co = e.state.company(id)!, bd = e.data.catalog[co.type]!
        XCTAssertEqual(SalesItems.demandFactor(co), 1)
        XCTAssertEqual(SalesItems.ticketFactor(co), 1)
        let w = World(state: e.state, data: e.data)
        XCTAssertEqual(Pricing.ticket(co, bd, w), Pricing.ticket(co, bd, w, withItems: false))
        var b = e
        let it = b.salesItems(companyID: id)[0]
        XCTAssertEqual(b.setItemPrice(companyID: id, itemID: it.id, price: it.marketPrice), .applied)
        XCTAssertEqual(SalesItems.demandFactor(b.state.company(id)!), 1)
        XCTAssertEqual(SalesItems.ticketFactor(b.state.company(id)!), 1)
        XCTAssertEqual(b.addSalesItem(companyID: id, name: "Maple loaf box", isService: false), .applied)
        let list = b.salesItems(companyID: id)
        XCTAssertEqual(list.reduce(0.0) { $0 + $1.revenueWeight }, 1, accuracy: 1e-9)
        XCTAssertEqual(SalesItems.ticketFactor(b.state.company(id)!), 1)
        XCTAssertTrue(b.addSalesItem(companyID: id, name: "maple LOAF box", isService: false).isRefused)
    }

    func testLowerPriceRaisesUnitsAndHigherLowers() throws {
        let (e, id) = try engine(opened: true)
        let it = e.salesItems(companyID: id)[0]
        let cheap = e.itemForecast(companyID: id, itemID: it.id, price: it.marketPrice * 0.8, discountPercent: 0)
        let dear = e.itemForecast(companyID: id, itemID: it.id, price: it.marketPrice * 1.2, discountPercent: 0)
        let same = e.itemForecast(companyID: id, itemID: it.id, price: it.marketPrice, discountPercent: 0)
        XCTAssertGreaterThan(cheap.units, same.units)
        XCTAssertLessThan(dear.units, same.units)
        XCTAssertGreaterThan(cheap.demandChange, 0)
        XCTAssertLessThan(dear.demandChange, 0)
        XCTAssertEqual(same.demandChange, 0, accuracy: 1e-12)
        XCTAssertEqual(same.profitChange, 0, accuracy: 1e-6)
        let sh = SalesItems.shape(e.state.company(id)!, e.data.catalog[e.state.company(id)!.type]!, World(state: e.state, data: e.data))
        XCTAssertEqual(cheap.demandChange, SalesItems.demandMultiplier(priceRatio: 0.8, shape: sh) - 1, accuracy: 1e-9)
        var b = e
        XCTAssertEqual(b.setItemPrice(companyID: id, itemID: it.id, price: it.marketPrice * 0.8), .applied)
        XCTAssertGreaterThan(b.salesItems(companyID: id)[0].demandChange, 0)
        XCTAssertGreaterThan(Pricing.demandEffect(b.state.company(id)!, e.data.catalog["bakery"]!, World(state: b.state, data: b.data)),
                             Pricing.demandEffect(e.state.company(id)!, e.data.catalog["bakery"]!, World(state: e.state, data: e.data)))
        XCTAssertTrue(b.setItemPrice(companyID: id, itemID: it.id, price: it.marketPrice * 20).isRefused)
    }

    func testUnroundedPriceIsKeptAndDiscountExpires() throws {
        var (e, id) = try engine(opened: true)
        let it = e.salesItems(companyID: id)[0]
        let p = it.marketPrice * 1.0371234567
        XCTAssertEqual(e.setItemPrice(companyID: id, itemID: it.id, price: p), .applied)
        XCTAssertEqual(e.salesItems(companyID: id)[0].price, p, accuracy: 1e-9)
        XCTAssertEqual(e.setItemDiscount(companyID: id, itemID: it.id, percent: 10, weeks: 2), .applied)
        var row = e.salesItems(companyID: id)[0]
        XCTAssertEqual(row.discountPercent, 10)
        XCTAssertEqual(row.discountWeeksLeft, 2)
        XCTAssertGreaterThan(row.demandChange, 0)
        XCTAssertTrue(e.setItemDiscount(companyID: id, itemID: it.id, percent: 90, weeks: 2).isRefused)
        e.week()
        XCTAssertEqual(e.salesItems(companyID: id)[0].discountWeeksLeft, 1)
        e.week()
        row = e.salesItems(companyID: id)[0]
        XCTAssertEqual(row.discountWeeksLeft, 0)
        XCTAssertEqual(row.discountPercent, 0)
        XCTAssertEqual(row.price / row.marketPrice, p / it.marketPrice, accuracy: 1e-6, "the price follows the market as a share")
    }

    func testSaveReloadAndDeterminism() throws {
        var (a, id) = try engine(opened: true)
        var b = a
        let it = a.salesItems(companyID: id)[1]
        for k in 0..<2 {
            var x = k == 0 ? a : b
            x.setItemPrice(companyID: id, itemID: it.id, price: it.marketPrice * 0.9)
            x.setItemDiscount(companyID: id, itemID: it.id, percent: 15, weeks: 3)
            if k == 0 { a = x } else { b = x }
        }
        let bytes = try JSONEncoder().encode(a.state)
        let loaded = try JSONDecoder().decode(GameState.self, from: bytes)
        XCTAssertTrue(loaded == a.state)
        let (data, events, marketing) = try GameEngine.loadResources()
        var c = GameEngine(state: loaded, data: data, events: events, marketing: marketing)
        for _ in 0..<4 { a.week(); b.week(); c.week() }
        XCTAssertTrue(a.state == b.state, "same inputs, same game")
        XCTAssertTrue(a.state == c.state, "reloaded game plays on the same")
        XCTAssertEqual(a.salesItems(companyID: id), c.salesItems(companyID: id))
    }



    func testPriceCeilingIsRealistic() throws {
        let (e, id) = try engine("estate", weeks: 2, opened: true)
        let it = e.salesItems(companyID: id)[0]
        var b = e
        let ceiling = e.itemPriceRange(companyID: id).upperBound
        XCTAssertTrue(b.setItemPrice(companyID: id, itemID: it.id, price: it.marketPrice * 2.5).isRefused, "2.5x the market is above the ceiling")
        XCTAssertTrue(b.setItemPrice(companyID: id, itemID: it.id, price: it.marketPrice * 0.1).isRefused)
        XCTAssertEqual(b.setItemPrice(companyID: id, itemID: it.id, price: it.marketPrice * ceiling), .applied)
        XCTAssertLessThanOrEqual(ceiling, SalesItems.ratioRange.upperBound)
        let top = b.itemForecast(companyID: id, itemID: it.id, price: it.marketPrice * ceiling, discountPercent: 0)
        let wild = b.itemForecast(companyID: id, itemID: it.id, price: it.marketPrice * 50, discountPercent: 0)
        XCTAssertEqual(wild.units, top.units, accuracy: 1e-9)
    }

    func testPriceSetterIsOwnerUnlessSomeoneIsHired() throws {
        let (e, id) = try engine("estate", weeks: 1, opened: true)
        XCTAssertTrue(e.salesItems(companyID: id).allSatisfy { $0.priceSetter.isOwner })
        var b = e
        b.update { s, _, _ in
            let i = s.companyIndex(id)!
            var m = StaffMember(raw: [:]); m.id = 9_999; m.role = NewItemOptions.advisorRole
            s[staffAt: i] = s[staffAt: i] + [m]
        }
        XCTAssertTrue(b.salesItems(companyID: id).allSatisfy { $0.priceSetter == .advisor })
        let it = b.salesItems(companyID: id)[0]
        XCTAssertEqual(b.setItemPrice(companyID: id, itemID: it.id, price: it.marketPrice * 1.1), .applied)
        XCTAssertEqual(b.salesItems(companyID: id).first { $0.id == it.id }?.price ?? 0, it.marketPrice * 1.1, accuracy: 1e-6)
    }

    func testOwnerTakesPricesBackFromAHelperAndCanHandThemBack() throws {
        var (e, id) = try engine("estate", weeks: 1, opened: true)
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            var m = StaffMember(raw: [:]); m.id = 9_998; m.role = NewItemOptions.advisorRole
            s[staffAt: i] = s[staffAt: i] + [m]
        }
        XCTAssertEqual(e.priceHelper(companyID: id), .advisor)
        XCTAssertTrue(e.handPricesBack(companyID: id).isRefused, "nothing to hand back yet")
        let it = e.salesItems(companyID: id)[0]
        XCTAssertEqual(e.setItemPrice(companyID: id, itemID: it.id, price: it.marketPrice * 1.1), .applied)
        XCTAssertTrue(e.salesItems(companyID: id).allSatisfy { $0.priceSetter.isOwner }, "a hand-set price makes the owner the price setter")
        XCTAssertEqual(e.handPricesBack(companyID: id), .applied)
        XCTAssertTrue(e.salesItems(companyID: id).allSatisfy { $0.priceSetter == .advisor })
    }

    func testPriceCeilingVariesByTrade() throws {
        let e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 7)
        let cat = e.data.catalog
        let bakery = try XCTUnwrap(cat["bakery"]), cons = try XCTUnwrap(cat["cons"])
        XCTAssertLessThan(SalesItems.ceiling(for: bakery), SalesItems.priceCeiling)
        XCTAssertGreaterThan(SalesItems.ceiling(for: cons), SalesItems.priceCeiling)
        XCTAssertGreaterThan(SalesItems.ceiling(for: cons), SalesItems.ceiling(for: bakery))
        XCTAssertEqual(SalesItems.range(for: bakery).lowerBound, SalesItems.priceFloor)
        for id in ["bakery", "cafe", "cons", "hotel", "estate", "taxi"] {
            guard let bd = cat[id] else { continue }
            let c = SalesItems.ceiling(for: bd)
            XCTAssertGreaterThan(c, 1)
            XCTAssertLessThanOrEqual(c, SalesItems.ratioRange.upperBound)
        }
    }

    func testSetItemPriceUsesTheTradeCeiling() throws {
        let (e, id) = try engine("bakery", weeks: 2, opened: true)
        let ceiling = e.itemPriceRange(companyID: id).upperBound
        XCTAssertEqual(ceiling, SalesItems.ceiling(for: e.data.catalog["bakery"]!))
        let it = e.salesItems(companyID: id)[0]
        XCTAssertEqual(it.priceCeiling, ceiling)
        XCTAssertEqual(it.maxPrice, it.marketPrice * ceiling, accuracy: 1e-9)
        var b = e
        XCTAssertTrue(b.setItemPrice(companyID: id, itemID: it.id, price: it.marketPrice * (ceiling + 0.05)).isRefused)
        XCTAssertEqual(b.setItemPrice(companyID: id, itemID: it.id, price: it.marketPrice * ceiling), .applied)
        let top = b.itemForecast(companyID: id, itemID: it.id, price: it.marketPrice * ceiling, discountPercent: 0)
        let wild = b.itemForecast(companyID: id, itemID: it.id, price: it.marketPrice * 9, discountPercent: 0)
        XCTAssertEqual(wild.units, top.units, accuracy: 1e-9)
    }
}
