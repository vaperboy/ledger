import Countries
import XCTest
import GameCore
import Property
@testable import Simulation
@testable import Ledger

final class SupplierListModelTests: XCTestCase {
    func testOwnCompaniesComeFirstGovernmentLast() {
        let sources: [SupplierSourceKind] = [.government, .otherPlayer, .ownCompany, .otherPlayer]
        let ranked: [Int] = sources.map(SupplierListModel.rank).sorted()
        XCTAssertEqual(ranked, [0, 1, 1, 2])
        XCTAssertLessThan(SupplierListModel.rank(.ownCompany), SupplierListModel.rank(.otherPlayer))
        XCTAssertLessThan(SupplierListModel.rank(.otherPlayer), SupplierListModel.rank(.government))
    }

    func testTags() {
        XCTAssertEqual(SupplierListModel.tag(.ownCompany), "Your company")
        XCTAssertNil(SupplierListModel.tag(.government), "the word Government is not repeated under the name")
        XCTAssertNil(SupplierListModel.tag(.otherPlayer))
    }

    func testStarsScaleAndClamp() {
        XCTAssertEqual(SupplierListModel.stars(quality: 1), 5)
        XCTAssertEqual(SupplierListModel.stars(quality: 0.5), 2.5)
        XCTAssertEqual(SupplierListModel.stars(quality: 2), 5)
        XCTAssertEqual(SupplierListModel.stars(quality: -1), 0)
    }

    func testNoticeAndButtonLabels() {
        XCTAssertEqual(SupplierListModel.noticeLine(weeks: 1), "Contract ends in 1 week")
        XCTAssertEqual(SupplierListModel.noticeLine(weeks: 3), "Contract ends in 3 weeks")
        XCTAssertEqual(SupplierListModel.noticeLine(weeks: 0), "Contract ends this week")
        XCTAssertEqual(SupplierListModel.buyLabel("Cakes", isFull: false), "Buy cakes here")
        XCTAssertEqual(SupplierListModel.buyLabel("Cakes", isFull: true), "Full")
        XCTAssertEqual(SupplierListModel.perUnit("kg"), "a kg")
        XCTAssertEqual(SupplierListModel.perUnit("pcs"), "each")
        XCTAssertEqual(SupplierListModel.perUnit(""), "each")
    }

    func testProfileTexts() {
        XCTAssertEqual(SupplierListModel.ageText(establishedWeek: 0, week: 104), "2 years old")
        XCTAssertEqual(SupplierListModel.ageText(establishedWeek: 0, week: 52), "1 year old")
        XCTAssertEqual(SupplierListModel.ageText(establishedWeek: nil, week: 52), "")
        XCTAssertEqual(SupplierListModel.reliabilityText(nil), "No deliveries yet")
        XCTAssertEqual(SupplierListModel.reliabilityText(0.956), "96% on time")
        XCTAssertEqual(SupplierListModel.clientsText(count: 3, limit: 8), "3 of 8")
        XCTAssertEqual(SupplierListModel.clientsText(count: 3, limit: nil), "3")
    }

    func testEngineOffersOrderedAndGovernmentLast() throws {
        let e = try GameEngine.showcase(wealthy: true)
        for co in e.state.liveCompanies {
            for row in e.supplierGoods(companyID: co.id) {
                let offers = e.supplierOffers(companyID: co.id, good: row.good)
                let ranks: [Int] = SupplierListModel.ordered(offers).map { SupplierListModel.rank($0.source) }
                XCTAssertEqual(ranks, ranks.sorted(), co.name)
            }
        }
    }
}

final class SupplierNeedOrderTests: XCTestCase {
    func testAPriceIsComparedWithTheAverage() {
        XCTAssertEqual(SupplierListModel.comparison(9, average: 10), "10% below average")
        XCTAssertEqual(SupplierListModel.comparison(11, average: 10), "10% above average")
        XCTAssertEqual(SupplierListModel.comparison(10, average: 10), "Average price")
        XCTAssertNil(SupplierListModel.comparison(10, average: nil))
    }
}

final class SupplierPageFaultTests: XCTestCase {
    private func engine() throws -> GameEngine { try GameEngine.showcase(wealthy: true) }

    private func someOffer(_ e: GameEngine) throws -> SupplierOffer {
        for co in e.state.liveCompanies {
            for row in e.supplierGoods(companyID: co.id) {
                if let offer = e.supplierOffers(companyID: co.id, good: row.good).first { return offer }
            }
        }
        throw XCTSkip("no offer in the showcase")
    }

    private func model(_ offer: SupplierOffer, service: Bool, place: String?, e: GameEngine) throws -> SupplierRowModel {
        var o = offer
        o.isService = service
        o.reliability = 1
        return try XCTUnwrap(SupplierListModel.rows(offers: [o], current: nil, cur: DeliveryMoney.home(e), places: place.map { [o.sellerID: $0] } ?? [:]).first)
    }

    func testHoursAreNeverSortedByDistance() {
        XCTAssertEqual(SupplierSort.offered(isService: true), [.reliability, .price])
        XCTAssertEqual(SupplierSort.offered(isService: false), SupplierSort.allCases)
    }

    func testAPriceIsShownEachWhenTheWeeklyOrderIsSmallerThanThePack() throws {
        XCTAssertEqual(SupplierListModel.shownUnits(weekly: 2, pack: 10), 1)
        XCTAssertEqual(SupplierListModel.shownUnits(weekly: 40, pack: 10), 10)
        let e = try engine()
        var o = try someOffer(e)
        o.priceAfterGroup = 43.6
        o.packUnits = 10
        o.packName = "10 pcs"
        o.weeklyOrder = 2
        let cur = DeliveryMoney.home(e)
        XCTAssertEqual(SupplierListModel.rowPrice(o, cur), SupplierWords.money(43.6, cur))
        XCTAssertEqual(SupplierListModel.priceText(o, cur), SupplierWords.money(43.6, cur) + " each")
        o.weeklyOrder = 40
        XCTAssertEqual(SupplierListModel.rowPrice(o, cur), SupplierWords.money(436, cur), "the pack is named once, in the header")
    }

    private func page(_ offers: [SupplierOffer], signed: String?, e: GameEngine, place: String? = nil) throws -> SupplierPage {
        var row: SupplierGoodRow?
        for co in e.state.liveCompanies where row == nil { row = e.supplierGoods(companyID: co.id).first { !$0.contracts.isEmpty } }
        var need = try XCTUnwrap(row)
        need.contracts = signed == nil ? [] : [need.contracts[0]]
        if let signed { need.contracts[0].sellerID = signed }
        var lines: [String: String] = [:]
        if let place { for o in offers { lines[o.sellerID] = place } }
        return SupplierPage(companyName: "A", currency: DeliveryMoney.home(e), row: need, offers: offers,
                            places: SupplierPlacesSummary(lines: lines),
                            line: nil, byHand: true)
    }

    func testADearerSupplierIsPointedOutWithTheCheaperOne() throws {
        let e = try engine()
        var mine = try someOffer(e)
        mine.sellerID = "mine"
        mine.priceAfterGroup = 675
        mine.listedPrice = 675
        mine.isFull = false
        var cheap = mine
        cheap.sellerID = "cheap"
        cheap.priceAfterGroup = 436
        var full = cheap
        full.sellerID = "full"
        full.priceAfterGroup = 100
        full.isFull = true
        var dear = mine
        dear.sellerID = "dear"
        dear.priceAfterGroup = 900
        XCTAssertEqual(try page([mine, cheap, full, dear], signed: "mine", e: e).standing.title, "One seller asks less.")
        XCTAssertEqual(try page([mine, full, dear], signed: "mine", e: e).standing.title, "You have the cheapest seller.")
        XCTAssertEqual(try page([mine, cheap], signed: "mine", e: e).standing.title, "You pay the most.")
    }

    func testTheHeadlineNamesTheOneMissingGood() throws {
        let e = try engine()
        XCTAssertEqual(try page([someOffer(e)], signed: nil, e: e).standing.title, "Pick a seller.")
        XCTAssertEqual(try page([someOffer(e)], signed: nil, e: e).standing.detail, "Nobody brings this yet.")
    }

    func testTheScreenIsToldWhenAnotherSupplierIsCheaper() throws {
        var e = try engine()
        for co in e.state.liveCompanies {
            for row in e.supplierGoods(companyID: co.id) {
                let offers = e.supplierOffers(companyID: co.id, good: row.good).filter { !$0.isFull && $0.listedPrice > 0 }.sorted { $0.priceAfterGroup < $1.priceAfterGroup }
                guard let best = offers.first, let dearest = offers.last, dearest.priceAfterGroup > best.priceAfterGroup + 1,
                      case .signed = e.supplierChoose(companyID: co.id, good: row.good, sellerID: dearest.sellerID) else { continue }
                let now = e.supplierOffers(companyID: co.id, good: row.good)
                XCTAssertNotEqual(try page(now, signed: dearest.sellerID, e: e).standing.title, "You have the cheapest seller.")
                return
            }
        }
        throw XCTSkip("no good in the showcase has two prices")
    }

    func testGoodsShowOneShortFact() throws {
        let e = try engine()
        var o = try someOffer(e)
        o.isService = false
        o.source = .government
        let shown = try page([o], signed: nil, e: e, place: "Bergen harbour, 2.1 km")
        XCTAssertEqual(shown.title(o), "Bergen harbour")
        XCTAssertTrue(shown.about(o).contains("2.1 km"))
    }

    func testHoursShowNoHarbourAndNoDistance() throws {
        let e = try engine()
        var o = try someOffer(e)
        o.isService = true
        o.source = .government
        let shown = try page([o], signed: nil, e: e, place: "Harbour and industry, 2.1 km")
        XCTAssertEqual(shown.title(o), o.sellerName)
        XCTAssertEqual(shown.about(o), "Government")
    }

    func testGovernmentSellersAreToldApartByTheirPicture() {
        let sellers: [String] = ["a", "b", "c"]
        XCTAssertEqual(Set(sellers.map { SupplierPage.harbourArt($0, among: sellers) }).count, 3)
    }

    func testTheHeaderSaysWhatItsFigureIs() {
        XCTAssertEqual(SupplierPage.averageLabel(1, unit: "h"), "average for 1 hour")
    }

    func testTheContractSaysWhatAndHowMuchInOneLine() throws {
        XCTAssertEqual(SupplierListModel.amountWords(2, unit: "h"), "2 hours")
        let more: String = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Ledger/Features/Suppliers/SupplierMoreScreen.swift"), encoding: .utf8)
        for part in ["\\(c.unitsPerWeek) a week", "c.priceAfterGroup * Double(shown)", "SupplierListModel.coverageLine(c.coverage)", "group discount"] {
            XCTAssertTrue(more.contains(part), part)
        }
    }

    func testAContractThatCoversOnlyPartSaysSo() {
        XCTAssertNil(SupplierListModel.coverageLine(1))
        XCTAssertEqual(SupplierListModel.coverageLine(0.5), "Covers 50% of the weekly need")
    }

    func testImportsSayWhatTheyCostInQuality() throws {
        let e = try engine()
        var reads: [LocalImportRead] = []
        for co in e.state.liveCompanies {
            reads += e.supplierGoods(companyID: co.id).compactMap { e.localImport(companyID: co.id, good: $0.good) }
        }
        var read = try XCTUnwrap(reads.first)
        read.importSellerID = "mine"
        read.qualityLoss = 6
        XCTAssertEqual(SupplierListModel.qualityLine(read, sellerID: "mine"), "Imports lower your quality by 6 points")
        XCTAssertNil(SupplierListModel.qualityLine(read, sellerID: "cheap"))
    }

    func testASellerInYourOwnTownSortsAsNearest() {
        let site = CitySite(countryCode: "NO", cityID: "bergen", cityName: "Bergen", placeID: nil, address: nil, area: nil)
        let haul = SupplierHaul(sellerID: "s", from: site, to: site, port: .harbour, range: .sameCity, metres: nil, mode: .road, days: 1, shippingPerUnit: 0)
        XCTAssertEqual(SupplierPlacesSummary.sortMetres(haul), 0)
        XCTAssertEqual(SupplierPlacesSummary.line(haul), "Bergen harbour, in your city")
    }

    func testMonthlyTotalsHaveNoDecimals() throws {
        let cur = DeliveryMoney.home(try engine())
        XCTAssertFalse(DeliveryMoney.total(64.57 * cur.rate, cur).contains(","), "a total of 10 or more has no decimals")
        XCTAssertFalse(DeliveryMoney.total(64.57 * cur.rate, cur).contains(".57"))
    }

    @MainActor
    func testAWarehouseSaverNamesItsGoods() {
        XCTAssertEqual(WarehouseScreen.goodsLine(["fabric"]), "Fabric")
        XCTAssertEqual(WarehouseScreen.goodsLine(["furniture", "paper", "office goods"]), "Furniture, paper and office goods")
    }

    @MainActor
    func testAWarehouseSaverNamesTwoGoodsAndCountsTheRest() {
        XCTAssertEqual(WarehouseScreen.goodsLine(["fabric", "cars", "paper", "glass", "soap"]), "Fabric, cars and 3 more")
    }

    func testOnlyASignedOutPlayerIsToldToSignIn() {
        XCTAssertEqual(GoodsDealsStore.problem(OnlineError.notSignedIn), .signIn)
        XCTAssertEqual(GoodsDealsStore.problem(OnlineError.notAvailable), .missing)
        XCTAssertEqual(GoodsDealsStore.problem(OnlineError.timedOut), .failed)
        XCTAssertFalse(ServerFeatureProblem.failed.line.contains("Sign in"))
    }

    @MainActor func testAStandardWarehouseCanBeDrawnForAPlayerWithoutOne() {
        XCTAssertNotNil(WarehouseScreen.standardArt(country: "NO"))
    }

    @MainActor func testAHarbourSiteOpensItsCityOnTheMap() {
        XCTAssertEqual(BuildRootScreen.placeCity("city:NO.oslo.1.4.0.2"), "oslo")
        XCTAssertNil(BuildRootScreen.placeCity("412"))
    }
}

final class SupplierPageSourceTests: XCTestCase {
    private func source(_ name: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger/Features/Suppliers")
        return try String(contentsOf: root.appendingPathComponent(name), encoding: .utf8)
    }

    func testTheListPadsOnceAndEndsASupplierOnItsOwnPage() throws {
        let list = try source("SupplierListScreen.swift")
        XCTAssertFalse(list.contains(".padding(.horizontal, MB.Space.page)"))
        XCTAssertTrue(list.contains("suppliers-yours"), "the tour finds the signed supplier by this id")
        XCTAssertFalse(list.contains("MBIconView(.building"), "a seller row has a picture, not a building glyph")
    }

    func testTheWarehousePageUsesThePlayersColoursAndPadsOnce() throws {
        XCTAssertTrue(try source("CompanySuppliers.swift").contains("WarehouseScreen().environment(\\.mbCompanyBackdrop, nil)"))
        let warehouse = try source("WarehouseScreen.swift")
        XCTAssertFalse(warehouse.contains(".padding(.horizontal, MB.Space.page)"))
        XCTAssertTrue(warehouse.contains("warehouse-find"))
        XCTAssertTrue(warehouse.contains("size: MBRowMetrics.slot"))
    }
}

@MainActor
final class SupplyWordsTests: XCTestCase {
    private func line(_ name: String, short: Bool, runsOut: Int, lead: Int) -> SupplyLine {
        SupplyLine(good: GoodID(rawValue: name.lowercased()), name: name, unitName: "", sellerID: "s", sellerName: "S", perWeek: 2, onHand: 0, onTheWay: 0,
                   arrivesInDays: nil, runsOutInDays: runsOut, leadDays: lead, isShort: short, orderUnits: 3)
    }

    private func outlook(_ lines: [SupplyLine], byHand: Bool = true) -> SupplyOutlook {
        SupplyOutlook(companyID: 1, companyName: "A", byHand: byHand, lines: lines)
    }

    func testThePageSaysWhatRunsOutAndTheLastDayToOrder() {
        let one = outlook([line("Clothes", short: true, runsOut: 3, lead: 2)])
        XCTAssertEqual(SupplyWords.headline(one), "Clothes: runs out in 3 days.")
        XCTAssertFalse(SupplyWords.headline(one).contains("Clothes runs"))
        XCTAssertEqual(SupplyWords.detail(one), "Last day to order: tomorrow.")
        XCTAssertEqual(SupplyWords.button(one), "Order clothes")
        let three = outlook([line("A", short: true, runsOut: 1, lead: 2), line("B", short: true, runsOut: 1, lead: 1), line("C", short: true, runsOut: 1, lead: 1)])
        XCTAssertEqual(SupplyWords.headline(three), "3 run out tomorrow.")
        XCTAssertEqual(SupplyWords.detail(three), "Too late to get it in time. Order now.")
        XCTAssertEqual(SupplyWords.button(three), "Order all three")
        XCTAssertEqual(SupplyWords.headline(outlook([], byHand: false)), "Everything arrives by itself.")
        XCTAssertEqual(SupplyWords.arrival(lead: 2, runsOut: 1), "Arrives in 2 days. You will be short for 1 day.")
        XCTAssertEqual(SupplyWords.arrival(lead: 1, runsOut: 3), "Arrives tomorrow.")
    }
}

final class RentStepperTests: XCTestCase {
    func testTheStepperShowsTheSameNumberAsTheHeading() {
        XCTAssertEqual(RentStepper.shown(2000, rate: 0.075), 150)
        XCTAssertEqual(RentStepper.server(150, rate: 0.075), 2000)
        XCTAssertEqual(RentStepper.shown(2000, rate: 1), 2000)
        XCTAssertEqual(RentStepper.step(rate: 1), 500)
    }
}
