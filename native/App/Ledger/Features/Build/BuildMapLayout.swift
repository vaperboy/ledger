import Foundation
import GameCore

struct BuildMapDistrict: Equatable, Sendable {
    var name: String
    var points: [CGPoint]
    var labelAt: CGPoint
}

struct BuildMapItem: Equatable, Sendable {
    var id: String
    var district: String
    var family: String
}

struct BuildMapMarker: Equatable, Sendable, Identifiable {
    var district: String
    var family: String
    var itemIDs: [String]
    var point: CGPoint

    var id: String { district + "." + family + "." + (itemIDs.first ?? "") }
    var count: Int { itemIDs.count }
}

struct BuildMapBlock: Equatable, Sendable {
    var x: Double
    var y: Double
}

enum BuildMapLayout {
    static let size = CGSize(width: 390, height: 470)
    static let perDistrict = 3
    static let jitter: Double = 7
    static let districtNames: [String] = ["Centre", "Old Town", "Riverside", "Outskirts"]

    private static let shapes: [String: [CGPoint]] = [
        "Old Town": [CGPoint(x: 52, y: 122), CGPoint(x: 162, y: 108), CGPoint(x: 160, y: 190), CGPoint(x: 106, y: 232), CGPoint(x: 44, y: 196)],
        "Centre": [CGPoint(x: 180, y: 122), CGPoint(x: 300, y: 112), CGPoint(x: 318, y: 176), CGPoint(x: 254, y: 224), CGPoint(x: 180, y: 206)],
        "Riverside": [CGPoint(x: 92, y: 256), CGPoint(x: 262, y: 236), CGPoint(x: 322, y: 206), CGPoint(x: 340, y: 284), CGPoint(x: 212, y: 300), CGPoint(x: 86, y: 300)],
        "Outskirts": [CGPoint(x: 236, y: 326), CGPoint(x: 376, y: 310), CGPoint(x: 382, y: 396), CGPoint(x: 232, y: 402)],
    ]

    static func seed(_ city: String) -> UInt64 {
        city.utf8.reduce(1_469_598_103_934_665_603) { (hash: UInt64, byte: UInt8) -> UInt64 in (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
    }

    static func districts(city: String) -> [BuildMapDistrict] {
        var random = SeededRandom(seed: seed(city))
        return districtNames.map { (name: String) -> BuildMapDistrict in
            let base: [CGPoint] = shapes[name] ?? []
            let points: [CGPoint] = base.map { (p: CGPoint) -> CGPoint in
                CGPoint(x: p.x + Double.random(in: -jitter...jitter, using: &random), y: p.y + Double.random(in: -jitter...jitter, using: &random))
            }
            let middle: CGPoint = centre(points)
            let top: Double = points.map { Double($0.y) }.min() ?? 0
            return BuildMapDistrict(name: name, points: points, labelAt: CGPoint(x: middle.x, y: top + 14))
        }
    }

    static func district(of place: AssetRef, city: String) -> String {
        let inland: [String] = districtNames.filter { $0 != "Outskirts" }
        return inland[abs(place.id) % inland.count]
    }

    static func centre(_ points: [CGPoint]) -> CGPoint {
        guard !points.isEmpty else { return .zero }
        let x: Double = points.reduce(0) { $0 + Double($1.x) }
        let y: Double = points.reduce(0) { $0 + Double($1.y) }
        return CGPoint(x: x / Double(points.count), y: y / Double(points.count))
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

    static func slots(_ district: BuildMapDistrict, count: Int) -> [CGPoint] {
        let middle: CGPoint = centre(district.points)
        let offsets: [CGPoint]
        switch count {
        case 1: offsets = [CGPoint(x: 0, y: 6)]
        case 2: offsets = [CGPoint(x: -24, y: 8), CGPoint(x: 24, y: 2)]
        default: offsets = [CGPoint(x: -34, y: 10), CGPoint(x: 0, y: -2), CGPoint(x: 34, y: 10)]
        }
        return offsets.map { (o: CGPoint) -> CGPoint in
            var scale: Double = 1
            var point = CGPoint(x: middle.x + o.x, y: middle.y + o.y)
            while !contains(district.points, point) && scale > 0.05 {
                scale *= 0.7
                point = CGPoint(x: middle.x + o.x * scale, y: middle.y + o.y * scale)
            }
            return point
        }
    }

    static func markers(_ items: [BuildMapItem], city: String) -> [BuildMapMarker] {
        let shapes: [BuildMapDistrict] = districts(city: city)
        var out: [BuildMapMarker] = []
        for district in shapes {
            let here: [BuildMapItem] = items.filter { (i: BuildMapItem) -> Bool in district.name == known(i.district) }
            if here.isEmpty { continue }
            let groups: [(family: String, ids: [String])] = group(here)
            let points: [CGPoint] = slots(district, count: groups.count)
            for (index, entry) in groups.enumerated() {
                out.append(BuildMapMarker(district: district.name, family: entry.family, itemIDs: entry.ids, point: points[index]))
            }
        }
        return out
    }

    static func known(_ district: String) -> String { districtNames.contains(district) ? district : "Outskirts" }

    private static func group(_ items: [BuildMapItem]) -> [(family: String, ids: [String])] {
        if items.count <= perDistrict { return items.map { (family: $0.family, ids: [$0.id]) } }
        var order: [String] = []
        var members: [String: [String]] = [:]
        for item in items {
            if members[item.family] == nil { order.append(item.family) }
            members[item.family, default: []].append(item.id)
        }
        var groups: [(family: String, ids: [String])] = order.map { (family: $0, ids: members[$0] ?? []) }
        if groups.count > perDistrict {
            let rest: [String] = groups[(perDistrict - 1)...].flatMap { $0.ids }
            groups = Array(groups.prefix(perDistrict - 1)) + [(family: groups[perDistrict - 1].family, ids: rest)]
        }
        return groups
    }

    static func blocks(city: String) -> [BuildMapBlock] {
        var random = SeededRandom(seed: seed(city) &+ 1)
        var out: [BuildMapBlock] = []
        for i in -2..<17 {
            for j in -6..<24 where Double.random(in: 0..<1, using: &random) < 0.86 {
                out.append(BuildMapBlock(x: Double(i * 28 + j * 5), y: Double(j * 22 - i * 3)))
            }
        }
        return out
    }

    static func bend(city: String) -> Double {
        var random = SeededRandom(seed: seed(city) &+ 2)
        return Double.random(in: -18...18, using: &random)
    }
}
