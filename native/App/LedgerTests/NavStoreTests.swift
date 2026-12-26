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

    func testAPrizeAndItsChancesOpenOverTheBoxAndBackReturnsToIt() {
        for page in [NavRoute.storeLook("card.navy"), .boxChances(.cabinet)] {
            let store = GameStore()
            store.tab = .custom
            store.push(.box(.cabinet))
            store.push(page)
            XCTAssertEqual(store.path(for: .custom), [.box(.cabinet), page])
        }
    }

    func testBoxOddsAndPremiumOpenOverTheBattlePass() {
        for page in [NavRoute.boxChances(.free), .passBuy, .passReward(12, true), .passRewards] {
            let store = GameStore()
            store.tab = .company
            store.setPath([.app(.goals)], for: .company)
            store.push(page, hereWhenLocked: true)
            XCTAssertEqual(store.tab, .company)
            XCTAssertEqual(store.path(for: .company), [.app(.goals), page])
        }
    }

    func testTheFreeGoldRaceRowAsksRankingsForTheFriendsRace() throws {
        let store = GameStore()
        store.tab = .custom
        store.setPath([.storePage(.freeGold)], for: .custom)
        store.openFriendRace()
        XCTAssertEqual(store.path(for: .custom), [.storePage(.freeGold), .appTab(.board)])
        XCTAssertTrue(store.takeFriendRaceRequest())
        XCTAssertFalse(store.takeFriendRaceRequest())
        XCTAssertTrue(try source("Features/Rankings/RankingsBoards.swift").contains("takeFriendRaceRequest()"))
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
        XCTAssertTrue(try source("Features/Store/AdGoldBubble.swift").contains("Ad did not finish"))
    }

    func testMyLookShowsTheChosenBackdropBehindTheCharacter() {
        XCTAssertNotNil(SeasonRewards.item(PlayerLook.equippedBackgroundID()), "My look has a picture behind the character")
        XCTAssertLessThan(LookFigure.height(400), 400 * AvatarArt.aspect, "The empty top of the picture is cut off")
    }

    func testTheWardrobeAsksForThePageThatHoldsTheThing() {
        XCTAssertEqual(MyLookAsk.make(part: .appLook, youTab: nil, lookTab: .card).route, .stage(.card, nil))
        XCTAssertEqual(MyLookAsk.make(part: .appLook, youTab: nil, lookTab: .background).route, .stage(.home, nil))
        XCTAssertNil(MyLookAsk.make(part: .businesses, youTab: nil, lookTab: nil).route)
        XCTAssertEqual(MyLookAsk.make(part: .you, youTab: .backdrop, lookTab: nil).route, .stage(.profile, nil))
        XCTAssertEqual(MyLookAsk.make(part: .you, youTab: .flair, lookTab: nil).route, .name(nil))
        XCTAssertEqual(MyLookAsk.make(part: .appLook, youTab: nil, lookTab: .card, pickedID: "card.x").route, .stage(.card, "card.x"))
        XCTAssertEqual(MyLookAsk.make(part: .you, youTab: .flair, lookTab: nil, pickedID: "flair.x").route, .name("flair.x"))
        XCTAssertNil(MyLookAsk.make(part: .appLook, youTab: nil, lookTab: nil).route)
        let hair = MyLookAsk.make(part: .you, youTab: .hair, lookTab: nil)
        XCTAssertEqual(hair.tab, .hair)
        XCTAssertNil(hair.route)
    }

    func testEveryStorePageHasASharedWayOut() throws {
        let pages: [(String, String)] = [
            ("Features/Store/GoldPacksPage.swift", ".mbScreen("),
            ("Features/Store/BoxView.swift", ".mbScreen("),
            ("Features/Store/BoxStage.swift", "MBRoundButton(icon: .close"),
            ("Features/Store/StoreOfferPage.swift", "MBRoundButton(icon: .back"),
            ("Features/Store/PurchasePage.swift", "MBRoundButton(icon: .back"),
            ("Features/Store/StoreLookPage.swift", ".mbScreen("),
            ("Features/Store/StorePages.swift", ".mbScreen("),
            ("Features/Cosmetics/CosmeticTryOn.swift", "MBRoundButton(icon: .back"),
            ("Features/Wardrobe/WardrobeView.swift", ".mbScreen("),
            ("Features/Wardrobe/MyLookPages.swift", ".mbScreen("),
            ("Features/Wardrobe/CompanyLookPage.swift", ".mbScreen("),
            ("Features/Wardrobe/CompanyLookPages.swift", ".mbScreen(")
        ]
        for (path, control) in pages {
            XCTAssertTrue(try source(path).contains(control), path)
        }
    }
}
