import XCTest
import Simulation
@testable import Ledger

@MainActor
private final class FixedAds: AdProvider {
    var result: AdResult
    init(_ result: AdResult) { self.result = result }
    var isAvailable: Bool { true }
    func gatherConsent() async -> Bool { false }
    func start(nonPersonalised: Bool) async {}
    func showInterstitial() async -> Bool { false }
    func showRewarded(verification: AdVerification?) async -> AdResult { result }
}

@MainActor
final class NavStoreTests: XCTestCase {

    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func testWhereItShowsStaysUnderThePageItOpens() {
        let store = GameStore()
        store.tab = .phone
        store.setPath([.app(.profile), .customise], for: .phone)
        store.push(.companyShows(1), here: true)
        XCTAssertEqual(store.phonePath, [.app(.profile), .customise, .companyShows(1)])
        store.openApp(.profile, above: true)
        XCTAssertEqual(store.phonePath, [.app(.profile), .customise, .companyShows(1), .app(.profile)])
        store.setPath(Array(store.phonePath.dropLast()), for: .phone)
        XCTAssertEqual(store.phonePath.last, .companyShows(1))
    }

    func testTheRankingsAndTheMarketplaceOpenOverWhereItShows() {
        for app in [PhoneApp.rankings, .marketplace] {
            let shown: [NavRoute] = [.customise, .companyShows(1)]
            let next: [NavRoute] = GameStore.stacked(shown, .app(app))
            XCTAssertEqual(next, shown + [.app(app)])
        }
    }

    func testSeeAllPacksOpensOverTheBoxAndBackReturnsToIt() {
        let store = GameStore()
        store.tab = .custom
        store.push(.box(.cabinet))
        let token = store.rootToken(.custom)
        store.openStoreGold()
        XCTAssertEqual(store.path(for: .custom), [.box(.cabinet), .goldPacks])
        XCTAssertEqual(store.rootToken(.custom), token)
        store.setPath(Array(store.path(for: .custom).dropLast()), for: .custom)
        XCTAssertEqual(store.path(for: .custom), [.box(.cabinet)])
    }

    func testSeeAllPacksFromTheWardrobeStaysOnThatTab() {
        let store = GameStore()
        store.tab = .phone
        store.setPath([.app(.profile), .customise], for: .phone)
        store.openStoreGold()
        XCTAssertEqual(store.tab, .phone)
        XCTAssertEqual(store.phonePath, [.app(.profile), .customise, .goldPacks])
    }

    func testOtherWaysInTheStoreOpensTheStoreFront() throws {
        let page = try source("Features/Season/PremiumPassPage.swift")
        XCTAssertTrue(page.contains("store.openStore()"))
        XCTAssertFalse(page.contains("store.selectTab(.custom)"))
    }

    func testUseNowAsksTheWardrobeForTheThingBought() throws {
        let all: [SeasonReward] = SeasonRewards.all + GoldCosmetics.all.map { (g: GoldCosmetic) -> SeasonReward in g.item }
        let card = try XCTUnwrap(all.first { (r: SeasonReward) -> Bool in r.kind == .bankCard })
        let focus = WardrobeFocus.shared
        focus.show(card)
        XCTAssertEqual(focus.part, .appLook)
        XCTAssertEqual(focus.lookTab, .card)
        XCTAssertEqual(focus.pickedID, card.id)
        let outfit = try XCTUnwrap(all.first { (r: SeasonReward) -> Bool in r.kind == .outfit })
        focus.show(outfit)
        XCTAssertEqual(focus.part, .you)
        XCTAssertEqual(focus.youTab, .outfit)
        XCTAssertNil(focus.lookTab)
        focus.clear()
    }

    func testShowMeClosesTheCardAndTheBoxSuppliesItsOpenerToTheCard() throws {
        XCTAssertTrue(try source("Design/RewardThumb.swift").contains("popupClose?(); opener(place)"))
        let stage = try source("Features/Store/BoxStage.swift")
        let host = try XCTUnwrap(stage.range(of: ".mbPopupHost()"))
        let opener = try XCTUnwrap(stage.range(of: ".environment(\\.rewardPlaceOpener"))
        XCTAssertLessThan(host.lowerBound, opener.lowerBound)
    }

    func testAnAdThatDidNotLoadIsNotADecline() async {
        let key = "ledger.adLedger"
        UserDefaults.standard.removeObject(forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }
        let provider = FixedAds(.notLoaded)
        let ads = AdCoordinator(entitlements: Entitlements(), provider: provider)
        let failed = await ads.watchForFreeMoney()
        XCTAssertFalse(failed)
        XCTAssertTrue(ads.canOfferFreeMoney)
        provider.result = .closedEarly
        let closed = await ads.watchForFreeMoney()
        XCTAssertFalse(closed)
        XCTAssertFalse(ads.canOfferFreeMoney)
    }

    func testAFailedAdSaysSo() throws {
        XCTAssertTrue(try source("Features/Store/StorePages.swift").contains("AdCoordinator.missedLine"))
        XCTAssertTrue(try source("Features/Paywall/PaywallView.swift").contains("AdCoordinator.missedLine"))
        XCTAssertTrue(try source("Features/Store/AdGoldBubble.swift").contains("Ad did not finish"))
    }

    func testTheWardrobeHoldsTheChosenCompanyAndTabs() throws {
        let view = try source("Features/Wardrobe/WardrobeView.swift")
        XCTAssertTrue(view.contains("WardrobeBusinessPart(companyID: $companyID)"))
        XCTAssertTrue(view.contains("tab: $youTab"))
        XCTAssertTrue(view.contains("tab: $lookTab"))
    }

    func testEveryStorePageHasASharedWayOut() throws {
        let pages: [(String, String)] = [
            ("Features/Store/GoldPacksPage.swift", ".mbScreen("),
            ("Features/Store/BoxView.swift", ".mbScreen("),
            ("Features/Store/BoxStage.swift", "MBRoundButton(icon: .close"),
            ("Features/Store/StoreOfferPage.swift", "MBRoundButton(icon: .back"),
            ("Features/Store/PurchasePage.swift", "MBRoundButton(icon: .back"),
            ("Features/Paywall/PaywallView.swift", "PurchasePageShell(close:"),
            ("Features/Cosmetics/CosmeticTryOn.swift", "MBRoundButton(icon: .back"),
            ("Features/Wardrobe/WardrobeView.swift", ".mbScreen("),
            ("Features/Wardrobe/WardrobeBusinessPart.swift", ".mbScreen("),
            ("Features/Wardrobe/CompanyLookStudio.swift", ".mbScreen(")
        ]
        for (path, control) in pages {
            XCTAssertTrue(try source(path).contains(control), path)
        }
    }
}
