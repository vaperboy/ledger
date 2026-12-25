import XCTest
import CoreGraphics
import GameCore
import Property
import Simulation
@testable import Ledger

@MainActor
final class CityMapLotTests: XCTestCase {
    private func scene(_ code: String, free: Bool = false) throws -> CityMapScene {
        let engine = try GameEngine.newGame(countryCode: code, playerName: "Tester", seed: 4242)
        let city = try XCTUnwrap(engine.cityMap())
        return CityMapScene(places: city.places, filtering: free, matches: { (p: CityPlaceRead) -> Bool in !free || p.status == .free },
                            price: { (_: CityPlaceRead) -> String in "" }, light: CityMapLight(), serial: 1,
                            art: { (p: CityPlaceRead, slot: ArtSlot) -> ArtShape? in CityMapPictures.art(p, slot: slot, engine: engine) })
    }

    func testEveryBuiltPlaceHasAPictureThatStandsInsideItsOwnOutline() throws {
        for code in ["NO", "LT", "US"] {
            let made = try scene(code)
            for item in made.items where !item.landOnly {
                let art = try XCTUnwrap(item.art, item.id), built = try XCTUnwrap(item.built, item.id)
                let front = CityMapScene.front(item, art)
                let wide: Double = art.anchorX * art.scale / CityMapMetrics.unit, deep: Double = (art.width - art.anchorX) * art.scale / CityMapMetrics.unit
                let drawn = CityLotBox(x: front.x - wide, y: front.y - deep, width: wide, depth: deep)
                XCTAssertTrue(CityLots.encloses(built.outline, drawn.grown(-0.001)), item.id)
                XCTAssertEqual(made.footprint(item.id), built.outline.map { made.point($0.x, $0.y) }, item.id)
            }
        }
    }

    func testTheChosenBuildingAndWhatStandsInFrontOfItAreDrawnOverItsOutline() throws {
        let made = try scene("NO")
        for item in made.items.filter({ $0.art != nil }).prefix(60) {
            let over = made.standing(on: item.id)
            XCTAssertEqual(over.first?.art, item.art, item.id)
            let back = made.items.filter { $0.x + $0.y + $0.side < item.x + item.y + item.side && $0.art != nil }.compactMap(\.art?.name)
            XCTAssertTrue(over.dropFirst().allSatisfy { one in !back.contains(one.art.name) || one.art.name.hasPrefix("h|") || one.art.name.hasPrefix("f|") }, item.id)
        }
        XCTAssertTrue(made.standing(on: "nowhere").isEmpty)
    }

    func testEveryBuildingIsDrawnAtOneScale() throws {
        for code in ["NO", "LT", "US"] {
            for item in try scene(code).items where !item.landOnly {
                XCTAssertEqual(try XCTUnwrap(item.art).scale, BuildingComposer.pointsPerPixel * CityLots.drawingScale, accuracy: 1e-9, item.id)
            }
        }
    }

    func testNoBuildingStandsOnTheGroundOfAnotherPlace() throws {
        for code in ["NO", "LT", "US"] {
            let made = try scene(code)
            let grounds: [(id: String, shape: [CityLotPoint], middle: CityLotPoint)] = made.items.map { item in
                if let built = item.built { return (item.id, built.outline, built.base.middle) }
                var spot = CityPlanSpot(x: 0, y: 0, side: Int(item.side), turn: Int(item.turn))
                spot.x = Int((item.x * 1000).rounded())
                spot.y = Int((item.y * 1000).rounded())
                let room = CityLotRoom(spot)
                return (item.id, room.outline, room.middle)
            }
            for (number, one) in grounds.enumerated() {
                for other in grounds.dropFirst(number + 1) where abs(one.middle.x - other.middle.x) < 8 && abs(one.middle.y - other.middle.y) < 8 {
                    XCTAssertFalse(CityLots.overlap(one.shape, other.shape, slack: 0.003), "\(one.id) \(other.id)")
                }
            }
        }
    }

    func testStreetGroundKeepsOffEveryLot() throws {
        for code in ["NO", "LT", "US"] {
            let made = try scene(code)
            let tones: Set<UInt32> = Set([CityLandTones.asphalt, CityLandTones.square, CityLandTones.paving] + CityLandTones.crops)
            let laid: [CityMapPatch] = made.streetGround.filter { tones.contains($0.tone) && $0.width == 0 }
            XCTAssertFalse(laid.isEmpty, code)
            for item in made.items {
                let at: CGPoint = item.built.map { made.point($0.base.middle.x, $0.base.middle.y) } ?? made.point(item.x + item.side / 2, item.y + item.side / 2)
                XCTAssertFalse(laid.contains { $0.box.contains(at) && CityMapScene.contains($0.points, at) }, item.id)
            }
        }
    }

    func testAFilterLeavesPicturedBuildingsStanding() throws {
        let all = try scene("NO"), free = try scene("NO", free: true)
        XCTAssertTrue(free.items.contains { !$0.lifted && $0.art != nil })
        for item in free.items where item.art != nil {
            XCTAssertEqual(item.height, all.items[try XCTUnwrap(all.index[item.id])].height, item.id)
        }
    }

    func testABuildingSiteStandsInsideItsPlot() {
        let art = ArtShape(name: "building.site.1", floors: 0, width: 256, height: 240, anchorX: 128, anchorY: 240, scale: BuildingArtIndex.pointsPerPixel * 2)
        for number in 0..<60 {
            let id = "NO.oslo.1.4.\(number).1"
            let spot = CityPlanSpot(x: 5000, y: 7000, side: 2, turn: number * 3 - 88)
            let fitted = CityMapScene.siteArt(art, id: id, narrow: number % 2 == 0, spot: spot)
            var item = CityMapItem(id: id, area: number % 2 == 0 ? .oldTown : .suburbs, x: 5, y: 7, side: 2, height: 0.04, floors: 1, shade: .mine, lifted: true, free: false,
                                   landOnly: true, tone: 0, label: "")
            item.art = fitted
            item.turn = Double(spot.turn)
            item.works = true
            let base = CityMapScene.base(fitted), front = CityMapScene.front(item, fitted)
            let plot: [CGPoint] = CityMapScene.plotShape(item)
            for corner in CityLotBox(x: front.x - base.wide, y: front.y - base.deep, width: base.wide, depth: base.deep).grown(-0.001).corners {
                XCTAssertTrue(CityMapScene.contains(plot, CGPoint(x: corner.x, y: corner.y)), id)
            }
            XCTAssertGreaterThan(base.wide, 0.4, id)
        }
    }

    func testAHomePictureFollowsItsFloorsAndLargeHomesAreNotAllTheSame() {
        for country in ["NO", "LT", "US", "ES"] {
            for floors in 1...2 {
                let choices = CityHomePictures.ranked(country: country, floorM2: 338, floors: floors, id: "\(country).a.1.4.2.1")
                XCTAssertFalse(choices.isEmpty, country)
                XCTAssertTrue(choices.allSatisfy { $0.storeys == floors }, country)
            }
            let first: Set<Int> = Set((0..<40).compactMap { CityHomePictures.ranked(country: country, floorM2: 338, floors: 2, id: "\(country).a.1.4.\($0).1").first?.level })
            XCTAssertGreaterThan(first.count, 1, country)
        }
        XCTAssertTrue(CityHomePictures.isHouse(floorM2: 338, floors: 1))
        XCTAssertFalse(CityHomePictures.isHouse(floorM2: 900, floors: 2))
        XCTAssertFalse(CityHomePictures.isHouse(floorM2: 240, floors: 4))
    }
}
