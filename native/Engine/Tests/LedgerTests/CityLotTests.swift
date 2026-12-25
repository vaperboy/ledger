import XCTest
import Countries
@testable import Property

final class CityLotTests: XCTestCase {
    private struct Sprites: Decodable {
        struct Sprite: Decodable {
            var size: [Double]
            var anchor: [Double]
        }
        var homes: [String: Sprite]
        var firms: [String: [Sprite]]
    }

    private struct Base {
        var wide: Double
        var deep: Double

        init(_ sprite: Sprites.Sprite) {
            let cells: Double = 0.2 / 22 * CityLots.drawingScale
            wide = sprite.anchor[0] * cells
            deep = (sprite.size[0] - sprite.anchor[0]) * cells
        }

        init(bays: Int) {
            wide = Double(bays) * 40 * 0.2 / 22 * CityLots.drawingScale
            deep = wide
        }
    }

    private static let sprites: Sprites? = {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../App/Ledger/Resources/Content/tiles/tiles.json").standardized
        return (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Sprites.self, from: $0) }
    }()

    private func base(of place: CityPlace, in room: CityLotRoom, sprites: Sprites) throws -> Base {
        let blocks: [Base] = [6, 5, 4, 3, 2, 1].map(Base.init(bays:))
        let own: [Base]
        switch place.kind {
        case .house: own = ["nordic.5", "europe.4", "usa.3", "warm.2", "nordic.1"].compactMap { sprites.homes["home." + $0] }.map(Base.init)
        case .farm: own = (sprites.firms["farm"] ?? []).reversed().map(Base.init)
        case .warehouse: own = (sprites.firms["warehouse"] ?? []).reversed().map(Base.init)
        default: own = []
        }
        return try XCTUnwrap((own + blocks).first { CityLots.fits(width: $0.wide, depth: $0.deep, in: room) }, place.id)
    }

    private func check(_ part: Int, of parts: Int, file: StaticString = #filePath, line: UInt = #line) throws {
        let sprites = try XCTUnwrap(Self.sprites)
        let all: [CityProfile] = try CountryBook.bundled().countries.flatMap { country in country.cities.map { CityProfile(countryCode: country.code, city: $0) } }
        XCTAssertGreaterThan(all.count, 200)
        let towns: [CityProfile] = all.enumerated().filter { $0.offset % parts == part }.map(\.element)
        let found = CityLotFindings()
        DispatchQueue.concurrentPerform(iterations: towns.count) { number in
            do { found.add(try self.faults(towns[number], sprites: sprites)) } catch { found.add(["\(towns[number].cityID) \(error)"]) }
        }
        XCTAssertEqual(found.all.count, 0, found.all.prefix(12).joined(separator: "\n"), file: file, line: line)
    }

    func testEveryLotHoldsItsBuildingAndTouchesNoOtherLotRoadOrWaterFirstQuarterOfTheCities() throws { try check(0, of: 4) }
    func testEveryLotHoldsItsBuildingAndTouchesNoOtherLotRoadOrWaterSecondQuarterOfTheCities() throws { try check(1, of: 4) }
    func testEveryLotHoldsItsBuildingAndTouchesNoOtherLotRoadOrWaterThirdQuarterOfTheCities() throws { try check(2, of: 4) }
    func testEveryLotHoldsItsBuildingAndTouchesNoOtherLotRoadOrWaterFourthQuarterOfTheCities() throws { try check(3, of: 4) }

    private func faults(_ town: CityProfile, sprites: Sprites) throws -> [String] {
        let places = CityLayout.places(town)
        let plan = CityNeighbourhood(countryCode: town.countryCode, cityID: town.cityID, places: places).plan
        let rooms = CityLots.rooms(plan, built: Set(places.filter { $0.floorM2 > 0 }.map(\.id)))
        var found: [String] = []
        var shapes: [(id: String, outline: [CityLotPoint], built: Bool, middle: CityLotPoint)] = []
        for place in places {
            let spot = try XCTUnwrap(plan.spots[place.id])
            guard place.floorM2 > 0 else {
                let ground = CityLotRoom(spot).outline
                shapes.append((place.id, ground, false, CityLotRoom(spot).middle))
                continue
            }
            let room = try XCTUnwrap(rooms[place.id])
            let base = try base(of: place, in: room, sprites: sprites)
            let lot = CityLots.lot(place.id, width: base.wide, depth: base.deep, in: room)
            if !CityLots.encloses(lot.outline, lot.base) { found.append("\(place.id) reaches outside its lot") }
            if lot.base.width != base.wide || lot.base.depth != base.deep { found.append("\(place.id) is not drawn at the one scale") }
            shapes.append((place.id, lot.outline, true, lot.base.middle))
        }
        var tiles: [Int: [Int]] = [:]
        func key(_ x: Int, _ y: Int) -> Int { x * 10_000 + y }
        for (number, shape) in shapes.enumerated() {
            let column = Int(shape.middle.x / 8), row = Int(shape.middle.y / 8)
            for x in column - 1...column + 1 {
                for y in row - 1...row + 1 {
                    for other in tiles[key(x, y)] ?? [] {
                        let away = shapes[other].middle
                        if abs(away.x - shape.middle.x) > 8 || abs(away.y - shape.middle.y) > 8 { continue }
                        if !CityLots.overlap(shape.outline, shapes[other].outline, slack: 0.002) { continue }
                        found.append("\(shape.id) and \(shapes[other].id) share ground")
                    }
                }
            }
            tiles[key(column, row), default: []].append(number)
        }
        func point(_ at: CityStreetPoint) -> CityLotPoint { CityLotPoint(x: Double(at.x) / 1000, y: Double(at.y) / 1000) }
        var lines: [(from: CityLotPoint, to: CityLotPoint, half: Double, name: String)] = plan.edges.map {
            (point($0.from), point($0.to), $0.main ? CityLots.mainRoadHalf : CityLots.roadHalf, "a road")
        }
        for ground in plan.grounds where ground.kind == .water || ground.kind == .island {
            lines += zip(ground.outline, ground.outline.dropFirst()).map { (point($0), point($1), 0.01, "water") }
        }
        for line in lines {
            let dx: Double = line.to.x - line.from.x, dy: Double = line.to.y - line.from.y
            let length: Double = max((dx * dx + dy * dy).squareRoot(), 0.001)
            if length > 16 { continue }
            let ux: Double = dx / length * line.half, uy: Double = dy / length * line.half
            let strip = [CityLotPoint(x: line.from.x - uy, y: line.from.y + ux), CityLotPoint(x: line.from.x + uy, y: line.from.y - ux),
                         CityLotPoint(x: line.to.x + uy, y: line.to.y - ux), CityLotPoint(x: line.to.x - uy, y: line.to.y + ux)]
            let column = Int((line.from.x + line.to.x) / 16), row = Int((line.from.y + line.to.y) / 16)
            for x in column - 1...column + 1 {
                for y in row - 1...row + 1 {
                    for other in tiles[key(x, y)] ?? [] where shapes[other].built {
                        let away = shapes[other].middle
                        if abs(away.x - (line.from.x + line.to.x) / 2) > 5 + length / 2 || abs(away.y - (line.from.y + line.to.y) / 2) > 5 + length / 2 { continue }
                        if CityLots.overlap(strip, shapes[other].outline, slack: 0.002) { found.append("\(shapes[other].id) lies on \(line.name)") }
                    }
                }
            }
        }
        return found
    }

    func testALotIsNeverAPerfectSquare() {
        for number in 0..<200 {
            let spot = CityPlanSpot(x: 4000, y: 9000, side: 1 + number % 5, turn: number % 91 - 45)
            let lot = CityLots.lot("LT.vln.1.\(number)", width: 0.5, depth: 0.5, in: CityLotRoom(spot))
            let lengths: [Double] = lot.outline.indices.map { index in
                let a = lot.outline[index], b = lot.outline[(index + 1) % lot.outline.count]
                return ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
            }
            XCTAssertGreaterThan((lengths.max() ?? 0) - (lengths.min() ?? 0), 0.05)
            XCTAssertTrue(CityLots.encloses(lot.outline, lot.base))
        }
    }

    func testAFarmsGroundIsMuchBiggerThanAHouses() throws {
        let sprites = try XCTUnwrap(Self.sprites)
        let farm = Base(try XCTUnwrap(sprites.firms["farm"]?.last)), house = Base(try XCTUnwrap(sprites.homes["home.nordic.1"])), flats = Base(bays: 5)
        XCTAssertGreaterThan(farm.wide * farm.deep, house.wide * house.deep * 4)
        XCTAssertGreaterThan(flats.wide * flats.deep, house.wide * house.deep)
    }
}

private final class CityLotFindings: @unchecked Sendable {
    private let lock = NSLock()
    private var found: [String] = []

    func add(_ more: [String]) {
        lock.lock()
        found += more
        lock.unlock()
    }

    var all: [String] {
        lock.lock()
        defer { lock.unlock() }
        return found.sorted()
    }
}

final class CitySeaTests: XCTestCase {
    static let before: [String: Int] = ["NO.oslo": 4_932_914, "NO.bergen": 680_820_687, "SE.sthlm": 587_910_318, "NL.ams": 1_566_027_544, "US.nyc": 12_624_311]

    private func plan(_ code: String, _ id: String) throws -> CityPlan {
        let country = try XCTUnwrap(CountryBook.bundled().countries.first { $0.code == code })
        let town = CityProfile(countryCode: code, city: try XCTUnwrap(country.cities.first { $0.id == id }))
        return CityNeighbourhood(countryCode: code, cityID: id, places: CityLayout.places(town)).plan
    }

    func testTheSeaReachesFarPastTheTownAndEveryPlotStaysWhereItWas() throws {
        for (code, id) in [("NO", "oslo"), ("NO", "bergen"), ("SE", "sthlm"), ("NL", "ams"), ("US", "nyc")] {
            let plan = try plan(code, id)
            let sum: Int = plan.spots.sorted { $0.key < $1.key }.reduce(7) { sum, one in
                [CityHash.text(one.key), one.value.x, one.value.y, one.value.side, one.value.turn + 90].reduce(sum) { CityHash.mix($0, $1) }
            }
            XCTAssertEqual(sum, Self.before["\(code).\(id)"], "\(code).\(id)")
            guard plan.type == .bay || plan.type == .islands || plan.type == .canal else { continue }
            let far: Int = plan.grounds.filter { $0.kind == .water }.flatMap(\.outline).map { max(abs($0.x - plan.bounds.width / 2), abs($0.y - plan.bounds.depth / 2)) }.max() ?? 0
            XCTAssertGreaterThan(far, 900 * CityPlan.cell, "\(code).\(id)")
        }
    }
}
