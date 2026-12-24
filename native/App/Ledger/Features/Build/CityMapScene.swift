import CoreGraphics
import Foundation
import Property
import Simulation

enum CityMapShade: Equatable, Sendable {
    case plot, house, building, mine, taken, offer
}

struct CityMapItem: Equatable, Sendable {
    var id: String
    var area: CityArea
    var x: Double
    var y: Double
    var height: Double
    var floors: Int
    var shade: CityMapShade
    var lifted: Bool
    var free: Bool
    var landOnly: Bool
    var tone: Int
    var label: String
    var box: CGRect = .zero
}

struct CityMapDecor: Equatable, Sendable {
    var cellX: Int
    var cellY: Int
    var kind: Int
}

struct CityMapAreaLabel: Equatable, Sendable {
    var name: String
    var at: CGPoint
}

struct CityMapSite: Equatable, Sendable {
    var name: String
    var x: Double
    var y: Double
    var width: Double
    var depth: Double
}

struct CityMapCell: Hashable, Sendable {
    var x: Int
    var y: Int
}

struct CityMapLight: Equatable, Sendable {
    var evening = false
    var winter = false

    static func at(hour: Int, month: Int) -> CityMapLight {
        CityMapLight(evening: hour >= 19 || hour < 6, winter: month == 12 || month <= 2)
    }
}

enum CityMapMetrics {
    static let unit: Double = 22
    static let street: Double = 0.55
    static let river: Double = 1.8
    static let riverRow = 2
    static let inset: Double = 0.07
    static let margin: Double = 140

    static func cell(_ grid: Int) -> Int { grid >= 0 ? grid / 2 : (grid - 1) / 2 }

    static func worldX(_ grid: Int) -> Double {
        let cell: Int = cell(grid)
        return Double(cell) * (2 + street) + Double(grid - 2 * cell)
    }

    static func worldY(_ grid: Int) -> Double {
        worldX(grid) + (cell(grid) >= riverRow ? river : 0)
    }

    static var riverStart: Double { Double(riverRow) * (2 + street) - street }

    static func height(floors: Int, landOnly: Bool, house: Bool) -> Double {
        if landOnly { return 0.04 }
        if house { return 0.25 + 0.3 * Double(min(max(floors, 1), 3)) }
        return 0.2 + 0.32 * Double(min(max(floors, 1), 12))
    }

    static let flatHeight: Double = 0.07
}

final class CityMapScene: Sendable {
    let items: [CityMapItem]
    let index: [String: Int]
    let cells: [CityMapCell]
    let decor: [CityMapDecor]
    let labels: [CityMapAreaLabel]
    let sites: [CityMapSite]
    let origin: CGPoint
    let size: CGSize
    let seaFrom: Double
    let light: CityMapLight
    let filtering: Bool
    let serial: Int

    init(places: [CityPlaceRead], filtering: Bool, matches: (CityPlaceRead) -> Bool, price: (CityPlaceRead) -> String,
         light: CityMapLight, serial: Int) {
        var made: [CityMapItem] = places.map { (read: CityPlaceRead) -> CityMapItem in
            let place = read.place
            let lifted: Bool = !filtering || matches(read)
            let landOnly: Bool = place.floorM2 == 0
            let shade: CityMapShade
            switch read.status {
            case .mine: shade = .mine
            case .taken: shade = read.offer != nil || read.forSaleByPlayer ? .offer : .taken
            case .free: shade = landOnly ? .plot : place.kind == .house ? .house : .building
            }
            let full: Double = CityMapMetrics.height(floors: place.floors, landOnly: landOnly, house: place.kind == .house)
            return CityMapItem(id: place.id, area: place.area, x: CityMapMetrics.worldX(place.x), y: CityMapMetrics.worldY(place.y),
                               height: lifted ? full : min(full, CityMapMetrics.flatHeight), floors: max(place.floors, 1), shade: shade, lifted: lifted,
                               free: read.status == .free, landOnly: landOnly, tone: place.block &* 7 &+ place.lot &* 3 &+ place.area.rawValue,
                               label: lifted && (read.status != .taken || read.offer != nil) ? price(read) : "")
        }
        made.sort { (a: CityMapItem, b: CityMapItem) -> Bool in (a.x + a.y, a.x) < (b.x + b.y, b.x) }

        let occupied: Set<CityMapCell> = Set(places.map { CityMapCell(x: CityMapMetrics.cell($0.place.x), y: CityMapMetrics.cell($0.place.y)) })
        let low = CityMapCell(x: (occupied.map(\.x).min() ?? 0) - 4, y: (occupied.map(\.y).min() ?? 0) - 4)
        let high = CityMapCell(x: (occupied.map(\.x).max() ?? 0) + 4, y: (occupied.map(\.y).max() ?? 0) + 4)
        let harbour: [Int] = places.filter { $0.place.area == .harbour }.map { CityMapMetrics.cell($0.place.x) }
        let edge: Int = (harbour.max() ?? high.x - 4) + 1
        let sea: Double = Double(edge) * (2 + CityMapMetrics.street)
        var greens: [CityMapDecor] = []
        for cy in low.y...high.y {
            for cx in low.x...high.x where cx < edge && !occupied.contains(CityMapCell(x: cx, y: cy)) {
                let mixed: Int = abs((cx &* 73_856_093) ^ (cy &* 19_349_663))
                greens.append(CityMapDecor(cellX: cx, cellY: cy, kind: mixed % 4))
            }
        }

        let bank: Double = CityMapMetrics.riverStart
        let west: Double = Double(low.x + 2) * (2 + CityMapMetrics.street)
        let places3: [CityMapSite] = [
            CityMapSite(name: "Bridge site", x: -1.1, y: bank, width: 0.9, depth: CityMapMetrics.river),
            CityMapSite(name: "Stadium site", x: west, y: bank + 0.15, width: 3.2, depth: CityMapMetrics.river - 0.3),
            CityMapSite(name: "Airport site", x: sea + 2.5, y: -3, width: 5, depth: 3),
        ]

        var corners: [CGPoint] = []
        for cy in [low.y, high.y + 1] {
            for cx in [low.x, high.x + 1] {
                let wx: Double = Double(cx) * (2 + CityMapMetrics.street)
                let wy: Double = Double(cy) * (2 + CityMapMetrics.street) + (cy >= CityMapMetrics.riverRow ? CityMapMetrics.river : 0)
                corners.append(CityMapScene.project(wx, wy, 0))
            }
        }
        for item in made { corners.append(CityMapScene.project(item.x, item.y, item.height)) }
        for site in places3 { corners.append(CityMapScene.project(site.x + site.width, site.y + site.depth, 0)) }
        let minX: Double = corners.map { Double($0.x) }.min() ?? 0
        let maxX: Double = corners.map { Double($0.x) }.max() ?? 0
        let minY: Double = corners.map { Double($0.y) }.min() ?? 0
        let maxY: Double = corners.map { Double($0.y) }.max() ?? 0
        let shift = CGPoint(x: CityMapMetrics.margin - minX, y: CityMapMetrics.margin - minY)

        for i in made.indices {
            let item = made[i]
            let parts: [CGPoint] = CityMapScene.silhouette(item).map { CGPoint(x: $0.x + shift.x, y: $0.y + shift.y) }
            let xs = parts.map(\.x), ys = parts.map(\.y)
            made[i].box = CGRect(x: xs.min() ?? 0, y: ys.min() ?? 0, width: (xs.max() ?? 0) - (xs.min() ?? 0), height: (ys.max() ?? 0) - (ys.min() ?? 0))
        }

        var names: [CityMapAreaLabel] = []
        for area in CityArea.allCases {
            let here = made.filter { $0.area == area }
            guard !here.isEmpty else { continue }
            let x: Double = here.reduce(0) { $0 + $1.x } / Double(here.count)
            let y: Double = here.reduce(0) { $0 + $1.y } / Double(here.count)
            let at = CityMapScene.project(x + 0.5, y + 0.5, 1.6)
            names.append(CityMapAreaLabel(name: area.name(), at: CGPoint(x: at.x + shift.x, y: at.y + shift.y)))
        }

        items = made
        index = Dictionary(made.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        cells = occupied.sorted { ($0.x + $0.y, $0.x) < ($1.x + $1.y, $1.x) }
        decor = greens.sorted { ($0.cellX + $0.cellY, $0.cellX) < ($1.cellX + $1.cellY, $1.cellX) }
        labels = names
        sites = places3
        origin = shift
        size = CGSize(width: maxX - minX + 2 * CityMapMetrics.margin, height: maxY - minY + 2 * CityMapMetrics.margin)
        seaFrom = sea
        self.light = light
        self.filtering = filtering
        self.serial = serial
    }

    static func project(_ x: Double, _ y: Double, _ z: Double) -> CGPoint {
        let a: Double = CityMapMetrics.unit
        return CGPoint(x: (x - y) * a, y: (x + y) * a * 0.5 - z * a)
    }

    func point(_ x: Double, _ y: Double, _ z: Double = 0) -> CGPoint {
        let p: CGPoint = CityMapScene.project(x, y, z)
        return CGPoint(x: p.x + origin.x, y: p.y + origin.y)
    }

    static func silhouette(_ item: CityMapItem) -> [CGPoint] {
        let x0: Double = item.x + CityMapMetrics.inset, x1: Double = item.x + 1 - CityMapMetrics.inset
        let y0: Double = item.y + CityMapMetrics.inset, y1: Double = item.y + 1 - CityMapMetrics.inset
        let h: Double = item.height
        return [project(x0, y0, h), project(x1, y0, h), project(x1, y0, 0), project(x1, y1, 0), project(x0, y1, 0), project(x0, y1, h)]
    }

    func outline(_ id: String) -> [CGPoint] {
        guard let at = index[id] else { return [] }
        return CityMapScene.silhouette(items[at]).map { CGPoint(x: $0.x + origin.x, y: $0.y + origin.y) }
    }

    func centre(_ id: String) -> CGPoint? {
        guard let at = index[id] else { return nil }
        return point(items[at].x + 0.5, items[at].y + 0.5, items[at].height / 2)
    }

    func hit(_ at: CGPoint, slack: CGFloat) -> String? {
        for item in items.reversed() where item.box.contains(at) {
            if CityMapScene.contains(outline(item.id), at) { return item.id }
        }
        var best: (distance: CGFloat, id: String)?
        for item in items where item.box.insetBy(dx: -slack, dy: -slack).contains(at) {
            guard let middle = centre(item.id) else { continue }
            let distance: CGFloat = hypot(middle.x - at.x, middle.y - at.y)
            if distance <= slack && distance < (best?.distance ?? .greatestFiniteMagnitude) { best = (distance, item.id) }
        }
        return best?.id
    }

    static func contains(_ polygon: [CGPoint], _ point: CGPoint) -> Bool {
        var inside = false
        var previous: Int = polygon.count - 1
        for index in polygon.indices {
            let a: CGPoint = polygon[index]
            let b: CGPoint = polygon[previous]
            if (a.y > point.y) != (b.y > point.y), point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
            previous = index
        }
        return inside
    }
}
