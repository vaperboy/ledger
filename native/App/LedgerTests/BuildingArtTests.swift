import XCTest
@testable import Ledger

final class BuildingArtTests: XCTestCase {
    private let shelf: Set<String> = ["building.brick.2", "building.brick.4", "building.brick.8", "building.brick.12", "building.trade.cafe"]

    private func name(_ style: String?, _ floors: Int, _ trade: String? = nil) -> String? {
        BuildingArt.name(style: style, floors: floors, trade: trade, has: { shelf.contains($0) })
    }

    func testTheCompanyBuildingComesBeforeTheStyle() {
        XCTAssertEqual(name("brick", 4, "cafe"), "building.trade.cafe")
        XCTAssertEqual(name("brick", 4, "law"), "building.brick.4")
    }

    func testTheNearestHeightIsUsed() {
        XCTAssertEqual(name("brick", 1), "building.brick.2")
        XCTAssertEqual(name("brick", 3), "building.brick.2")
        XCTAssertEqual(name("brick", 7), "building.brick.8")
        XCTAssertEqual(name("brick", 30), "building.brick.12")
    }

    func testAStyleWithoutPicturesFallsBackToItsStandInOrTheDrawnBox() {
        XCTAssertEqual(name("georgian", 4), "building.brick.4")
        XCTAssertNil(name("glasstower", 4))
        XCTAssertNil(name(nil, 4))
    }

    func testEveryCutOutIsBundled() {
        for art in ["building.brick.2", "building.brick.4", "building.brick.8", "building.brick.12", "building.trade.cafe",
                    "building.trade.cardealer", "building.trade.furniture", "building.trade.hotel", "prop.sale", "prop.maple"] {
            XCTAssertNotNil(SpriteShelf.shared.aspect(art), art)
            XCTAssertNotNil(SpriteShelf.shared.image(art, pixels: 64), art)
        }
    }
}
