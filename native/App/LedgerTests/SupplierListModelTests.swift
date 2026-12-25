import Countries
import XCTest
import GameCore
import Property
import Simulation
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
        XCTAssertEqual(SupplierListModel.signLabel(isCurrent: false, isFull: false), "Sign contract")
        XCTAssertEqual(SupplierListModel.signLabel(isCurrent: true, isFull: false), "Current supplier")
        XCTAssertEqual(SupplierListModel.signLabel(isCurrent: false, isFull: true), "Full")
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
    func testTheHeadlineNamesTheOneMissingGood() {
        XCTAssertEqual(SupplierListModel.headline([]), "Every need has a supplier.")
        XCTAssertEqual(SupplierListModel.headline(["Cakes"]), "Cakes needs a supplier")
        XCTAssertEqual(SupplierListModel.headline(["Cakes", "Milk"]), "2 needs have no supplier")
    }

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

    func testHoursShowNoHarbourAndNoDistance() throws {
        let e = try engine()
        let hours = try model(try someOffer(e), service: true, place: "Harbour and industry, 2.1 km", e: e)
        for sort in SupplierSort.allCases {
            XCTAssertEqual(SupplierListModel.detail(hours, sort: sort), "100% on time")
        }
    }

    func testGoodsShowOneShortFact() throws {
        let e = try engine()
        let goods = try model(try someOffer(e), service: false, place: "Bergen harbour, 2.1 km", e: e)
        XCTAssertEqual(SupplierListModel.detail(goods, sort: .price), "Bergen harbour, 2.1 km")
        XCTAssertEqual(SupplierListModel.detail(goods, sort: .closest), "Bergen harbour, 2.1 km")
        XCTAssertEqual(SupplierListModel.detail(goods, sort: .reliability), "100% on time")
    }

    func testHoursAreNeverSortedByDistance() {
        XCTAssertEqual(SupplierSort.offered(isService: true), [.reliability, .price])
        XCTAssertEqual(SupplierSort.offered(isService: false), SupplierSort.allCases)
    }

    func testAPriceIsShownEachWhenTheWeeklyOrderIsSmallerThanThePack() throws {
        XCTAssertEqual(SupplierListModel.shownUnits(weekly: 2, pack: 10), 1)
        XCTAssertEqual(SupplierListModel.shownUnits(weekly: 40, pack: 10), 10)
        XCTAssertEqual(SupplierListModel.usualLine(shownUnits: 10, unit: "h"), "Usual price now for 10 hours")
        XCTAssertEqual(SupplierListModel.usualLine(shownUnits: 1, unit: "pcs"), "Usual price now for 1 piece")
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

    func testTheHeaderSaysWhatItsFigureIs() throws {
        XCTAssertEqual(SupplierListModel.usualLine(shownUnits: 1, unit: "h"), "Usual price now for 1 hour")
        let screen: String = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Ledger/Features/Suppliers/SupplierListScreen.swift"), encoding: .utf8)
        XCTAssertTrue(screen.contains("SupplierListModel.usualLine(shownUnits: shown"))
        XCTAssertFalse(screen.contains("goodWeeklyChange"), "the header figure is the price, not the week's change")
    }

    func testTheScreenIsToldWhenAnotherSupplierIsCheaper() throws {
        var e = try engine()
        for co in e.state.liveCompanies {
            for row in e.supplierGoods(companyID: co.id) {
                let offers = e.supplierOffers(companyID: co.id, good: row.good).filter { !$0.isFull && $0.listedPrice > 0 }.sorted { $0.priceAfterGroup < $1.priceAfterGroup }
                guard let best = offers.first, let dearest = offers.last, dearest.priceAfterGroup > best.priceAfterGroup + 1,
                      case .signed = e.supplierChoose(companyID: co.id, good: row.good, sellerID: dearest.sellerID),
                      let signed = e.supplierGoods(companyID: co.id).first(where: { $0.good == row.good })?.contracts.first(where: { $0.sellerID == dearest.sellerID && $0.noticeWeeksLeft == nil }) else { continue }
                XCTAssertNotNil(SupplierListModel.cheaper(than: signed, in: e.supplierOffers(companyID: co.id, good: row.good)))
                return
            }
        }
        throw XCTSkip("no good in the showcase has two prices")
    }

    func testTheContractSaysWhatAndHowMuchInOneLine() throws {
        let e = try engine()
        var found: SupplierContractRow?
        for co in e.state.liveCompanies where found == nil {
            found = e.supplierGoods(companyID: co.id).flatMap(\.contracts).first
        }
        var c = try XCTUnwrap(found)
        c.isOwn = false
        c.isService = false
        c.unitsPerWeek = 2
        c.priceAfterGroup = 580
        let cur = DeliveryMoney.home(e)
        XCTAssertEqual(SupplierListModel.weeklyLine(c, unit: "h", cur: cur), "2 hours a week, about " + SupplierWords.money(1160, cur))
        var help = c
        help.isService = true
        help.amountText = "1 hour"
        help.weeklyCost = 290
        XCTAssertEqual(SupplierListModel.weeklyLine(help, unit: "h", cur: cur), "About 1 hour a week, about " + SupplierWords.money(290, cur) + ", paid as you use it")
        XCTAssertNil(SupplierListModel.coverageLine(1))
        XCTAssertEqual(SupplierListModel.coverageLine(0.5), "Covers 50% of the weekly need")
        XCTAssertEqual(SupplierListModel.groupLine(0.01), "1% off for buying together")
    }

    func testADearerSupplierIsPointedOutWithTheCheaperOne() throws {
        let e = try engine()
        var found: SupplierContractRow?
        for co in e.state.liveCompanies where found == nil {
            found = e.supplierGoods(companyID: co.id).flatMap(\.contracts).first
        }
        var c = try XCTUnwrap(found)
        c.isOwn = false
        c.sellerID = "mine"
        c.noticeWeeksLeft = nil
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
        XCTAssertEqual(SupplierListModel.cheaper(than: c, in: [mine, cheap, full])?.sellerID, "cheap")
        XCTAssertNil(SupplierListModel.cheaper(than: c, in: [mine, full]))
        c.noticeWeeksLeft = 1
        XCTAssertNil(SupplierListModel.cheaper(than: c, in: [mine, cheap]))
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

    func testAWarehouseSaverNamesTwoGoodsAndCountsTheRest() {
        XCTAssertEqual(DeliveryWords.savedGoods(["fabric"]), "Pays less for fabric")
        XCTAssertEqual(DeliveryWords.savedGoods(["fabric", "cars"]), "Pays less for fabric and cars")
        XCTAssertEqual(DeliveryWords.savedGoods(["fabric", "cars", "paper", "glass", "soap"]), "Pays less for fabric, cars and 3 more")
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
        XCTAssertTrue(list.contains("supplier-cancel-"), "the tour finds the signed supplier by this id")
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
