import Foundation
import Countries

public enum CarAngle: String, CaseIterable, Sendable { case sw, ne }

public struct HomeArtData: Decodable, Sendable {
    public struct Plot: Decodable, Sendable {
        public var size: [Double]
        public var metresWide: Double
        public var spots: [[Double]]
    }

    public struct Car: Decodable, Sendable {
        public var size: [Double]
        public var anchor: [Double]
        public var body: Double
    }

    public struct Garage: Decodable, Sendable {
        public var size: [Double]
        public var metresWide: Double
        public var bays: [[Double]]
    }

    public struct Shelf: Decodable, Sendable {
        public var spots: [[Double]]
        public var bottleHeight: Double
    }

    public struct Bottle: Decodable, Sendable {
        public var top: Double
        public var bottom: Double
    }

    public var homes: [String: Plot] = [:]
    public var cars: [String: Car] = [:]
    public var rooms: [String: [Double]] = [:]
    public var frames: [String: [[[Double]]]] = [:]
    public var shelves: [String: Shelf] = [:]
    public var bottle = Bottle(top: 0, bottom: 1)
    public var tags: [String: [String: [Double]]] = [:]
    public var photos: [String: Plot] = [:]
    public var garage = Garage(size: [1, 1], metresWide: 1, bays: [])

    public init() {}
}

public struct HomeCarBox: Identifiable, Equatable, Sendable {
    public var index: Int
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    public var spotY: Double
    public var shadow: [[Double]] = []
    public var shadowBlur: Double = 0
    public var id: Int { index }
}

public struct QuadMap: Equatable, Sendable {
    public var a: Double
    public var b: Double
    public var c: Double
    public var d: Double
    public var e: Double
    public var f: Double
    public var g: Double
    public var h: Double

    public init?(width: Double, height: Double, corners: [[Double]]) {
        guard width > 0, height > 0, corners.count == 4, corners.allSatisfy({ $0.count == 2 }) else { return nil }
        let (x0, y0, x1, y1) = (corners[0][0], corners[0][1], corners[1][0], corners[1][1])
        let (x2, y2, x3, y3) = (corners[2][0], corners[2][1], corners[3][0], corners[3][1])
        let (dx1, dx2, dx3) = (x1 - x2, x3 - x2, x0 - x1 + x2 - x3)
        let (dy1, dy2, dy3) = (y1 - y2, y3 - y2, y0 - y1 + y2 - y3)
        let det = dx1 * dy2 - dx2 * dy1
        guard det != 0 else { return nil }
        let gu = (dx3 * dy2 - dx2 * dy3) / det
        let hv = (dx1 * dy3 - dx3 * dy1) / det
        a = (x1 - x0 + gu * x1) / width
        b = (x3 - x0 + hv * x3) / height
        c = x0
        d = (y1 - y0 + gu * y1) / width
        e = (y3 - y0 + hv * y3) / height
        f = y0
        g = gu / width
        h = hv / height
    }

    public func apply(_ x: Double, _ y: Double) -> (x: Double, y: Double) {
        let w = g * x + h * y + 1
        return ((a * x + b * y + c) / w, (d * x + e * y + f) / w)
    }
}

public enum HomeArt {
    public static let regions = ["nordic", "europe", "usa", "warm"]

    public static let data: HomeArtData = {
        guard let url = Bundle.module.url(forResource: "home_art", withExtension: "json", subdirectory: "Resources"),
              let raw = try? Data(contentsOf: url), let read = try? JSONDecoder().decode(HomeArtData.self, from: raw) else { return HomeArtData() }
        return read
    }()

    private static let regionByCountry: [String: String] = {
        guard let url = Bundle.module.url(forResource: "home_regions", withExtension: "json", subdirectory: "Resources"),
              let raw = try? Data(contentsOf: url), let read = try? JSONDecoder().decode([String: String].self, from: raw) else { return [:] }
        return read
    }()

    public static func region(countryCode: String) -> String { regionByCountry[countryCode] ?? "europe" }

    public static func homeKey(countryCode: String, tier: Int) -> String { "home.\(region(countryCode: countryCode)).\(max(1, tier))" }
    public static func carKey(_ style: CarStyle, angle: CarAngle) -> String { "car.\(style.rawValue).\(angle.rawValue)" }
    public static func roomKey(_ room: HomeRoomID, furniture: String) -> String { "room.\(room.rawValue).\(furniture)" }

    public static func layerKey(_ room: HomeRoomID, furniture: String, slot: HomeStyleSlot, style: String) -> String {
        roomKey(room, furniture: furniture) + "." + slot.rawValue + "." + style
    }

    public static func layerKeys(_ room: HomeRoomID, styles: [String: String]) -> [String] {
        let furniture = styles[HomeStyleSlot.furniture.rawValue] ?? HomeCatalog.styles(.furniture)[0].id
        return HomeCatalog.slots(for: room).filter { $0 != .furniture }.compactMap { slot in
            guard let style = styles[slot.rawValue], style != HomeCatalog.styles(slot)[0].id else { return nil }
            return layerKey(room, furniture: furniture, slot: slot, style: style)
        }
    }

    public static func offered(_ style: HomeStyle, in room: HomeRoomID, has: (String) -> Bool) -> Bool {
        if style.slot == .furniture || style.id == HomeCatalog.styles(style.slot)[0].id { return true }
        return HomeCatalog.styles(.furniture).allSatisfy { has(layerKey(room, furniture: $0.id, slot: style.slot, style: style.id)) }
    }

    public static func driveSpaces(countryCode: String, tier: Int) -> Int { data.homes[homeKey(countryCode: countryCode, tier: tier)]?.spots.count ?? 1 }

    public static func aspect(_ key: String) -> Double? {
        let size = data.homes[key]?.size ?? data.cars[key]?.size ?? data.rooms[key] ?? (key.hasPrefix("garage.") ? data.garage.size : nil)
        guard let size, size.count == 2, size[1] > 0 else { return nil }
        return size[0] / size[1]
    }

    public static func frames(_ roomKey: String) -> [[[Double]]] { data.frames[roomKey] ?? [] }

    public static func shelf(_ roomKey: String) -> HomeArtData.Shelf? { data.shelves[roomKey] }

    public static func place(_ styles: [CarStyle], on homeKey: String, angle: CarAngle = .sw) -> [HomeCarBox] {
        guard let plot = data.homes[homeKey], let plotAspect = aspect(homeKey) else { return [] }
        return place(styles, at: plot.spots, sceneMetres: plot.metresWide, sceneAspect: plotAspect, angle: angle)
    }

    public static func photoKey(design: String) -> String { "home." + design + ".photo" }

    public static func photoAspect(design: String) -> Double? {
        guard let size = data.photos[photoKey(design: design)]?.size, size.count == 2, size[1] > 0 else { return nil }
        return size[0] / size[1]
    }

    public static func placeOnPhoto(_ styles: [CarStyle], design: String) -> [HomeCarBox] {
        guard let photo = data.photos[photoKey(design: design)], let sceneAspect = photoAspect(design: design) else { return [] }
        return place(styles, at: photo.spots, sceneMetres: photo.metresWide, sceneAspect: sceneAspect, angle: .sw)
    }

    public static func placeInGarage(_ styles: [CarStyle]) -> [HomeCarBox] {
        guard let sceneAspect = aspect("garage.simple") else { return [] }
        let metres = data.garage.metresWide
        return place(styles, at: data.garage.bays, sceneMetres: metres, sceneAspect: sceneAspect, angle: .sw).map { box in
            var out = box
            let size = styles[box.index].size
            let spot = data.garage.bays[box.index]
            let along = size.length * 0.46, across = size.width * 0.55
            out.shadow = [(1.0, 1.0), (1.0, -1.0), (-1.0, -1.0), (-1.0, 1.0)].map { a, b in
                let dx = (a * along + b * across) * cos(Double.pi / 6)
                let dy = (b * across - a * along) * sin(Double.pi / 6)
                return [spot[0] + dx / metres, spot[1] + dy / metres * sceneAspect]
            }
            out.shadowBlur = 0.22 / metres
            return out
        }
    }

    public static func carMetresWide(_ style: CarStyle, angle: CarAngle) -> Double? {
        data.cars[carKey(style, angle: angle)].map { style.projectedMetres / $0.body }
    }

    private static func place(_ styles: [CarStyle], at spots: [[Double]], sceneMetres: Double, sceneAspect: Double, angle: CarAngle) -> [HomeCarBox] {
        zip(styles, spots).enumerated().compactMap { index, pair -> HomeCarBox? in
            let (style, spot) = pair
            let key = carKey(style, angle: angle)
            guard let car = data.cars[key], let carAspect = aspect(key), let metres = carMetresWide(style, angle: angle) else { return nil }
            let width = metres / sceneMetres
            let height = width * sceneAspect / carAspect
            return HomeCarBox(index: index, x: spot[0] - car.anchor[0] * width, y: spot[1] - car.anchor[1] * height, width: width, height: height, spotY: spot[1])
        }.sorted { ($0.spotY, $0.index) < ($1.spotY, $1.index) }
    }
}
