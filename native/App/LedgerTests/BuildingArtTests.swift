import XCTest
import CoreGraphics
@testable import Ledger

final class BuildingArtTests: XCTestCase {
    private let index = BuildingArtIndex.bundled

    private func image(_ width: Int, _ height: Int) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try XCTUnwrap(context.makeImage())
    }

    func testEveryStyleHasALookForEveryHeightItMayReach() throws {
        for (country, style) in [("NO", "wooden"), ("NO", "brick"), ("LT", "redbrick"), ("US", "glasstower"), ("KR", "hanok")] {
            for floors in 1...5 {
                let sprite = try XCTUnwrap(index.house(country: country, style: style, floors: floors, seed: 3), "\(country) \(style) \(floors)")
                XCTAssertNotNil(SpriteShelf.shared.image(sprite.name, floors: floors, pixels: 128), sprite.name)
            }
        }
    }

    func testTheCompanyBuildingAndTheStagesAreBundled() {
        XCTAssertEqual(index.company(trade: "cafe")?.name, "building.trade.cafe")
        XCTAssertNil(index.company(trade: nil))
        XCTAssertEqual(index.site(progress: 0)?.name, "building.site.1")
        XCTAssertEqual(index.site(progress: 0.99)?.name, "building.site.4")
        XCTAssertEqual(index.sprite("prop.sale")?.name, "prop.sale")
    }

    func testNeighboursOfTheSameHeightCanDiffer() {
        let names = Set((0..<12).compactMap { index.house(country: "NO", style: "brick", floors: 4, seed: $0)?.name })
        XCTAssertGreaterThan(names.count, 1)
    }

    func testAddedFloorsMakeThePictureTallerByOneStoreyEach() throws {
        let sprite = ArtSprite(name: "a", w: 100, h: 200, anchor: [50, 200], storey: 30, cut: 150, floors: 3, min: 2, max: 6)
        let base = try image(100, 200)
        XCTAssertEqual(ArtStacker.stacked(base, sprite: sprite, floors: 5)?.height, 260)
        XCTAssertEqual(ArtStacker.stacked(base, sprite: sprite, floors: 3)?.height, 200)
        XCTAssertEqual(ArtStacker.stacked(base, sprite: sprite, floors: 2)?.height, 200)
        XCTAssertEqual(index.shape(sprite, floors: 5).anchorY, 260)
        XCTAssertEqual(sprite.added(9), 3)
    }

    func testEveryCutOutIsBundled() {
        XCTAssertGreaterThan(ArtCatalogue.bundled.sprites.count, 300)
        for sprite in ArtCatalogue.bundled.sprites {
            XCTAssertNotNil(ArtIndex.url(sprite.name), sprite.name)
        }
    }

    func testAStyleWithoutPicturesFallsBackToItsStandInOrTheDrawnBox() {
        XCTAssertNil(index.house(country: "NO", style: "nothing", floors: 3, seed: 1))
        XCTAssertNil(index.sprite("building.nothing"))
    }

    func testTheCompanyBuildingComesBeforeTheStyle() throws {
        XCTAssertEqual(index.company(trade: "cardealer")?.name, "building.trade.cardealer")
        XCTAssertNil(index.company(trade: "nothing"))
    }

    func testTheNearestHeightIsUsed() throws {
        let sprites = [2, 6].map { ArtSprite(name: "building.NO.x.\($0)", w: 256, h: 300, anchor: [128, 300], storey: 30, cut: 200, floors: $0, min: $0, max: $0) }
        let made = BuildingArtIndex(ArtCatalogue(trades: [:], sprites: sprites))
        XCTAssertEqual(made.house(country: "NO", style: "x", floors: 3, seed: 5)?.floors, 2)
        XCTAssertEqual(made.house(country: "NO", style: "x", floors: 9, seed: 4)?.floors, 6)
    }
}
