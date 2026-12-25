public struct CityCentreUnit: Codable, Equatable, Sendable, Identifiable {
    public var unit: Int
    public var anchor: Bool
    public var m2: Int
    public var rent: Int
    public var company: String?
    public var trade: String?
    public var mine: Bool
    public var suggested: Int? = nil
    public var paidAt: Double? = nil
    public var unpaid: Bool? = nil

    public var id: Int { unit }
    public var free: Bool { company == nil }
}

public struct CityCentre: Codable, Equatable, Sendable {
    public var placeID: String
    public var name: String
    public var owner: String?
    public var mine: Bool
    public var anchored: Bool
    public var units: [CityCentreUnit]

    public static let neighbourMille = 20
    public static let neighbourCapMille = 160
    public static let anchorPullMille = 250
    public static let anchorOwnMille = 100

    public static func rentRange(suggested: Int) -> ClosedRange<Int> { (suggested + 1) / 2...suggested * 2 }

    public var occupied: Int { units.count { !$0.free } }
    public var rentPerPeriod: Int { units.reduce(0) { $0 + ($1.free ? 0 : $1.rent) } }

    public static func footfallMille(occupied: Int, anchored: Bool, isAnchor: Bool) -> Int {
        let others = min(neighbourCapMille, max(0, occupied - 1) * neighbourMille)
        let anchor = anchored ? (isAnchor ? anchorOwnMille : anchorPullMille) : 0
        return 1000 + others + anchor
    }

    public func footfallMille(unit: Int) -> Int {
        guard let found = units.first(where: { $0.unit == unit }), !found.free else { return 1000 }
        return Self.footfallMille(occupied: occupied, anchored: anchored, isAnchor: found.anchor)
    }
}
