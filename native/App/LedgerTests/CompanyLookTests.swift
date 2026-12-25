import XCTest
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
        next.hue = "fin"
        next.sign = .neon
        next.lettering = .classic
        next.save(over: now, companyID: co.id, perks: [], to: &e)
        let saved: BusinessLook = BusinessLook.of(e, try XCTUnwrap(e.state.company(co.id)))
        XCTAssertEqual(saved, next)
    }

    func testEveryLookPartKeepsItsIdentifierAndPageTitle() {
        XCTAssertEqual(BusinessTab.allCases.map(\.identifier), ["company-look-colour", "company-look-icon", "company-look-banner", "company-look-name"])
        XCTAssertEqual(BusinessTab.allCases.map(\.pageTitle), ["Colour", "Logo", "Banner", "Name and sign"])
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

    func testPickingAColourKeepsTheLogoAndASymbolReplacesIt() {
        let worn = BusinessLook().picking("logo.lion")
        XCTAssertEqual(worn.logo, "lion")
        let coloured = worn.picking("hue.fin")
        XCTAssertEqual(coloured.logo, "lion")
        XCTAssertEqual(coloured.hue, "fin")
        XCTAssertEqual(coloured.picking("logo.owl").hue, "fin")
        let symbol = coloured.picking("mark.cafe")
        XCTAssertEqual(symbol.logo, "")
        XCTAssertEqual(symbol.mark, "cafe")
        XCTAssertEqual(symbol.picking("logo.owl").mark, "")
    }

    func testTheLogosComeBeforeTheSymbols() throws {
        let (e, co) = try freshCafe()
        let look = BusinessLook.of(e, co)
        let logos = CompanyLookItems.logos(e, co, look, perks: [])
        let symbols = CompanyLookItems.symbols(e, co, look)
        let ids: [String] = (logos + symbols).map(\.id)
        XCTAssertEqual(ids.first, "mark.")
        let logo = try XCTUnwrap(ids.firstIndex { $0.hasPrefix("logo.") })
        let symbol = try XCTUnwrap(ids.firstIndex { $0.hasPrefix("mark.") && $0 != "mark." })
        XCTAssertLessThan(logo, symbol)
        XCTAssertEqual(logos.count, e.logoChoices(perks: []).count + 1)
        XCTAssertEqual(symbols.count, BusinessEmblem.icons.count)
    }

    func testEveryColourTileIsTheCompanysPaintingUnderThatColour() throws {
        let (e, co) = try freshCafe()
        var look = BusinessLook.of(e, co)
        look.logo = "lion"
        look.hue = "fin"
        let tiles = CompanyLookItems.colours(co, look)
        XCTAssertEqual(tiles.count, BusinessEmblem.colours.count + 1)
        for tile in tiles {
            XCTAssertEqual(tile.art, .painting(banner: look.banner, trade: co.type, hue: String(tile.id.dropFirst(4))), tile.id)
        }
        XCTAssertEqual(tiles.filter(\.worn).map(\.id), ["hue.fin"])
        let trade = try XCTUnwrap(EmblemCatalog.trade(co.type))
        XCTAssertEqual(CompanyPalette.of(hue: "", tradeID: co.type), CompanyPalette.make(top: trade.top, bottom: trade.bottom))
    }

    func testNoBannerShowsThePictureTheCompanyReallyWears() throws {
        let (e, co) = try freshCafe()
        let none = try XCTUnwrap(CompanyLookItems.banners(e, co, BusinessLook.of(e, co)).first)
        XCTAssertEqual(none.id, "banner.")
        XCTAssertEqual(none.art, .painting(banner: "", trade: co.type, hue: nil))
    }

    func testARowWhereEverythingIsOwnedSaysOnlyWhatIsInUse() {
        var item = WardrobeItem(id: "hue.fin", title: "Teal", owned: true, worn: false, how: "", source: .other, rarity: nil, art: .swatch(0))
        XCTAssertEqual(LookChoiceRow.stateText(item, allOwned: true), "")
        XCTAssertEqual(LookChoiceRow.stateText(item, allOwned: false), "Yours")
        item.worn = true
        XCTAssertEqual(LookChoiceRow.stateText(item, allOwned: true), "In use")
    }

    func testTheWornTileIsRingedUntilAnotherIsPicked() {
        let a = WardrobeItem(id: "hue.", title: "Original", owned: true, worn: false, how: "", source: .other, rarity: nil, art: .swatch(0))
        let b = WardrobeItem(id: "hue.fin", title: "Teal", owned: true, worn: true, how: "", source: .other, rarity: nil, art: .swatch(0))
        XCTAssertEqual(LookChoiceRow.ringedID([a, b], pickedID: nil), "hue.fin")
        XCTAssertEqual(LookChoiceRow.ringedID([a, b], pickedID: "hue."), "hue.")
    }
}
