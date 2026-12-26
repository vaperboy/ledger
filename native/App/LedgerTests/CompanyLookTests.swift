import XCTest
import SwiftUI
import GameCore
import Simulation
import Businesses
@testable import Ledger

@MainActor
final class CompanyLookTests: XCTestCase {
    private func freshCafe() throws -> (GameEngine, Company) {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 11, story: .fresh, tradeID: "cafe", tutorial: true)
        return (e, try XCTUnwrap(e.state.companies.first))
    }

    func testSavingALookWritesOnlyWhatChanged() throws {
        var (e, co) = try freshCafe()
        let now: BusinessLook = BusinessLook.of(e, co)
        XCTAssertEqual(now.sign, .board)
        XCTAssertEqual(now.lettering, .clean)
        var next: BusinessLook = now
        next.logo = "wave"
        next.sign = .neon
        next.lettering = .classic
        next.save(over: now, companyID: co.id, perks: [], to: &e)
        let saved: BusinessLook = BusinessLook.of(e, try XCTUnwrap(e.state.company(co.id)))
        XCTAssertEqual(saved, next)
    }

    func testCompanyLookHasThreePartsAndNoColourPart() {
        XCTAssertEqual(BusinessTab.allCases.map(\.identifier), ["company-look-logo", "company-look-banner", "company-look-name"])
    }

    func testTheSharedLookCarriesTheSign() throws {
        var (e, co) = try freshCafe()
        _ = e.setCompanySign(companyID: co.id, style: .painted, lettering: .hand)
        let shared: [CompanyLookShare] = OnlineSession.companyLooks(e)
        for l in shared where l.id == "own.\(co.id)" {
            XCTAssertEqual(l.signStyle, .painted)
            XCTAssertEqual(l.signLettering, .hand)
        }
        let old = Data(#"{"id":"own.1","logo":"","hue":"","mark":"","trade":"cafe"}"#.utf8)
        let decoded: CompanyLookShare = try JSONDecoder().decode(CompanyLookShare.self, from: old)
        XCTAssertEqual(decoded.signStyle, .board)
        XCTAssertEqual(decoded.signLettering, .clean)
    }

    func testRankingsRowFallsBackWithoutAStanding() {
        XCTAssertEqual(CompanyShowPlace.rankings.detail(nil), "Against other players")
        XCTAssertEqual(CompanyShowPlace.rankings.detail(CompanyTradeStanding(rank: 4, total: 9, trade: "Cafe", city: "Bristol")), "4th cafe in Bristol")
    }

    func testWhereItShowsListsFivePlacesInOrder() {
        XCTAssertEqual(CompanyShowPlace.allCases.map(\.link), ["Map", "Profile", "Rankings", "Market", "Group"])
    }

    func testEveryCompanyTileIsADrawnLogo() throws {
        let (e, co) = try freshCafe()
        let logos = CompanyLogoItem.all(e, co, worn: e.companyLogoID(companyID: co.id), perks: [])
        XCTAssertEqual(logos.count, LogoCatalogue.all.count)
        XCTAssertEqual(logos.first?.worn, true)
        XCTAssertTrue(logos.allSatisfy { TradeArt.logo($0.id) != nil })
        XCTAssertEqual(LogoTile.drawn(logoID: "", tradeID: co.type), e.companyLogoID(companyID: co.id))
        XCTAssertEqual(LogoTile.drawn(logoID: "lion", tradeID: co.type), "lion")
    }

    func testNoBannerStaysAChoiceAndBuyableBannersShowTheirPrice() throws {
        let (e, co) = try freshCafe()
        let banners = CompanyBannerItem.all(e, co, worn: "")
        XCTAssertEqual(banners.first?.id, "")
        XCTAssertEqual(banners.first?.label, "In use")
        XCTAssertTrue(banners.contains { !$0.owned && $0.price != nil })
    }

    func testTheColoursComeFromTheBanner() throws {
        let (_, co) = try freshCafe()
        let banner = try XCTUnwrap(GoldCosmetics.cosmetic("gold.backdrop.cafeterrace")).item
        XCTAssertEqual(CompanyPalette.of(hue: banner.id, tradeID: co.type), CompanyPalette.make(top: banner.colors[0], bottom: banner.colors[1]))
        let trade = try XCTUnwrap(EmblemCatalog.trade(co.type))
        XCTAssertEqual(CompanyPalette.of(hue: "", tradeID: co.type), CompanyPalette.make(top: trade.top, bottom: trade.bottom))
    }

    func testTheWaitForANewNameSaysWhenItCanChange() {
        let words = CompanyLookWords.wait(weeks: 19)
        XCTAssertTrue(words.contains("change it again"))
        XCTAssertTrue(words.contains("19 game weeks"))
        XCTAssertEqual(CompanyLookWords.head(now: BusinessLook(), shown: BusinessLook(), tab: .name, logo: nil, banner: nil, renameWait: 19).detail, words)
    }

    func testTheRowSaysOnlyWhatCostsGold() {
        var item = WardrobeItem(id: "a", title: "Teal", owned: true, worn: true, how: "", source: .other, rarity: nil, art: .swatch(0))
        XCTAssertEqual(LookChoiceRow.priceText(item), "")
        item.owned = false
        item.worn = false
        XCTAssertEqual(LookChoiceRow.priceText(item), "")
        item.price = 15
        XCTAssertEqual(LookChoiceRow.priceText(item), StoreText.gold(15))
    }

    func testALockedThingTriedOnIsNeverWornWithTheNextChoice() throws {
        let worn = AvatarLook()
        let style = try XCTUnwrap(AvatarParts.hairStyles.first { $0.id != worn.hair })
        let lockedHair = WardrobeItem(id: style.itemID, title: "Locked", owned: false, worn: false, how: "Cosmetic boxes", source: .boxes, rarity: nil, art: .head(worn))
        let colour = WardrobeItem(id: "colour.2", title: "Colour", owned: true, worn: false, how: "", source: .other, rarity: nil, art: .swatch(0))
        var trial = LookTrial()
        trial.pick(lockedHair, over: worn)
        XCTAssertNil(trial.wearing(lockedHair, over: worn))
        trial.pick(colour, over: worn)
        XCTAssertNil(trial.locked)
        XCTAssertEqual(trial.wearing(colour, over: worn), worn.applying(colour))
        XCTAssertEqual(trial.wearing(colour, over: worn)?.hair, worn.hair)
    }

    func testTheCompanyMenuHasEightWaysInAndNoColourOne() {
        let ids = CompanyLookTile.all(parts: BuildingLookPart.allCases).map(\.id)
        XCTAssertEqual(ids, ["company-look-logo", "company-look-banner", "company-look-name", "company-look-walls", "company-look-roof",
                             "company-look-season", "company-look-styles", "company-where"])
        XCTAssertEqual(CompanyLookTile.all(parts: [.outside, .season]).count, 6)
    }

    func testAnOwnedRoofStyleCanStillBePutOn() throws {
        let e = try GameEngine.showcase(wealthy: true)
        let composer = try XCTUnwrap(BuildingComposer.bundled)
        let co = try XCTUnwrap(e.state.liveCompanies.first { (c: Company) -> Bool in
            guard let read = e.premisesLookRead(companyID: c.id), !e.showsBuildingLooks(companyID: c.id),
                  let base = PremisesArt.base(e, companyID: c.id, building: read.building, country: read.country) else { return false }
            return !PremisesArt.oneDesign(base, composer: composer)
                && PremisesLooks.items.contains { $0.isSpecial && $0.slot == .roof && $0.fits(country: read.country) }
        })
        let read = try XCTUnwrap(e.premisesLookRead(companyID: co.id))
        let style = try XCTUnwrap(PremisesLooks.items.first { $0.isSpecial && $0.slot == .roof && $0.fits(country: read.country) })
        let owned: [String] = CompanyLookTile.of(e, companyID: co.id, owns: { $0 == style.id }).map(\.id)
        XCTAssertTrue(owned.contains("company-look-styles"))
        XCTAssertFalse(owned.contains("company-look-walls"))
        XCTAssertFalse(owned.contains("company-look-roof"))
        XCTAssertFalse(CompanyLookTile.of(e, companyID: co.id, owns: { _ in false }).map(\.id).contains("company-look-styles"))
    }

    func testTheSkipButtonNamesBothPrices() throws {
        let page = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Ledger/Features/Company/CompanyRename.swift"), encoding: .utf8)
        XCTAssertTrue(page.contains("Text(\"Change now: \\(price) and\")"))
        XCTAssertTrue(page.contains("Text(\"\\(Self.skipPrice)\")"))
        XCTAssertTrue(page.contains("Text(\"Pay \\(price) and change it\")"))
    }

    func testAWornOrLockedLogoKeepsItsName() {
        let locked = CompanyLogoItem(id: "owl", name: "Owl", unlocked: false, worn: false, source: .box("rare"), usedOn: nil)
        XCTAssertEqual(locked.name, "Owl")
        XCTAssertEqual(locked.tileLine, "In boxes")
        XCTAssertEqual(CompanyLogoItem(id: "leaf", name: "Leaf", unlocked: true, worn: false, source: .free, usedOn: nil).tileLine, "Yours")
    }

    func testABankCardTriedOnHomeStaysACardPage() {
        XCTAssertEqual(LookSide.card.switches, [.card, .home])
        XCTAssertEqual(LookSide.home.switches, [.home, .profile])
        XCTAssertEqual(LookSide.profile.switches, [])
        XCTAssertEqual(LookSide.card.pageTitle, "Bank card")
    }

    func testTheWornTileIsRingedUntilAnotherIsPicked() {
        let a = WardrobeItem(id: "a", title: "Original", owned: true, worn: false, how: "", source: .other, rarity: nil, art: .swatch(0))
        let b = WardrobeItem(id: "b", title: "Teal", owned: true, worn: true, how: "", source: .other, rarity: nil, art: .swatch(0))
        XCTAssertEqual(LookChoiceRow.ringedID([a, b], pickedID: nil), "b")
        XCTAssertEqual(LookChoiceRow.ringedID([a, b], pickedID: "a"), "a")
    }

    func testMyThingsCountsWhatIsOwned() {
        let rows = MyThings.rows(clothes: ("Blazer", 6), cards: ("Gold", 3), backdrops: ("City night", 3), emblems: ("Crown", 2), pictures: ("Marina", 1),
                                 forCompanies: ("Wave logo", 2), badges: 2)
        XCTAssertEqual(MyThings.heading(rows), "19 things are yours")
        XCTAssertEqual(rows.map(\.title), ["Clothes", "Bank cards", "Backdrops", "Emblems", "Card pictures", "For your companies", "Badges"])
        XCTAssertNil(rows.first { (t: MyThing) -> Bool in t.id == "companies" }?.route)
    }

    func testTheShelfIsNamedForWhatItHolds() {
        XCTAssertFalse(ProfileShelfSection.title.lowercased().contains("trophy"))
    }

    func testAPaintedCardWearsNoSymbolAndFillsItsNiche() throws {
        let painted = try XCTUnwrap(CardCatalog.all.first { CardThumb.art($0) != nil })
        XCTAssertFalse(CardThumb.stampsSymbol(painted))
        XCTAssertGreaterThanOrEqual(NicheCell.cardWidth(niche: 100), 85)
    }

    func testTheGoldPillAndProfilePillGrowWithLargeText() {
        let pill = UIHostingController(rootView: ProfilePill(title: "Records", isOn: false).environment(\.dynamicTypeSize, .accessibility5))
        let text = UIHostingController(rootView: Text("Records").mbText(.buttonS, color: MB.ink).fixedSize().environment(\.dynamicTypeSize, .accessibility5))
        let room = CGSize(width: 400, height: 1000)
        XCTAssertGreaterThanOrEqual(pill.sizeThatFits(in: room).height, text.sizeThatFits(in: room).height + 8)
    }

    func testTheBuildingLookSaysWhatIsShown() {
        XCTAssertEqual(BuildingLookText.wallsHeadline(trying: "White"), "You are trying white walls.")
        XCTAssertEqual(BuildingLookText.wallsHeadline(trying: nil), "These are the walls as built.")
        XCTAssertEqual(BuildingLookText.seasonHeadline(.evening, trade: "Cafe"), "This is your cafe in the evening.")
    }
}
