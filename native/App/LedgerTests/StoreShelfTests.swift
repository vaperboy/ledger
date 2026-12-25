import XCTest
import SwiftUI
import GameCore
import Simulation
@testable import Ledger

@MainActor
final class StoreShelfTests: XCTestCase {
    private let phones: [CGFloat] = [320, 375, 390, 402, 440]

    private func size<V: View>(_ view: V, width: CGFloat) -> CGSize {
        UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: 10_000))
    }

    private func assertFits<V: View>(_ view: V, _ name: String, inset: CGFloat = 32, file: StaticString = #filePath, line: UInt = #line) {
        for phone in phones {
            let room: CGFloat = phone - inset
            XCTAssertLessThanOrEqual(size(view, width: room).width, room + 0.5, "\(name) at \(phone)", file: file, line: line)
        }
    }

    private var longest: [GoldCosmetic] {
        Array(GoldCosmetics.everything.sorted { (a: GoldCosmetic, b: GoldCosmetic) -> Bool in a.item.title.count > b.item.title.count }.prefix(4))
    }

    private var dearest: Int {
        GoldCosmetics.everything.compactMap { (c: GoldCosmetic) -> Int? in StoreRotation.price(c) }.max() ?? 0
    }

    func testTodayAndPickTilesKeepNameAndPriceInAThirdOfThePhone() {
        for c in longest {
            let tile = StoreItemTile(reward: c.item, rarity: MBRarity(c.rarity), price: dearest, was: dearest * 2, action: {})
            for phone in phones {
                let column: CGFloat = (phone - 2 * MB.Space.page - 2 * MBStoreTone.gap) / 3
                XCTAssertLessThanOrEqual(size(tile, width: column).width, column + 0.5, "\(c.item.title) at \(phone)")
            }
        }
    }

    func testTodayAndPicksShelvesFit() {
        let deals: [StoreDeal] = longest.prefix(3).map { (c: GoldCosmetic) -> StoreDeal in StoreDeal(item: c, basePrice: dearest * 2, percent: 50, price: dearest) }
        let picks: [SeasonPick] = longest.map { (c: GoldCosmetic) -> SeasonPick in SeasonPick(item: c, price: dearest) }
        assertFits(StoreTodayShelf(deals: deals, ends: Date().addingTimeInterval(86_000), ask: { _ in }), "today")
        assertFits(StorePicksShelf(picks: picks, daysLeft: 30, ask: { _ in }), "picks")
    }

    func testBundleShelfFits() {
        let sets: [ItemBundle] = [ItemBundle(kind: .outfit, items: longest, singlesPrice: dearest * 4, price: dearest * 3, percent: 25)]
        let bundles: [BundleSummary] = GoldStore.boxBundles.map { (b: BoxBundle) -> BundleSummary in
            BundleSummary(bundle: b, title: "\(b.count) \(b.kind.title)", fact: "\(b.savingPercent)% less than buying one by one", counter: "2 left this week", back: nil)
        }
        assertFits(StoreBundleShelf(starter: nil, sets: sets, bundles: bundles, ask: { _ in }).environment(GameStore()), "bundles")
    }

    func testFreeGoldListFits() {
        let service = MockOnlineService(suiteName: "test.freegold." + UUID().uuidString, key: "k", latencyMilliseconds: 0)
        let list = StoreFreeGoldSection(openPass: {}, openLevels: {}, openFriends: {})
            .environment(GameStore())
            .environment(AdCoordinator(entitlements: Entitlements()))
            .environment(OnlineSession(service: service))
        assertFits(list, "free gold list")
    }

    func testFriendsEmptyStateIsOneShortRow() {
        for phone in phones {
            let row = size(FriendsEmptyRow(find: {}), width: phone - 64)
            XCTAssertLessThanOrEqual(row.width, phone - 64 + 0.5, "friends empty at \(phone)")
            XCTAssertLessThanOrEqual(row.height, 64, "friends empty height at \(phone)")
        }
    }

    func testEditorTabsStayOneRowAtTheLargestTextSize() {
        let tabs = MBSegmented(selection: .constant(WardrobeTab.outfit), items: WardrobeTab.allCases, title: { (t: WardrobeTab) -> String in t.rawValue }, style: .tabs, label: "Wardrobe items")
            .editorTabSize()
            .environment(\.dynamicTypeSize, .accessibility5)
        for phone in phones {
            XCTAssertLessThanOrEqual(size(tabs, width: phone - 32).height, 90, "editor tabs at \(phone)")
        }
    }

    func testTheShelfLeadsWithWhatIsOwnedAndKeepsEveryBackground() throws {
        let all = StoreLooks.backgrounds
        let mine: Set<String> = Set(all.prefix(3).map(\.id))
        let row = StoreLooks.shelf(all, owned: mine)
        XCTAssertEqual(row.count, all.count)
        XCTAssertEqual(Set(row.map(\.id)), Set(all.map(\.id)))
        let firstMissing = try XCTUnwrap(row.firstIndex { !StoreLooks.isOwned($0.id, mine) })
        XCTAssertFalse(row[firstMissing...].contains { StoreLooks.isOwned($0.id, mine) })
        XCTAssertEqual(StoreLooks.backgroundsHeading, "Home backgrounds")
    }

    func testTheBackgroundIsTheMainThingOnItsPhone() {
        XCTAssertEqual(StoreHomeFrame.cardShare, 0.6)
        XCTAssertEqual(StoreHomeFrame.panelShare, 0.32)
    }

    func testTryOnTabsSayWhatTheyShow() throws {
        let card = try XCTUnwrap(SeasonRewards.item(try XCTUnwrap(StoreLooks.bankCards.first).id))
        XCTAssertEqual(TryOnSurface.list(card).map { $0.title(for: card) }, ["Close up", "On Home"])
        XCTAssertEqual(TryOnSurface.list(card).map(\.rawValue), ["Item", "Home"])
        XCTAssertEqual(TryOnStage.useTitle(card), "Use this card")
        XCTAssertEqual(TryOnStage.wornTitle(card), "In use")
        XCTAssertEqual(TryOnStage.rarityLine(.bankCard, .common), MBRarity.common.title + " card")
    }

    func testTheTryOnPickerWearsStoreColours() {
        let palette = TryOnStage.pickerPalette
        XCTAssertEqual(palette.onPage(MB.well), MBStoreTone.shelf)
        XCTAssertEqual(palette.onPage(MB.brass), MBStoreTone.gold)
    }

    func testRaysAreOnlyForRareThingsThatAreNotBackgrounds() {
        XCTAssertFalse(TryOnStage.hasRays(.bankCard, .common))
        XCTAssertTrue(TryOnStage.hasRays(.bankCard, .rare))
        XCTAssertFalse(TryOnStage.hasRays(.screenBackground, .epic))
        XCTAssertFalse(TryOnStage.hasRays(.backdrop, .legendary))
    }

    func testAScreenBackgroundIsShownTallAndFromItsTop() throws {
        XCTAssertEqual(TryOnStage.sceneRatio(.screenBackground), 9.0 / 16.0)
        XCTAssertEqual(TryOnStage.sceneRatio(.richListFlair), 1)
        let skyline = try XCTUnwrap(SeasonRewards.item("screen.skylinewindows"))
        XCTAssertEqual(skyline.previewCrop, .top)
    }

    func testABankCardFitsItsSmallTile() {
        for phone in phones {
            let tile: CGFloat = (phone - 2 * MBStoreTone.side - 3 * MB.Space.m) / 4
            XCTAssertLessThan(TryOnStage.relatedArtWidth(.bankCard, tile: tile), tile, "\(phone)")
        }
    }
}
