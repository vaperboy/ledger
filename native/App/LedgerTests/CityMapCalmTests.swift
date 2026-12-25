import XCTest
import CoreGraphics
import GameCore
import Property
import Simulation
@testable import Ledger

final class CityMapCalmTests: XCTestCase {
    private let far: CGFloat = 0.25, middle: CGFloat = 0.8, close: CGFloat = 2

    private func content(layer: CityLayer? = nil, searching: Bool = false) -> CityMapContent {
        var made = CityMapContent(layer: layer, searching: searching)
        made.labels = (0..<60).map { CityMapAreaLabel(name: "Hill \($0)", at: CGPoint(x: Double($0 % 8) * 260, y: Double($0 / 8) * 200)) }
        var pins: [CityMapPin] = (0..<400).map { (n: Int) -> CityMapPin in
            CityMapPin(at: CGPoint(x: Double(n % 20) * 90, y: Double(n / 20) * 70), text: "Buy \(n)k", kind: .plot, rank: 2, placeID: "p\(n)", cost: Double(n))
        }
        pins.append(CityMapPin(at: CGPoint(x: 500, y: 500), text: "", kind: .home, rank: 2, placeID: "home", own: .home))
        pins.append(CityMapPin(at: CGPoint(x: 900, y: 700), text: "", kind: .business, rank: 2, placeID: "shop", own: .business(nil)))
        made.pins = CityMapPin.ranked(pins.sorted { CityMapPin.first($0, $1, money: 200) })
        made.verdicts = (0..<400).map { (n: Int) -> CityMapVerdict in
            CityMapVerdict(placeID: "p\(n)", at: CGPoint(x: Double(n % 20) * 90, y: Double(n / 20) * 70 + 30), good: n % 2 == 0)
        }
        made.notes = [CityMapTag(at: CGPoint(x: 1400, y: 100), text: "Station", tone: .info)]
        made.jobs = [CityMapJobSpot(placeID: "p7", text: "Burst pipe", at: CGPoint(x: 1500, y: 900)), CityMapJobSpot(placeID: "shop", text: "Contest", at: CGPoint(x: 900, y: 730))]
        return made
    }

    private func ids(_ content: CityMapContent, _ zoom: CGFloat, _ ask: CityMapAsk = CityMapAsk()) -> [String] {
        content.callouts(ask, step: CityMapStep(zoom: zoom)).map(\.id)
    }

    private func starts(_ ids: [String], _ prefix: String) -> Int { ids.filter { $0.hasPrefix(prefix) }.count }

    func testFarAwayShowsOnlyNamesAndYourOwnPlaces() {
        let shown = ids(content(), far)
        XCTAssertGreaterThan(starts(shown, "name."), 0)
        XCTAssertEqual(Set(shown.filter { !$0.hasPrefix("name.") }), ["own.home", "own.shop"])
    }

    func testMiddleDistanceHasNoPriceTagAndNoTickOrCross() {
        let shown = ids(content(), middle)
        XCTAssertTrue(Set(["own.home", "own.shop"]).isSubset(of: shown))
        XCTAssertEqual(starts(shown, "price.") + starts(shown, "verdict."), 0)
        XCTAssertFalse(shown.contains("job.p7"))
    }

    func testPriceTagsComeWhenYouAreClose() {
        XCTAssertGreaterThan(starts(ids(content(), close), "price."), 0)
    }

    func testALayerShowsNoNameAndNoMarkPerPlotAtAnyDistance() {
        for layer in [CityLayer.customers, .noise] {
            for zoom in [far, middle, close] {
                let shown = ids(content(layer: layer), zoom)
                XCTAssertEqual(starts(shown, "name.") + starts(shown, "price.") + starts(shown, "verdict.") + starts(shown, "job."), 0, "\(layer) \(zoom)")
                XCTAssertTrue(shown.contains("own.home"))
            }
        }
        XCTAssertEqual(starts(ids(content(layer: .prices), middle), "price."), 0)
        XCTAssertGreaterThan(starts(ids(content(layer: .prices), close), "price."), 0)
    }

    func testTheVansViewKeepsOnlyYourOwnPlaces() {
        for zoom in [far, middle, close] { XCTAssertEqual(Set(ids(content(), zoom, CityMapAsk(mode: .vans))), ["own.home", "own.shop"]) }
    }

    func testTheJobsViewShowsEveryJobAndNoPrices() {
        let shown = ids(content(), far, CityMapAsk(mode: .jobs))
        XCTAssertEqual(starts(shown, "job."), 2)
        XCTAssertEqual(starts(shown, "price.") + starts(shown, "name."), 0)
    }

    func testASelectedPlaceIsTheOnlyOneWithATag() {
        for zoom in [far, middle, close] {
            XCTAssertEqual(ids(content(), zoom, CityMapAsk(selection: "p7")), ["price.p7", "job.p7"])
            XCTAssertEqual(ids(content(layer: .customers, searching: true), zoom, CityMapAsk(selection: "p9")), ["price.p9"])
            XCTAssertEqual(ids(content(), zoom, CityMapAsk(selection: "home")), ["own.home"])
        }
    }

    func testASearchTagsTheMatchesYouCanPayFirst() throws {
        let shown = ids(content(searching: true), far).filter { $0.hasPrefix("price.") }
        XCTAssertGreaterThan(shown.count, 0)
        XCTAssertEqual(shown.first, "price.p0")
        XCTAssertGreaterThan(starts(ids(content(layer: .customers, searching: true), close), "verdict."), 0)
    }

    func testNothingShownEverOverlaps() {
        for (layer, searching) in [(nil, false), (nil, true), (CityLayer.customers, true), (.prices, true)] as [(CityLayer?, Bool)] {
            for zoom in stride(from: CGFloat(0.2), through: 4, by: 0.13) {
                let step = CityMapStep(zoom: zoom)
                XCTAssertLessThanOrEqual(step.scale, zoom + 0.001)
                let frames = content(layer: layer, searching: searching).callouts(CityMapAsk(), step: step).map { $0.frame(scale: zoom) }
                for a in frames.indices {
                    for b in frames.indices where b > a { XCTAssertFalse(frames[a].insetBy(dx: 0.01, dy: 0.01).intersects(frames[b]), "zoom \(zoom)") }
                }
            }
        }
    }

    func testAtMostTwelveNamesAreOnTheScreenAndNoneUnderTheHeader() {
        let made = content()
        let step = CityMapStep(zoom: far)
        let window = CGRect(x: 0, y: 500, width: 4000, height: 4000)
        let seen = made.seen(made.callouts(CityMapAsk(), step: step), in: window, zoom: far, step: step)
        XCTAssertLessThanOrEqual(seen.filter { $0.kind == .name }.count, 12)
        XCTAssertTrue(seen.allSatisfy { $0.frame(scale: far).minY >= 500 })
    }

    func testOnlyOneViewIsOnAtATime() {
        var choice = CityMapChoice()
        choice.pick(.customers)
        choice.pickVans()
        XCTAssertNil(choice.layer)
        XCTAssertEqual(choice.mode, .vans)
        choice.pick(.free)
        XCTAssertEqual(choice.mode, .plain)
        XCTAssertEqual(choice.layer, .free)
        choice.pickJobs()
        XCTAssertNil(choice.layer)
        XCTAssertEqual(choice.mode, .jobs)
        choice.pickVans()
        choice.pickVans()
        XCTAssertEqual(choice, CityMapChoice())
        choice.pick(.traffic)
        choice.pick(.traffic)
        XCTAssertEqual(choice, CityMapChoice())
    }

    func testTheMapNeverZoomsFarPastTheCity() {
        let city = CityMapScene.minimumZoom(view: CGSize(width: 390, height: 844), scene: CGSize(width: 7000, height: 15400), built: CGRect(x: 0, y: 0, width: 6000, height: 3000))
        XCTAssertGreaterThanOrEqual(city, 0.2)
        let small = CityMapScene.minimumZoom(view: CGSize(width: 390, height: 844), scene: CGSize(width: 1600, height: 3520), built: CGRect(x: 0, y: 0, width: 800, height: 400))
        XCTAssertGreaterThanOrEqual(800 * small, 390 * 1.29)
        XCTAssertLessThanOrEqual(small, 1)
    }

    func testEveryNameInACityIsShownOnceAndOnlyWhereSomethingIsBuilt() throws {
        for code in ["NO", "UK", "LT"] {
            let engine = try GameEngine.newGame(countryCode: code, playerName: "Tester", seed: 4242)
            let city = try XCTUnwrap(engine.cityMap())
            let scene = CityMapScene(places: city.places, filtering: false, matches: { (_: CityPlaceRead) -> Bool in true },
                                     price: { (_: CityPlaceRead) -> String in "" }, light: CityMapLight(), serial: 1)
            XCTAssertFalse(scene.labels.isEmpty, code)
            XCTAssertEqual(Set(scene.labels.map(\.name)).count, scene.labels.count, code)
            XCTAssertTrue(scene.verdicts.isEmpty)
            XCTAssertTrue(scene.dots.isEmpty)
        }
    }

    func testARepeatedNameKeepsTheOneNearestTheHeartAndAnEmptyDistrictHasNone() {
        func hood(_ name: String, _ x: Double) -> (label: CityMapAreaLabel, middle: CGPoint, radius: Double) {
            (label: CityMapAreaLabel(name: name, at: CGPoint(x: x, y: 0)), middle: CGPoint(x: x, y: 0), radius: 3)
        }
        let kept = CityMapAreaLabel.chosen([hood("Berglia", 90), hood("Berglia", 10), hood("Storvik", 50), hood("Nordvik", 200)],
                                           built: [CGPoint(x: 90, y: 1), CGPoint(x: 10, y: 1), CGPoint(x: 50, y: 1)], heart: .zero)
        XCTAssertEqual(kept.map(\.name), ["Berglia", "Storvik"])
        XCTAssertEqual(kept.first?.at.x, 10)
    }

    func testStreetEndsWithNoPlaceNearbyAreNotDrawn() {
        let kept = CityMapStreets.kept([(from: 1, to: 2, main: false, near: true), (from: 2, to: 3, main: false, near: false), (from: 3, to: 4, main: false, near: false),
                                        (from: 2, to: 9, main: true, near: false), (from: 5, to: 6, main: false, near: false), (from: 6, to: 7, main: false, near: false),
                                        (from: 7, to: 5, main: false, near: false)])
        XCTAssertEqual(kept, [true, false, false, true, true, true, true])
    }

    func testAnOwnedPlaceIsOnlyHomeWhenItIsTheHome() throws {
        let engine = try GameEngine.newGame(countryCode: "NO", playerName: "Tester", seed: 4242)
        var city = try XCTUnwrap(engine.cityMap())
        for number in 0..<3 { city.places[number].status = .mine }
        let homes = city.places.prefix(3).map(\.id)
        let scene = CityMapScene(places: city.places, filtering: false, matches: { (_: CityPlaceRead) -> Bool in true },
                                 price: { (_: CityPlaceRead) -> String in "" }, light: CityMapLight(), serial: 1, owns: [homes[0]: .home, homes[1]: .site])
        let kinds = Dictionary(scene.pins.map { ($0.placeID, $0.kind) }, uniquingKeysWith: { first, _ in first })
        XCTAssertEqual(kinds[homes[0]], .home)
        XCTAssertEqual(kinds[homes[1]], .own)
        XCTAssertEqual(kinds[homes[2]], .own)
    }

    func testTheColoursOfAPriceMapDoNotDependOnYourMoneyAndFreeHasNoRed() throws {
        let engine = try GameEngine.newGame(countryCode: "NO", playerName: "Tester", seed: 4242)
        let city = try XCTUnwrap(engine.cityMap())
        let tints = CityMapHeat.tints(.prices, places: city.places)
        let poor = CityInsight.heat(.prices, places: city.places, money: 1)
        XCTAssertLessThan(tints.values.filter { $0 < 0.34 }.count, poor.values.filter { $0 < 0.34 }.count)
        XCTAssertTrue(CityMapHeat.tints(.free, places: city.places).values.allSatisfy { $0 >= 0.67 })
    }
}
