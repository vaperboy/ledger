import XCTest
import SwiftUI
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
        StoreHero(boxes: boxes, next: nil, paidAllowed: true, selected: .eventElite,
                  select: { _ in }, open: { _ in }, see: { _ in }, prize: { _ in }, info: {})
    }

    private var purchases: PurchaseManager { PurchaseManager(entitlements: Entitlements()) }

    func testRaysTakeNoRoom() {
        assertFits(ZStack { MBStoreRays(color: .white, size: 760) }, "rays")
    }

    func testEventHeroFits() throws {
        let boxes = EventBoxes.current()
        try XCTSkipIf(boxes.isEmpty, "No event is running today")
        assertFits(hero(boxes), "event hero")
    }

    func testQuietHeroFits() {
        assertFits(hero([]), "quiet hero")
    }

    func testLookShelfFits() {
        assertFits(StoreLookShelf(tryOn: { _ in }), "look shelf")
    }

    func testGoldShelfFits() {
        assertFits(StoreGoldShelf().environment(purchases), "gold shelf")
    }

    func testPassShelfFits() {
        let offer = OfferSummary(kind: .pass, title: "Season pass", fact: "30 days left in this season")
        assertFits(StorePassShelf(offer: offer, openPass: {}).environment(purchases), "pass shelf")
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

    func testEditorPreviewStaysSmallEnoughForTheRows() {
        for room: CGFloat in [360, 500, 620, 700] {
            let preview = LookEditorMetrics.previewHeight(room: room)
            XCTAssertLessThanOrEqual(preview + 46 + 44 + 80, room, "rows and choices fit in \(room)")
        }
        XCTAssertEqual(LookEditorMetrics.previewScale(natural: 372, height: 186), 0.5)
        XCTAssertEqual(LookEditorMetrics.previewScale(natural: 120, height: 232), 1)
    }

    private func game() -> GameStore {
        var engine: GameEngine = GameEngine.newGame(countryCode: "UK", playerName: long, seed: 7, story: .fresh, tradeID: "cafe")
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
        let store = game()
        let engine: GameEngine = try XCTUnwrap(store.engine)
        let summary: HomeSummary = HomeSummary.make(engine, cards: [], seasonReady: 0)
        let look: PlayerLook = PlayerLook.forBackground(id: MBSkinCatalog.background(nil).id)
        var card: MBGlossCardSummary = summary.card
        card.amount = 9_876_543_210
        card.cash = 9_876_543_210
        card.change = 9_876_543_210
        assertFits(hosted(HomeTopBar(header: summary.header, unread: 99, showsGold: true), store), "home header")
        assertFits(hosted(page(WorthCard(cardID: MBSkinCatalog.skin(nil).id, summary: card, width: 292, openRecords: {}, openBank: {})), store), "net worth card")
        assertFits(hosted(page(HomeShortcuts(goals: summary.goalsTile, look: look)), store), "home shortcuts")
        assertFits(hosted(page(HomeProfitCard(summary: summary.profit, look: look, range: .constant(.month))), store), "home profit")
        assertFits(hosted(page(HomeCompaniesSection(rows: summary.companies, total: 20, canStart: true, look: look, flashes: [:], showAll: {})), store), "home businesses")
    }

    func testPhoneFits() throws {
        let store = game()
        var summary: PhoneHomeSummary = PhoneHomeSummary.make(try XCTUnwrap(store.engine))
        summary.balance = 9_876_543_210
        summary.bill = PhoneBillLine(title: "Payroll \u{00B7} " + long, amount: 9_876_543, whenText: "tomorrow", isDue: true)
        summary.mover = PhoneMoverLine(title: long, detail: long, text: "+12.5 pts", isGain: true)
        assertFits(hosted(page(PhoneWidgetRows(s: summary, open: { _ in })), store), "phone lines")
    }

    func testHeadersFit() {
        let store = game()
        assertFits(hosted(MBHeader(title: long, subtitle: long, trailing: { MBHeaderTools(place: "Bank", feedback: .constant(nil)) }), store), "shared header")
        assertFits(hosted(PeopleHeader(title: long, subtitle: long), store), "people header")
        assertFits(hosted(AirStayHeader(title: long, subtitle: long), store), "airstay header")
        assertFits(hosted(BuildHeader(title: long, trailing: "3 of 12"), store), "build header")
        assertFits(hosted(InboxTitleBar(title: long) { InboxTextButton(title: "Mark all read", action: {}) }, store), "inbox header")
        assertFits(hosted(LuxuryHeader(title: long, solid: true) { EmptyView() }, store), "luxury header")
        assertFits(hosted(SettingsTitle(title: long), store), "settings title")
        assertFits(hosted(ProfileHeader(tab: .constant(.profile), card: nil), store), "profile header")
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
}
