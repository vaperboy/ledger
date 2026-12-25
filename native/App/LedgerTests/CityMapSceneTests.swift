import XCTest
import CoreGraphics
import UIKit
import GameCore
import Property
import Simulation
@testable import Ledger

@MainActor
final class CityMapSceneTests: XCTestCase {
    private func read() throws -> CityMapRead {
        let engine = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        return try XCTUnwrap(engine.cityMap())
    }

    private func scene(_ read: CityMapRead, filter: CityMapFilter = .all) -> CityMapScene {
        CityMapScene(places: read.places, filtering: filter != .all, matches: { (p: CityPlaceRead) -> Bool in filter.keeps(p) },
                     price: { (_: CityPlaceRead) -> String in "1k" }, light: CityMapLight(), serial: 1)
    }

    func testEveryPlaceIsDrawnOnceInsideTheMap() throws {
        let city = try read()
        let made = scene(city)
        XCTAssertEqual(made.items.count, city.places.count)
        XCTAssertEqual(made.index.count, city.places.count)
        let whole = CGRect(origin: .zero, size: made.size)
        XCTAssertTrue(made.items.allSatisfy { whole.contains($0.box) })
        XCTAssertEqual(made.items.map(\.box), scene(city).items.map(\.box))
    }

    func testTappingTheFrontOfAPlaceFindsIt() throws {
        let made = scene(try read())
        for item in made.items.enumerated().filter({ $0.offset % 37 == 0 }).map(\.element) {
            let at = made.point(item.x + item.side / 2, item.y + item.side - CityMapMetrics.inset - 0.02, item.height / 2)
            let found = try XCTUnwrap(made.hit(at, slack: 0), item.id)
            let front = try XCTUnwrap(made.index[found])
            XCTAssertGreaterThanOrEqual(front, try XCTUnwrap(made.index[item.id]), item.id)
        }
        XCTAssertNil(made.hit(CGPoint(x: 2, y: 2), slack: 22))
    }

    func testAFilterLowersEverythingThatDoesNotMatch() throws {
        let city = try read()
        let made = scene(city, filter: .freePlots)
        let plots = Set(city.places.filter { CityMapFilter.freePlots.keeps($0) }.map(\.id))
        XCTAssertFalse(plots.isEmpty)
        for item in made.items {
            XCTAssertEqual(item.lifted, plots.contains(item.id))
            if !item.lifted { XCTAssertLessThanOrEqual(item.height, CityMapMetrics.flatHeight) }
        }
    }

    func testDrawingAScreenOfTheCityIsQuick() throws {
        let made = scene(try read())
        let side = 1170
        let context = try XCTUnwrap(CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.scaleBy(x: 3, y: 3)
        let clip = CGRect(x: made.size.width / 2 - 195, y: made.size.height / 2 - 195, width: 390, height: 390)
        context.translateBy(x: -clip.minX, y: -clip.minY)
        let start = CFAbsoluteTimeGetCurrent()
        CityMapPainter(scene: made, zoom: 1, clip: clip).draw(context)
        let spent = (CFAbsoluteTimeGetCurrent() - start) * 1000
        print("city map screen draw \(made.items.count) places: \(spent) ms")
        XCTAssertLessThan(spent, 250)
    }

    func testPicturedBuildingsAreTallEnoughToTapAndFadeOverFreePlots() throws {
        let city = try read()
        let made = CityMapScene(places: city.places, filtering: false, matches: { (_: CityPlaceRead) -> Bool in true },
                                price: { (_: CityPlaceRead) -> String in "" }, light: CityMapLight(), serial: 1,
                                art: { (p: CityPlaceRead, _: ArtSlot) -> ArtShape? in p.place.floorM2 > 0 ? ArtShape(name: "building.site.1", floors: 1, width: 128, height: 800, anchorX: 64, anchorY: 800) : nil })
        let pictured = try XCTUnwrap(made.items.first { $0.art != nil })
        XCTAssertEqual(pictured.height, CityMapMetrics.height(art: try XCTUnwrap(pictured.art), side: pictured.side), accuracy: 0.001)
        XCTAssertTrue(made.items.contains { $0.faded })
        XCTAssertTrue(made.items.filter(\.faded).allSatisfy { !($0.free && $0.landOnly) })
        XCTAssertEqual(made.order.filter { if case .item = $0 { return true } else { return false } }.count, made.items.count)
    }

    func testAWideBuildingIsDrawnNoWiderThanItsPlot() {
        let wide = ArtShape(name: "b", floors: 3, width: 240, height: 300, anchorX: 120, anchorY: 300)
        let fitted = CityMapScene.fitted(wide, side: 1)
        XCTAssertEqual(fitted.anchorX * fitted.scale, CityMapMetrics.unit, accuracy: 0.001)
        XCTAssertEqual(CityMapScene.fitted(wide, side: 3), wide)
    }

    func testLotsAreNotSquares() throws {
        let made = scene(try read())
        for item in made.items.filter(\.landOnly).prefix(40) {
            let lot = made.footprint(item.id)
            let first = hypot(lot[1].x - lot[0].x, lot[1].y - lot[0].y)
            XCTAssertTrue(lot.indices.contains { abs(hypot(lot[($0 + 1) % lot.count].x - lot[$0].x, lot[($0 + 1) % lot.count].y - lot[$0].y) - first) > 1 }, item.id)
        }
    }

    func testAReadyBuildingStandsOnAPlotThatFitsIt() throws {
        let made = scene(try read())
        let built = made.items.filter { !$0.landOnly }
        XCTAssertFalse(built.isEmpty)
        for item in built.prefix(60) {
            let lot = made.footprint(item.id)
            XCTAssertEqual(lot.count, 4, item.id)
            let sides = lot.indices.map { hypot(lot[($0 + 1) % lot.count].x - lot[$0].x, lot[($0 + 1) % lot.count].y - lot[$0].y) }
            XCTAssertEqual(sides.max() ?? 0, sides.min() ?? 1, accuracy: 0.01, item.id)
            XCTAssertEqual(lot[1].y - lot[0].y, (lot[1].x - lot[0].x) / 2, accuracy: 0.01, item.id)
        }
    }

    func testYourBusinessPinCarriesItsTrade() throws {
        var city = try read()
        let at = try XCTUnwrap(city.places.firstIndex { $0.status == .free && $0.place.floorM2 > 0 })
        city.places[at].status = .mine
        city.places[at].holder = CityHolder(placeID: city.places[at].id, name: "Tester", mine: true, tenure: .own, trade: "cafe")
        let pin = try XCTUnwrap(scene(city).pins.first { $0.trade != nil })
        XCTAssertEqual(pin.trade, "cafe")
        XCTAssertEqual(pin.kind, .business)
    }

    func testEachLayerShowsOnlyThePricesItIsAbout() throws {
        let city = try read()
        func layered(_ layer: CityLayer?) -> [CityMapPin] {
            CityMapScene(places: city.places, filtering: false, matches: { (_: CityPlaceRead) -> Bool in true },
                         price: { (_: CityPlaceRead) -> String in "1k" }, light: CityMapLight(), serial: 1, layer: layer).pins
        }
        XCTAssertTrue(layered(nil).contains { $0.kind == .plot })
        XCTAssertFalse(layered(nil).contains { $0.kind == .place })
        XCTAssertTrue(layered(.prices).contains { $0.kind == .place })
        for layer in [CityLayer.customers, .noise, .traffic] {
            XCTAssertFalse(layered(layer).contains { $0.kind == .plot || $0.kind == .place }, layer.rawValue)
        }
    }

    func testAReloadDrawsOverTheShownMapInsteadOfClearingIt() throws {
        let city = try read()
        let view = CityMapScrollView(frame: CGRect(x: 0, y: 0, width: 390, height: 700))
        view.show(scene(city), selection: nil, aim: CityMapAim())
        let again = CityMapScene(places: city.places, filtering: false, matches: { (_: CityPlaceRead) -> Bool in true },
                                 price: { (_: CityPlaceRead) -> String in "" }, light: CityMapLight(), serial: 2)
        view.show(again, selection: nil, aim: CityMapAim())
        XCTAssertEqual(view.canvas.layer.sublayers?.filter { $0 is CityMapTiles }.count, 2)
    }

    func testAStreetPictureOfNorwayAndLithuaniaIsKept() throws {
        for code in ["NO", "LT"] {
            let engine = try GameEngine.newGame(countryCode: code, playerName: "Tester", seed: 4242)
            let city = try XCTUnwrap(engine.cityMap())
            let made = CityMapScene(places: city.places, filtering: false, matches: { (_: CityPlaceRead) -> Bool in true },
                                    price: { (_: CityPlaceRead) -> String in "" }, light: CityMapLight(), serial: 1,
                                    art: { (p: CityPlaceRead, slot: ArtSlot) -> ArtShape? in CityMapPictures.art(p, slot: slot, engine: engine) })
            let size = CGSize(width: 900, height: 900)
            let clip = CGRect(x: made.size.width / 2 - 450, y: made.size.height / 2 - 450, width: size.width, height: size.height)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            let picture = UIGraphicsImageRenderer(size: size, format: format).image { context in
                context.cgContext.translateBy(x: -clip.minX, y: -clip.minY)
                CityMapPainter(scene: made, zoom: 1, clip: clip, density: 2).draw(context.cgContext)
            }
            XCTAssertTrue(made.items.contains { $0.art != nil }, code)
            let kept = XCTAttachment(image: picture)
            kept.name = "city-street-\(code)"
            kept.lifetime = .keepAlways
            add(kept)
        }
    }
}
