import XCTest
import SwiftUI
import UIKit
import GameCore
import Businesses
import Simulation
@testable import Ledger

@MainActor
final class PageWidthTests: XCTestCase {
    private let widths: [CGFloat] = [320, 375, 390, 402, 440]
    private let long = "Alexandrina Featherstonehaugh-Worthington Holdings"

    private func assertFits<V: View>(_ view: V, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        for width in widths {
            let size = UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: 10_000))
            XCTAssertLessThanOrEqual(size.width, width + 0.5, "\(name) at \(width)", file: file, line: line)
        }
    }

    private func hero(_ boxes: [EventBox]) -> StoreHero {
        StoreHero(boxes: boxes, paidAllowed: true, selected: .eventElite,
                  select: { _ in }, open: { _ in }, see: { _ in }, openAll: {}, openBoxes: {})
    }

    private var purchases: PurchaseManager { PurchaseManager(entitlements: Entitlements()) }

    func testRaysTakeNoRoom() {
        assertFits(ZStack { MBStoreRays(color: .white, size: 760) }, "rays")
        assertFits(ZStack { MBStoreSnow(height: 480) }, "snow")
    }

    func testEventHeroFits() throws {
        let boxes = EventBoxes.current()
        try XCTSkipIf(boxes.isEmpty, "No event is running today")
        assertFits(hero(boxes), "event hero")
    }

    func testQuietHeroFits() {
        assertFits(hero([]), "quiet hero")
    }

    func testTheHeroFitsWithTheLargestText() {
        assertFits(hero(EventBoxes.current()).environment(\.dynamicTypeSize, .accessibility5), "hero, largest text")
        assertFits(hero([]).environment(\.dynamicTypeSize, .accessibility5), "quiet hero, largest text")
    }

    func testEveryFrontSectionFits() throws {
        let store = try game()
        let deals: [StoreDeal] = GoldCosmetics.all.prefix(3).map { (c: GoldCosmetic) -> StoreDeal in StoreDeal(item: c, basePrice: 9_999, percent: 50, price: 4_999) }
        let offer = OfferSummary(kind: .pass, title: "Season 1 Pass", fact: "30 real days left in this season")
        let page = VStack(spacing: MB.Space.xl) {
            StoreFrontCards {}
            StoreFrontBackdrops {}
            StoreFrontToday(deals: deals, ends: Date().addingTimeInterval(86_000)) {}
            StoreFrontGold()
            StoreFrontPass(offer: offer, ready: 12) {}
            StoreFrontPass(offer: OfferSummary(), ready: 0) {}
        }
        assertFits(hosted(page, store), "store front")
        assertFits(hosted(page, store).environment(\.dynamicTypeSize, .accessibility5), "store front, largest text")
    }

    func testMyLookFigureIsLargeAndNoWiderThanThePhone() {
        assertFits(LookStage(look: ProfileLocal.shared.avatar).padding(.horizontal, MB.Space.page), "my look figure")
        for width in widths {
            let column: CGFloat = width - MB.Space.page * 2
            XCTAssertGreaterThanOrEqual(LookStage.figureWidth(column: column), column, "the character fills the page at \(width)")
            XCTAssertLessThanOrEqual(LookStage.figureWidth(column: column), width, "the character is narrower than the phone at \(width)")
            let size = UIHostingController(rootView: LookStage(look: ProfileLocal.shared.avatar)).sizeThatFits(in: CGSize(width: column, height: 10_000))
            XCTAssertGreaterThan(size.height, column * 0.8, "the character has its height at \(width)")
        }
    }

    func testMyLookFigureIsDrawn() async throws {
        let width: CGFloat = 390
        let view = LookStage(look: ProfileLocal.shared.avatar).frame(width: width).frame(maxHeight: .infinity, alignment: .top).background(Color.black)
        let (window, _) = SeededPages.window(view, width: width)
        defer { window.isHidden = true }
        var lit: Int = 0
        for _ in 0..<50 where lit < 200 {
            try await Task.sleep(for: .seconds(0.1))
            lit = Self.litPoints(window, in: CGRect(x: 95, y: 40, width: 200, height: 300))
        }
        XCTAssertGreaterThanOrEqual(lit, 200, "the character is not drawn")
    }

    private static func litPoints(_ window: UIWindow, in area: CGRect) -> Int {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let shot: UIImage = UIGraphicsImageRenderer(bounds: area, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        guard let cg = shot.cgImage else { return 0 }
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let drawn: Bool = bytes.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            return true
        }
        guard drawn else { return 0 }
        return stride(from: 0, to: bytes.count, by: 4).filter { (i: Int) -> Bool in Int(bytes[i]) + Int(bytes[i + 1]) + Int(bytes[i + 2]) > 60 }.count
    }

    func testLookShelfFits() {
        assertFits(StoreLookShelf(part: .cards, open: { _ in }), "card shelf")
        assertFits(StoreLookShelf(part: .backdrops, open: { _ in }), "backdrop shelf")
    }

    func testGoldShelfFits() {
        assertFits(StoreGoldShelf().environment(purchases), "gold shelf")
    }

    func testPassShelfFits() throws {
        let offer = OfferSummary(kind: .pass, title: "Season pass", fact: "30 days left in this season")
        assertFits(hosted(StorePassShelf(offer: offer), try game()), "pass shelf")
    }

    func testReadyBoxesFitAndTheHeroStaysShort() throws {
        assertFits(StoreReadyBoxes(stock: BoxKind.allCases, openAll: {}, see: { _ in }), "ready boxes")
        let boxes = EventBoxes.current()
        try XCTSkipIf(boxes.isEmpty, "No event is running today")
        var view = hero(boxes)
        view.stock = BoxKind.allCases
        let size = UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: 390, height: 10_000))
        XCTAssertLessThanOrEqual(size.height, 740, "event hero with ready boxes")
    }

    func testItemTileFitsAThirdOfANarrowPhone() throws {
        let item = try XCTUnwrap(GoldCosmetics.all.first?.item)
        let tile = StoreItemTile(reward: item, rarity: .legendary, price: 99_999, was: 199_999, action: {})
        let size = UIHostingController(rootView: tile).sizeThatFits(in: CGSize(width: 89, height: 10_000))
        XCTAssertLessThanOrEqual(size.width, 89.5, "item tile at 320")
    }

    func testBoxesShelfFits() {
        assertFits(StoreBoxesShelf(title: "Boxes", kinds: StoreOdds.family(.cabinet), see: { _ in }), "boxes shelf")
    }

    private func game() throws -> GameStore {
        var engine: GameEngine = try GameEngine.newGame(countryCode: "UK", playerName: long, seed: 7, story: .fresh, tradeID: "cafe")
        _ = engine.startCompany(tradeID: "cafe", cityID: "london", name: long)
        let store = GameStore()
        store.engine = engine
        return store
    }

    private func hosted<V: View>(_ view: V, _ store: GameStore) -> some View {
        let entitlements = Entitlements()
        return view
            .environment(store)
            .environment(store.events)
            .environment(entitlements)
            .environment(PurchaseManager(entitlements: entitlements))
            .environment(AdCoordinator(entitlements: entitlements))
            .environment(OnlineSession())
            .environment(PhoneTabSelection(.buy))
    }

    private func page<V: View>(_ view: V) -> some View {
        VStack(spacing: MB.Space.m) { view }.padding(.horizontal, MB.Space.page)
    }

    func testHomeFits() throws {
        let store = try game()
        let engine: GameEngine = try XCTUnwrap(store.engine)
        let summary: HomeSummary = HomeSummary.make(engine, cards: [], seasonReady: 0)
        let look: PlayerLook = PlayerLook.forBackground(id: MBSkinCatalog.background(nil).id)
        var card: MBGlossCardSummary = summary.card
        card.amount = 9_876_543_210
        card.cash = 9_876_543_210
        card.change = 9_876_543_210
        assertFits(hosted(HomeTopBar(header: summary.header, waiting: 99, openBell: {}), store), "home header")
        for width in widths {
            let worth = HomeBankCard(cardID: MBSkinCatalog.skin(nil).id, summary: card, width: HomeScreen.cardWidth(page: width))
            let size = UIHostingController(rootView: hosted(page(worth), store)).sizeThatFits(in: CGSize(width: width, height: 10_000))
            XCTAssertLessThanOrEqual(size.width, width + 0.5, "net worth card at \(width)")
        }
        assertFits(hosted(page(HomeShortcuts(goals: summary.goalsTile, look: look)), store), "home shortcuts")
        assertFits(hosted(page(MBDayBars(bars: summary.profit.recent.map { MBDayBars.Bar(label: $0.weekday, value: $0.profit) }, currency: summary.profit.currency)), store), "home results bars")
        assertFits(hosted(page(HomeProfitRow(summary: summary.profit, look: look)), store), "home profit line")
        assertFits(hosted(page(HomeCompaniesSection(rows: summary.companies, canStart: true, look: look, flashes: [:])), store), "home businesses")
    }

    func testTheHomeHeaderFitsTheTwoCommonPhones() throws {
        let store = try game()
        let header = HomeHeaderSummary(name: long, level: 100, levelProgress: 0.5, dateText: "30 Sep", avatar: nil)
        for width: CGFloat in [375, 402] {
            let size = UIHostingController(rootView: hosted(HomeTopBar(header: header, waiting: 99, openBell: {}), store)).sizeThatFits(in: CGSize(width: width, height: 10_000))
            XCTAssertLessThanOrEqual(size.width, width + 0.5, "home header at \(width)")
            XCTAssertLessThanOrEqual(size.height, 64, "home header is one row at \(width)")
        }
    }

    func testHomeGroupAndStoreRowsFitAtTheLargestText() throws {
        let store = try game()
        let summary: HomeSummary = HomeSummary.make(try XCTUnwrap(store.engine), cards: [], seasonReady: 0)
        let look: PlayerLook = PlayerLook.forBackground(id: MBSkinCatalog.background(nil).id)
        let parts: [OwnerPart] = [OwnerPart(id: "you", name: "You", percent: 60), OwnerPart(id: "other", name: long, percent: 40)]
        let link = GroupLinkRow(icon: .group, title: "Who owns what", detail: "+\u{00A3}9,876,543 a month", look: look, identifier: "row", action: {})
        let offer = OfferSummary(kind: .pass, title: "Season pass", fact: "30 days left in this season")
        assertFits(page(link).dynamicTypeSize(.accessibility5), "group link")
        assertFits(page(OwnerStakes(parts: parts, total: 9_876_543_210, money: { (v: Double) -> String in "\u{00A3}\(Int(v))" }, accent: .yellow)).dynamicTypeSize(.accessibility5), "owner stakes")
        assertFits(hosted(page(HomeCompaniesSection(rows: summary.companies, canStart: true, look: look, flashes: [:])), store).dynamicTypeSize(.accessibility5), "home businesses")
        assertFits(StoreReadyBoxes(stock: BoxKind.allCases, openAll: {}, see: { _ in }).dynamicTypeSize(.accessibility5), "ready boxes")
        assertFits(hosted(StorePassShelf(offer: offer), store).dynamicTypeSize(.accessibility5), "pass shelf")
    }

    func testPhoneFits() throws {
        let store = try game()
        var summary: PhoneHomeSummary = PhoneHomeSummary.make(try XCTUnwrap(store.engine))
        summary.balance = 9_876_543_210
        summary.bill = PhoneBillLine(title: "Next pay run \u{00B7} " + long, amount: 9_876_543, whenText: "tomorrow", isDue: true)
        summary.mover = PhoneMoverLine(title: long, detail: long, text: "+12.5 pts", isGain: true)
        assertFits(hosted(page(PhoneWidgetRows(s: summary, openBill: {}, opened: .constant(true))), store), "phone lines")
    }

    func testHeadersFit() throws {
        let store = try game()
        assertFits(hosted(MBHeader(title: long, subtitle: long, trailing: { MBHeaderTools(place: "Bank", feedback: .constant(nil)) }), store), "shared header")
        assertFits(hosted(PeopleHeader(title: long, subtitle: long), store), "people header")
        assertFits(hosted(AirStayHeader(title: long, subtitle: long), store), "airstay header")
        assertFits(hosted(BuildHeader(title: long, trailing: "3 of 12"), store), "build header")
        assertFits(hosted(InboxTitleBar(title: long) { InboxTextButton(title: "Mark all read", action: {}) }, store), "inbox header")
        assertFits(hosted(LuxuryHeader(title: long, solid: true) { EmptyView() }, store), "luxury header")
        assertFits(hosted(SettingsTitle(title: long), store), "settings title")
        assertFits(hosted(ProfileHeader(tab: .constant(.profile)), store), "profile header")
    }

    func testWideArtAndRaysTakeNoRoom() {
        assertFits(ZStack { MBRays() }, "gold rays")
        assertFits(MBArt(.painting("moment.founding")).frame(height: 80), "filled art")
    }

    func testAFixedWellKeepsItsSize() {
        let well = Color.clear.frame(width: 36, height: 36).mbFixedWell(radius: 18)
        let size: CGSize = UIHostingController(rootView: well).sizeThatFits(in: CGSize(width: 320, height: 320))
        XCTAssertEqual(size.width, 36, accuracy: 0.5)
        XCTAssertEqual(size.height, 36, accuracy: 0.5)
    }

    func testBankShortcutsAndCurveFit() {
        let items: [MBShortcut] = ["Pay tax", "Loans", "Statements", "Repay"].map { (t: String) -> MBShortcut in
            MBShortcut(id: t, title: t, icon: .document, action: {})
        }
        assertFits(BankShortcuts(items: items), "bank shortcuts")
        assertFits(BankCurve(points: [1, 4, 2, 8], texts: [], selection: .constant(nil)), "bank curve")
    }

    func testMarketSearchAndFiltersFit() {
        assertFits(MarketSearchBar(query: .constant(""), placeholder: "Search machines, vehicles and places", filterOn: true, filter: {}), "market search")
        assertFits(MarketFilterSheet(category: .constant(nil), sort: .constant(MarketSort.allCases[0]), recentOnly: .constant(false),
                                     onlineOnly: .constant(true), countryName: "Bosnia and Herzegovina", chooseCountry: {}), "market filters")
    }

    func testAirStaySearchAndCategoriesFit() {
        let kinds: [AirStayCategory] = StayKind.allCases.map { (k: StayKind) -> AirStayCategory in
            AirStayCategory(id: k.rawValue, title: k.rawValue, icon: k.icon, selected: k == .shops, pick: {})
        }
        assertFits(AirStayCategoryTabs(items: kinds), "stay categories")
        assertFits(AirStaySearchPill(query: .constant(""), hint: "Llanfairpwllgwyngyll and 12 more"), "stay search")
        assertFits(AirStayPhoto(source: nil, badge: "Fits The Extraordinarily Long Harbour Coffee Company"), "stay photo")
    }

    func testARankRowWithALongNameAndAMoveFits() {
        let line = RankRowLine(id: "a", rank: 128, name: "Maximiliana Vandersteen-Oyelaran Holdings", value: 12_400_000_000, valueText: "£12,400,000,000",
                               isYou: false, avatar: .name("Maximiliana", isYou: false), showsFigure: true, moved: -14)
        assertFits(RankRow(line: line, tradingResult: false), "rank row")
    }
}

@MainActor
private enum SeededPages {
    private static var cached: GameEngine?

    static func engine() throws -> GameEngine {
        if let cached { return cached }
        var e: GameEngine = try GameEngine.showcase(wealthy: true, board: true)
        e.update { s, _, _ in FeatureUnlocks.setAllOpen(&s, true) }
        e.setShowcaseLevel(25)
        _ = e.addShowcaseEmpire()
        cached = e
        return e
    }

    static func store() throws -> GameStore {
        let store = GameStore()
        store.engine = try engine()
        return store
    }

    static func hosted<V: View>(_ view: V, _ store: GameStore) -> some View {
        let entitlements = Entitlements()
        return view
            .environment(store)
            .environment(store.events)
            .environment(entitlements)
            .environment(PurchaseManager(entitlements: entitlements))
            .environment(AdCoordinator(entitlements: entitlements))
            .environment(OnlineSession())
    }

    static func window<V: View>(_ view: V, width: CGFloat) -> (UIWindow, UIHostingController<V>) {
        let scene: UIWindowScene? = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window: UIWindow = scene.map { (s: UIWindowScene) -> UIWindow in UIWindow(windowScene: s) } ?? UIWindow()
        window.frame = CGRect(x: 0, y: 0, width: width, height: 844)
        let host = UIHostingController(rootView: view)
        host.safeAreaRegions = []
        window.rootViewController = host
        window.isHidden = false
        window.layoutIfNeeded()
        return (window, host)
    }

    static func wideScrollers(in root: UIView, width: CGFloat) -> [String] {
        var out: [String] = []
        func visit(_ view: UIView) {
            if let scroll = view as? UIScrollView, scroll.bounds.height >= 400, scroll.contentSize.width < scroll.bounds.width * 2 - 1 {
                if scroll.bounds.width > width + 0.5 { out.append("a scroller \(Int(scroll.bounds.width)) wide") }
                if scroll.contentSize.width > scroll.bounds.width + 0.5 { out.append("content \(Int(scroll.contentSize.width)) in a \(Int(scroll.bounds.width)) scroller") }
            }
            for child in view.subviews { visit(child) }
        }
        visit(root)
        return out
    }
}

@MainActor
final class WholePageWidthTests: XCTestCase {
    private let widths: [CGFloat] = [320, 375, 390, 402, 440]

    private func assertPageFits<V: View>(_ name: String, file: StaticString = #filePath, line: UInt = #line,
                                         _ page: (GameStore) throws -> V) async throws {
        for width in widths {
            let store: GameStore = try SeededPages.store()
            let (window, host) = SeededPages.window(SeededPages.hosted(try page(store), store), width: width)
            try await Task.sleep(for: .seconds(0.8))
            window.layoutIfNeeded()
            let fitting: CGSize = host.sizeThatFits(in: CGSize(width: width, height: 844))
            XCTAssertLessThanOrEqual(fitting.width, width + 0.5, "\(name) at \(width)", file: file, line: line)
            XCTAssertEqual(SeededPages.wideScrollers(in: window, width: width), [], "\(name) at \(width)", file: file, line: line)
            window.isHidden = true
            window.rootViewController = nil
        }
    }

    private func route(_ route: NavRoute) -> some View {
        NavigationStack { CompanyRouteDestination(route: route) }
    }

    func testTheCheckSeesAWidePage() {
        let wide = ScrollView { Color.clear.frame(width: 500, height: 1200) }
        let (window, _) = SeededPages.window(wide, width: 320)
        defer { window.isHidden = true }
        XCTAssertFalse(SeededPages.wideScrollers(in: window, width: 320).isEmpty)
    }

    func testHomePage() async throws {
        try await assertPageFits("Home") { _ in TabContent(tab: .company) }
    }

    func testPhonePage() async throws {
        try await assertPageFits("Phone") { _ in TabContent(tab: .phone) }
    }

    func testGroupPage() async throws {
        try await assertPageFits("Group") { _ in TabContent(tab: .group) }
    }

    func testBuildPage() async throws {
        try await assertPageFits("Map") { _ in TabContent(tab: .build) }
    }

    func testStorePage() async throws {
        try await assertPageFits("Store") { _ in TabContent(tab: .custom) }
    }

    func testCompanyPage() async throws {
        try await assertPageFits("Company") { (store: GameStore) in
            try self.route(.company(XCTUnwrap(store.engine?.state.companies.first(where: { (c: Company) -> Bool in c.status.isLive })?.id)))
        }
    }

    func testWardrobeEditorPage() async throws {
        try await assertPageFits("Wardrobe") { _ in self.route(.customise) }
    }

    func testProfilePage() async throws {
        try await assertPageFits("Profile") { _ in self.route(.app(.profile)) }
    }

    func testSettingsPage() async throws {
        try await assertPageFits("Settings") { _ in self.route(.app(.settings)) }
    }

    func testInsurancePage() async throws {
        try await assertPageFits("Insurance") { _ in self.route(.app(.atlas)) }
    }

    func testMarketplacePage() async throws {
        try await assertPageFits("Marketplace") { _ in self.route(.app(.marketplace)) }
    }

    func testAuctionsPage() async throws {
        try await assertPageFits("Auctions") { _ in self.route(.appTab(.auctions)) }
    }

    func testBankPage() async throws {
        try await assertPageFits("Bank") { _ in self.route(.app(.bank)) }
    }

    func testInvestPage() async throws {
        try await assertPageFits("Invest") { _ in self.route(.app(.market)) }
    }

    func testAirStayPage() async throws {
        try await assertPageFits("AirStay") { _ in self.route(.app(.airStay)) }
    }

    func testRankingsPage() async throws {
        try await assertPageFits("Rankings") { _ in self.route(.app(.rankings)) }
    }

    func testLuxuryPage() async throws {
        try await assertPageFits("Luxury") { _ in self.route(.app(.luxury)) }
    }

    func testInboxPage() async throws {
        try await assertPageFits("Inbox") { _ in self.route(.app(.inbox)) }
    }

    func testWorldPage() async throws {
        try await assertPageFits("World") { _ in NavigationStack { WorldPanel() } }
    }
}

@MainActor
final class HomeFirstScreenTests: XCTestCase {
    private final class Seen {
        var business: CGRect = .zero
        var bar: CGRect = .zero
    }

    func testTheFirstBusinessRowSitsAboveTheBarOnA390By844Phone() async throws {
        let store: GameStore = try SeededPages.store()
        let seen = Seen()
        let shell = PhoneShell()
            .overlayPreferenceValue(CoachAnchorKey.self) { (anchors: [CoachStop: Anchor<CGRect>]) in
                GeometryReader { (g: GeometryProxy) -> Color in
                    if let a = anchors[.homeCompany] { seen.business = g[a] }
                    if let a = anchors[.tabBar] { seen.bar = g[a] }
                    return Color.clear
                }
                .allowsHitTesting(false)
            }
            .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 47) }
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: 34) }
        let (window, _) = SeededPages.window(SeededPages.hosted(shell, store), width: 390)
        defer { window.isHidden = true }
        for _ in 0..<100 where seen.business.height < 1 || seen.bar.height < 1 {
            try await Task.sleep(for: .seconds(0.1))
        }
        try await Task.sleep(for: .seconds(1))
        XCTAssertGreaterThan(seen.business.height, 0, "no business row was drawn")
        XCTAssertGreaterThan(seen.bar.height, 0, "no bottom bar was drawn")
        XCTAssertGreaterThan(seen.business.minY, 0)
        XCTAssertLessThan(seen.business.minY, seen.bar.minY, "the first business starts under the bar")
        XCTAssertLessThanOrEqual(seen.business.maxY, seen.bar.minY, "the first business ends under the bar")
    }
}
