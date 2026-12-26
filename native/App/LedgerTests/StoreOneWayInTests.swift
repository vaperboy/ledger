import XCTest
import Foundation
import Simulation
@testable import Ledger

@MainActor
final class StoreOneWayInTests: XCTestCase {
    private static let app: URL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger")

    private func source(_ path: String) throws -> String {
        try String(contentsOf: Self.app.appendingPathComponent(path), encoding: .utf8)
    }

    private func all() throws -> [(name: String, text: String)] {
        let found = try XCTUnwrap(FileManager.default.enumerator(at: Self.app, includingPropertiesForKeys: nil))
        return try found.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }.map { (file: URL) -> (name: String, text: String) in
            (file.lastPathComponent, try String(contentsOf: file, encoding: .utf8))
        }
    }

    private func files(with words: String, in sources: [(name: String, text: String)]) -> [String] {
        sources.filter { $0.text.contains(words) }.map(\.name).sorted()
    }

    func testTheSecondPagesAreGone() throws {
        let sources = try all()
        XCTAssertGreaterThan(sources.count, 100)
        for name in ["PremiumPassPage", "PaywallView", "PaywallHost", "PaywallRequest", "ProMemberCard", "LootBoxInfoSheet", "LootBoxInfoContent", "BoxOddsTable", "StoreBeyond",
                     "PieceGrid", "ArtifactRow", "RarityTag", "StoreRow("] {
            XCTAssertEqual(files(with: name, in: sources), [], name)
        }
    }

    func testOnePageSellsOneLook() throws {
        let sources = try all()
        XCTAssertEqual(files(with: "StoreLookPage(id:", in: sources), ["CompanyRouteDestinations.swift", "StoreLookPage.swift"])
        XCTAssertEqual(files(with: "CosmeticTryOn(request:", in: sources), ["CosmeticTryOn.swift"])
        XCTAssertEqual(files(with: ".cosmeticTryOn(", in: sources), ["StoreLookPage.swift"])
        let preview = try source("Features/Cosmetics/CosmeticTryOn.swift")
        for word in [".buy(", "Buy", "StorePurchase", ".equip(", "setAvatar"] { XCTAssertFalse(preview.contains(word), word) }
        for file in ["Features/Wardrobe/WardrobeView.swift", "Features/Wardrobe/MyLookPages.swift"] {
            let text = try source(file)
            XCTAssertTrue(text.contains(".storeLookPage($selling)"), file)
            for word in ["StorePurchase", "session.buy(", "ShortOfGoldCard"] { XCTAssertFalse(text.contains(word), file + " " + word) }
        }
        for file in ["Features/Store/StoreShelves.swift", "Features/Store/StoreLookShelf.swift", "Features/Store/BoxView.swift"] {
            let text = try source(file)
            for word in ["ask(.deal", "ask(.limited", "ask(.cosmetic"] { XCTAssertFalse(text.contains(word), file + " " + word) }
        }
        XCTAssertFalse(try source("Features/Store/StoreSets.swift").contains("ask(.cosmetic"))
    }

    func testOneRuleGivesThePriceOfALook() throws {
        let sources = try all()
        XCTAssertEqual(files(with: "source == .store ? StoreRotation.price", in: sources), [])
        XCTAssertEqual(files(with: "StorePrices {", in: sources), ["StorePrices.swift"])
        let prices = StorePrices()
        for deal in StoreSession.shared.deals { XCTAssertEqual(prices.price(deal.id), deal.price, deal.id) }
        let deals: Set<String> = Set(StoreSession.shared.deals.map(\.id))
        for pick in StoreSession.shared.limited where !deals.contains(pick.id) { XCTAssertEqual(prices.price(pick.id), pick.price, pick.id) }
        let special: Set<String> = deals.union(StoreSession.shared.limited.map(\.id))
        for look in GoldCosmetics.everything where look.source == .store && !special.contains(look.id) {
            XCTAssertEqual(prices.price(look.id), GoldCosmetics.isDrawn(look.id) ? StoreRotation.price(look) : nil, look.id)
        }
    }

    func testEveryLookOnAStoreShelfHasAPageWithAPrice() {
        let prices = StorePrices()
        let pool: [GoldCosmetic] = StoreRotation.eligible()
        for shelf in StoreCollection.allCases {
            for look in StoreCollection.items(kind: shelf.kind, pool: pool, owned: []) {
                XCTAssertNotNil(prices.price(look.id), look.id)
                XCTAssertNotNil(SeasonRewards.item(look.id) ?? GoldCosmetics.cosmetic(look.id)?.item, look.id)
            }
        }
        for card in StoreLooks.bankCards + StoreLooks.backgrounds { XCTAssertNotNil(SeasonRewards.item(card.id) ?? GoldCosmetics.cosmetic(card.id)?.item, card.id) }
    }

    func testMoreLooksNeverShowsTheLookOnThePage() throws {
        let look = try XCTUnwrap(GoldCosmetics.everything.first { $0.source == .store && $0.item.kind == .bankCard })
        let more = StoreMore.looks(like: look.item, event: [])
        XCTAssertFalse(more.isEmpty)
        XCTAssertLessThanOrEqual(more.count, StoreMore.most)
        XCTAssertFalse(more.contains { $0.id == look.id })
        XCTAssertTrue(more.allSatisfy { $0.item.kind == .bankCard })
    }

    func testTheAmountOnTopIsTheOneWayToTheGoldPage() throws {
        let front = try source("Features/Store/StoreApp.swift")
        XCTAssertTrue(front.contains("MBGoldPill(id: \"store\", open: { store.openStoreGold() })"))
        XCTAssertFalse(try source("Features/Store/StoreFront.swift").contains("store-door-gold"))
        let pill = try source("Design/Components/MBGoldPill.swift")
        XCTAssertTrue(pill.contains(".goldPacksPage(isPresented:"))
        XCTAssertFalse(pill.contains("selectTab"))
    }

    func testTheSeasonPassPageHasNoLinkToTheBattlePass() throws {
        let shelf = try source("Features/Store/StorePassShelf.swift")
        for word in ["openPass", "openGoals", "store-open-pass"] { XCTAssertFalse(shelf.contains(word), word) }
        let pages = try source("Features/Store/StorePages.swift")
        let page = try XCTUnwrap(pages.range(of: "struct StoreSeasonPassPage"))
        let end = try XCTUnwrap(pages.range(of: "struct StoreLegalFooter"))
        XCTAssertFalse(pages[page.lowerBound..<end.lowerBound].contains("openGoals"))
        XCTAssertTrue(try source("Features/Goals/GoalsApp.swift").contains("store.push(.storePage(.pass)"))
    }

    func testThePassPageShowsWhatWaitsBeforeAndAfterBuying() throws {
        let shelf = try source("Features/Store/StorePassShelf.swift")
        for words in ["gifts(\"Yours right now\")", "gifts(claimable ? \"Waiting for you\" : \"Yours right now\")"] { XCTAssertTrue(shelf.contains(words), words) }
    }

    func testAnItemThatCostsTooMuchStillPointsAtFreeGold() throws {
        let page = try source("Features/Store/StoreLookPage.swift")
        XCTAssertTrue(page.contains("onFree: freeGold"))
        XCTAssertTrue(page.contains("store.push(.storePage(.freeGold))"))
    }

    func testClothesAreWordsAndTheRaceIsInRankings() throws {
        let pages = try source("Features/Store/StorePages.swift")
        for word in [".customise", "FriendsScreen", "case friends"] { XCTAssertFalse(pages.contains(word), word) }
        XCTAssertTrue(pages.contains("Text(\"Clothes and hair are in My look, on your Profile.\")"))
        XCTAssertTrue(pages.contains("store.openFriendRace()"))
    }

    func testTheClubFlairAndTheAdFreeDayStandOnThePlans() throws {
        XCTAssertFalse(try source("Features/Store/ProPlans.swift").contains("clubRow"))
        XCTAssertTrue(try source("Features/Store/PurchasePage.swift").contains("ClubFlairs("))
        XCTAssertEqual(files(with: "watchForPass()", in: try all()), ["AdCoordinator.swift", "StorePages.swift"])
    }

    func testOneChancesPagePerBox() throws {
        let sources = try all()
        XCTAssertEqual(files(with: "StoreBoxChancesPage(", in: sources), ["CompanyRouteDestinations.swift"])
        XCTAssertEqual(files(with: ".boxChances(", in: sources), ["BattlePassPage.swift", "BoxView.swift", "CompanyRouteDestinations.swift", "NavigationRoutes.swift"])
        let rules = try source("Features/Store/StoreRulesPage.swift")
        XCTAssertFalse(rules.contains("store.push("))
        XCTAssertTrue(rules.contains("identifier: \"store-rules-boxes\") { dismiss() }"))
        XCTAssertEqual(BoxChances.sizes(.free), [.free, .cabinet])
        XCTAssertEqual(BoxChances.sizes(.grand), [.cabinet, .grand, .elite])
        XCTAssertEqual(BoxChances.headline(.free), "Free from the Season Pass")
        XCTAssertEqual(BoxChances.run(1), "1 box in a row with nothing rare")
    }

    func testMoreSaysWhenThePlanRenews() throws {
        XCTAssertTrue(try source("Features/Store/StorePages.swift").contains("ent.plusRenews"))
        XCTAssertFalse(try source("Features/Settings/SettingsPlanCard.swift").contains("settings-see-plans"))
    }
}
