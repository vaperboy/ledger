import XCTest
import Simulation
@testable import Ledger

@MainActor
final class StoreWordsTests: XCTestCase {
    func testTheGoldRuleSaysWhatTheAuctionKeeps() {
        XCTAssertTrue(StoreText.goldRule.contains("The auction keeps"))
        XCTAssertFalse(StoreText.goldRule.contains("economy"))
    }

    func testNoSeasonIsNamedLikeAPlan() {
        let plans: Set<String> = Set(StorePlan.allCases.map { plain($0.title) })
        for season in SeasonCatalog.all {
            XCTAssertFalse(plans.contains(plain(season.name)), season.name)
            XCTAssertNotEqual(plain(season.name), plain("Founder Edition"))
        }
    }

    func testTheOldTownRoofNamesAPlaceAndNotACountryKind() throws {
        let roof = try XCTUnwrap(GoldCosmetics.cosmetic("style.oldtown"))
        XCTAssertFalse(roof.item.detail.contains("Canadian countries"))
    }

    func testAMatchingSetDrawsOnlyWhatItSells() {
        let backdrops: [GoldCosmetic] = GoldCosmetics.everything.filter { $0.item.kind == .backdrop }
        XCTAssertFalse(StoreSetStage.showsHomePanel(backdrops))
        XCTAssertFalse(StoreSetStage.showsCard(backdrops))
    }

    func testTheStoreUsesTheGameNameWhenNoNameIsSaved() {
        let before: String = StorePlayer.gameName
        defer { StorePlayer.gameName = before }
        StorePlayer.gameName = "Kari"
        XCTAssertEqual(StorePlayer.name, ProfileLocal.shared.shown("Kari"))
    }

    func testTheResultSaysWhatWasOpenedAndWon() {
        XCTAssertEqual(BoxWords.opened(1, .elite, mixed: false), "You opened an " + BoxKind.elite.title)
        XCTAssertEqual(BoxWords.opened(3, .elite, mixed: true), "You opened 3 boxes")
        XCTAssertEqual(BoxWords.got(10), "You got 10 prizes")
        XCTAssertEqual(BoxWords.yours("Teal card"), "The Teal card is yours")
    }

    func testEveryStoreRuleHasATitle() {
        XCTAssertEqual(StoreRulesPage.titles.count, LootBoxInfoContent.rules.count)
    }

    func testAChestSaysItsChanceOfSomethingBetter() {
        XCTAssertEqual(StoreChances.betterText(.elite), "100%")
        XCTAssertEqual(StoreChances.headline(.elite), "Always rare or better")
    }

    private func plain(_ name: String) -> String {
        name.lowercased().replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "\u{2019}", with: "")
            .split(separator: " ").map { $0.hasSuffix("s") ? String($0.dropLast()) : String($0) }.joined(separator: " ")
    }
}
