import XCTest
@testable import Ledger

final class BuildingArtTests: XCTestCase {
    private let index = BuildingArtIndex.bundled

    private func composer() throws -> BuildingComposer { try XCTUnwrap(BuildingComposer.bundled) }

    private func request(_ country: String, style: String?, floors: Int, side: Int = 1, seed: Int = 3) -> BuildingRequest {
        BuildingRequest(country: country, style: style, floors: floors, floorM2: 70 * floors, side: side, seed: seed)
    }

    private func made(_ composer: BuildingComposer, _ request: BuildingRequest) -> ArtShape {
        composer.building(request, look: composer.look(request, near: []))
    }

    private func files(_ art: ArtShape) -> [String] { art.parts.flatMap { [$0.file, $0.mask ?? ""] }.filter { !$0.isEmpty } }

    private func exists(_ file: String) -> Bool { FileManager.default.fileExists(atPath: TileSet.folder + "/" + file) }

    func testEveryStyleHasALookForEveryHeightItMayReach() throws {
        let composer = try composer()
        for style in BuildingComposer.styles.keys.sorted() {
            for floors in [1, 2, 3, 5, 7, 8, 11, 16, 40] {
                let art = made(composer, request("NO", style: style, floors: floors))
                XCTAssertFalse(art.parts.isEmpty, "\(style) \(floors)")
                XCTAssertTrue(files(art).allSatisfy(exists), "\(style) \(floors) \(files(art).filter { !exists($0) })")
            }
        }
    }

    func testEveryFloorCountIsDrawnAsAsked() throws {
        let composer = try composer()
        for floors in 1...20 { XCTAssertEqual(made(composer, request("UK", style: "victorian", floors: floors)).floors, floors) }
    }

    func testAddedFloorsMakeThePictureTallerByOneStoreyEach() throws {
        let composer = try composer()
        let low = made(composer, request("FR", style: "haussmann", floors: 3))
        let high = made(composer, BuildingRequest(country: "FR", style: "haussmann", floors: 4, floorM2: 210, side: 1, seed: 3))
        XCTAssertEqual(high.height - low.height, BuildingComposer.bay, accuracy: 6)
    }

    func testTheCompanyBuildingAndTheStagesAreBundled() throws {
        XCTAssertEqual(index.site(progress: 0)?.name, "building.site.1")
        XCTAssertEqual(index.site(progress: 0.99)?.name, "building.site.4")
        XCTAssertEqual(index.sprite("prop.sale")?.name, "prop.sale")
        let composer = try composer()
        for (trade, entry) in composer.set.trades {
            if let firm = entry.firm { XCTAssertNotNil(composer.firm(firm, side: 3), trade) }
            for key in [entry.street, entry.upper].compactMap({ $0 }) {
                XCTAssertTrue(composer.set.tiles[key] != nil || composer.set.interiors["nordic"]?[key] != nil, "\(trade) \(key)")
            }
        }
    }

    func testTheCompanyBuildingComesBeforeTheStyle() throws {
        let composer = try composer()
        let large = request("NO", style: "brick", floors: 1, side: 5)
        XCTAssertEqual(composer.company(trade: "cardealer", request: large)?.name.hasPrefix("f|cardealer|"), true)
        XCTAssertNil(composer.company(trade: "nothing", request: large))
        XCTAssertNil(composer.company(trade: "cafe", request: large))
    }

    func testCompaniesGrowWithTheirPlot() throws {
        let composer = try composer()
        let small = try XCTUnwrap(composer.firm("supermarket", side: 2))
        let large = try XCTUnwrap(composer.firm("supermarket", side: 8))
        XCTAssertGreaterThan(large.width * large.scale, small.width * small.scale)
    }

    func testATenantAboveTheShopIsShown() throws {
        let composer = try composer()
        var asked = request("FR", style: "haussmann", floors: 4)
        asked.tenants = ["cafe", "dental"]
        let art = made(composer, asked)
        XCTAssertTrue(files(art).contains { $0.hasPrefix("cafe.street") })
        XCTAssertTrue(files(art).contains { $0.contains("dental.upper") })
    }

    func testNeighboursOfTheSameHeightCanDiffer() throws {
        let composer = try composer()
        var near: [BuildingLook] = []
        for seed in 0..<12 {
            let look = composer.look(request("NO", style: "brick", floors: 4, seed: seed), near: Array(near.suffix(1)))
            if let last = near.last {
                XCTAssertNotEqual(look.tone, last.tone)
                XCTAssertNotEqual(look.roof, last.roof)
            }
            near.append(look)
        }
    }

    func testEveryCutOutIsBundled() throws {
        XCTAssertGreaterThan(SpriteCatalogue.bundled.sprites.count, 10)
        for sprite in SpriteCatalogue.bundled.sprites {
            XCTAssertNotNil(ArtIndex.url(sprite.name), sprite.name)
        }
        let set = try composer().set
        let loose: [TileSprite] = Array(set.roofs.values) + set.firms.values.flatMap { $0 } + Array(set.homes.values) + Array(set.cars.values) + Array(set.nature.values)
        for sprite in loose {
            XCTAssertTrue(exists(sprite.name(tone: 0)), sprite.name(tone: 0))
        }
        for country in ["NO", "CH", "US", "AE", "JP", "LT"] {
            let land = CityLand.of(country)
            for key in land.peaks + land.woods { XCTAssertNotNil(set.nature[key], key) }
            for key in land.trees { XCTAssertTrue(set.nature[key] != nil || index.sprite(key) != nil, key) }
        }
    }

    func testAStyleWithoutPicturesFallsBackToItsStandInOrTheDrawnBox() throws {
        let composer = try composer()
        XCTAssertFalse(made(composer, request("NO", style: "nothing", floors: 3)).parts.isEmpty)
        XCTAssertNil(index.sprite("building.nothing"))
    }

    func testABakedPictureIsReadyForTheMap() throws {
        let art = made(try composer(), request("NO", style: "brick", floors: 4))
        XCTAssertNotNil(SpriteShelf.shared.image(art, pixels: 128))
    }
}
