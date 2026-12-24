import Foundation
import GameCore

struct BuildMapDistrict: Equatable, Sendable {
    var name: String
    var points: [CGPoint]
    var labelAt: CGPoint
}

struct BuildMapBlock: Equatable, Sendable {
    var x: Double
    var y: Double
}

enum BuildMapLayout {
    static let size = CGSize(width: 390, height: 470)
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
