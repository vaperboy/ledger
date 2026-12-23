import Foundation
import GameCore

public struct GroundSize: Equatable, Sendable {
    public var width: Int
    public var depth: Int

    public init(width: Int, depth: Int) {
        self.width = width
        self.depth = depth
    }

    static func shaped(areaM2: Double, ratio: Double) -> GroundSize {
        let area = max(areaM2, 1)
        let width = max((area * ratio).squareRoot().rounded(), 1)
        return GroundSize(width: Int(width), depth: Int(max((area / width).rounded(), 1)))
    }

    public static func plot(country: String, city: String, district: String, sizeM2: Double) -> GroundSize {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in "\(country):\(city):\(district):\(Int(saturating: sizeM2.rounded()))".utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3
        }
        return shaped(areaM2: sizeM2, ratio: 1.2 + Double((hash >> 17) % 7) * 0.1)
    }

    public static func plot(_ plot: Plot) -> GroundSize {
        self.plot(country: plot.country, city: plot.city, district: plot.district, sizeM2: plot.sizeM2)
    }
}

public struct BuildingSize: Equatable, Sendable {
    public var ground: GroundSize
    public var footprintM2: Double
    public var floorAreaM2: Double
    public var heightM: Double

    public static func make(_ plot: Plot, kind: BuildingKind, floors: Int, tuning: PropertyTuning = .bundled) -> BuildingSize {
        let footprint = min(tuning.spec(for: kind).footprintM2, plot.sizeM2)
        let land = GroundSize.plot(plot)
        let shaped = GroundSize.shaped(areaM2: footprint, ratio: Double(land.width) / Double(land.depth))
        return BuildingSize(
            ground: GroundSize(width: min(shaped.width, land.width), depth: min(shaped.depth, land.depth)),
            footprintM2: footprint, floorAreaM2: footprint * Double(floors), heightM: Double(floors) * tuning.floorHeightM
        )
    }
}
