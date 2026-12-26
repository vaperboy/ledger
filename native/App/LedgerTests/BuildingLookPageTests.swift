import XCTest
import GameCore
import Simulation
import Businesses
@testable import Ledger

@MainActor
final class BuildingLookPageTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int) {
        let e = try GameEngine.showcase(wealthy: true)
        let co = try XCTUnwrap(e.state.liveCompanies.first { e.premisesLookRead(companyID: $0.id) != nil })
        return (e, co.id)
    }

    func testSummaryShowsTheEnginesPrices() throws {
        let (e, id) = try cafe()
        let s = try XCTUnwrap(BuildingLookSummary.make(e, companyID: id))
        XCTAssertEqual(s.read, e.premisesLookRead(companyID: id))
        XCTAssertEqual(s.cash, e.state.cash)
        XCTAssertNotNil(s.base)
    }

    func testAChoiceSaysWhatItDoes() throws {
        let (e, id) = try cafe()
        let s = try XCTUnwrap(BuildingLookSummary.make(e, companyID: id))
        var green = try XCTUnwrap(s.read?.choices.first { $0.id == "roof.green" })
        XCTAssertEqual(BuildingLookText.line(green, currency: s.currency), "Less power")
        green.owned = true
        XCTAssertEqual(BuildingLookText.line(green, currency: s.currency), "Yours")
        green.weeksLeft = 2
        XCTAssertEqual(BuildingLookText.line(green, currency: s.currency), "Ready in 2 weeks")
    }

    func testPlantsAndLightsAreAddedToThePicture() throws {
        let (e, id) = try cafe()
        let base = try XCTUnwrap(BuildingLookSummary.make(e, companyID: id)?.base)
        let composer = try XCTUnwrap(BuildingComposer.bundled)
        var shown = PremisesLookShown(look: PremisesLook(), week: 0)
        let bare = PremisesArt.shape(base, shown: shown, composer: composer, month: 9)
        shown.plants = PremisesLooks.item("plants.hedge")
        shown.lights = PremisesLooks.item("lights.lamps")
        let dressed = PremisesArt.shape(base, shown: shown, composer: composer, month: 9)
        XCTAssertGreaterThan(dressed.parts.count, bare.parts.count)
        XCTAssertNotEqual(dressed.name, bare.name)
    }

    func testEveryTileInTheCatalogueIsInTheApp() throws {
        let tiles = try XCTUnwrap(LookTiles.bundled)
        let composer = PremisesArt.composer(try XCTUnwrap(BuildingComposer.bundled))
        for item in PremisesLooks.items where item.slot != .wall && item.slot != .lawn {
            let art = try XCTUnwrap(item.art, item.id)
            XCTAssertNotNil(composer.set.roofs[art] ?? composer.set.nature[art], item.id)
        }
        for sprite in Array(tiles.roofs.values) + Array(tiles.nature.values) {
            XCTAssertTrue(FileManager.default.fileExists(atPath: TileSet.folder + "/" + sprite.name(tone: 0)), sprite.name(tone: 0))
        }
    }

    func testWinterAddsSnowAndLampsGiveLight() throws {
        let (e, id) = try cafe()
        let base = try XCTUnwrap(BuildingLookSummary.make(e, companyID: id)?.base)
        let composer = try XCTUnwrap(BuildingComposer.bundled)
        var shown = PremisesLookShown(look: PremisesLook(), week: 0)
        shown.followSeason = false
        shown.lights = PremisesLooks.item("lights.lamps")
        let day = PremisesArt.shape(base, shown: shown, composer: composer, month: 0)
        XCTAssertFalse(PremisesArt.lamps(day).isEmpty)
        shown.scene = .winter
        let winter = PremisesArt.shape(base, shown: shown, composer: composer, month: 0)
        XCTAssertTrue(winter.parts.contains { $0.file == "look.season.snowpile.webp" })
    }

    func testAStyleSaysHowItIsGot() {
        XCTAssertEqual(BuildingLookText.styleLine(owned: false, gold: 120), "120 gold")
        XCTAssertEqual(BuildingLookText.styleLine(owned: false, gold: nil), "From boxes")
        XCTAssertEqual(BuildingLookText.styleLine(owned: true, gold: 60), "Yours")
    }

    func testAPlotTileSaysWhatItCostsOrThatThereIsNoRoom() throws {
        let item = try XCTUnwrap(PremisesLooks.item("trees.linden"))
        var choice = PremisesLookChoice(item: item, price: 100, owned: false, chosen: false, seats: 0, weeksLeft: 0)
        let currency = try GameEngine.showcase(wealthy: true).currency(for: XCTUnwrap(try GameEngine.showcase(wealthy: true).state.liveCompanies.first))
        XCTAssertEqual(PlotLookText.line(choice, fits: true, currency: currency), currency.compact(100))
        choice.owned = true
        XCTAssertEqual(PlotLookText.line(choice, fits: true, currency: currency), "Yours")
        choice.chosen = true
        XCTAssertEqual(PlotLookText.line(choice, fits: false, currency: currency), "No room")
    }

    func testAHomeBusinessIsToldWhereItWorksAndCanFindAPlace() throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 11, story: .fresh, tradeID: "tutor", tutorial: false)
        let id = try XCTUnwrap(e.state.companies.first).id
        XCTAssertNil(e.premisesLookRead(companyID: id))
        let s = try XCTUnwrap(BuildingLookSummary.make(e, companyID: id))
        XCTAssertTrue(s.atHome)
        XCTAssertTrue(s.offersPlace)
        XCTAssertEqual(BuildingLookText.emptyLine(s), "This business works from home. Rent a place to choose how it looks.")
        XCTAssertEqual(BuildingLookText.tileNote(e, companyID: id), "Needs a rented place")
        XCTAssertEqual(BuildingLookText.noPlaceTitle, "Your place")
        XCTAssertEqual(BuildingLookText.findPlace, "Find a place")
    }

    func testABusinessWithAPlaceHasNoNoteOnItsTiles() throws {
        let (e, id) = try cafe()
        XCTAssertEqual(BuildingLookText.tileNote(e, companyID: id), "")
        XCTAssertFalse(try XCTUnwrap(BuildingLookSummary.make(e, companyID: id)).offersPlace)
    }
}
