import Foundation
import GameCore

public enum TrafficLevel: Int, Sendable, CaseIterable {
    case free, slow, jam
}

public struct CompanyTraffic: Equatable, Sendable {
    public var level: TrafficLevel
    public var night: Bool
    public var driveShare: Double

    public init(level: TrafficLevel, night: Bool, driveShare: Double) {
        self.level = level
        self.night = night
        self.driveShare = driveShare
    }
}

public enum TrafficRules {
    static let key = "trf"
    static let nightKey = "trn"
    static let sellerKey = "trs"

    public static let timeExtra: [Double] = [0, 0.15, 0.4]
    public static let costExtra: [Double] = [0, 0.02, 0.05]
    public static let driveCut: [Double] = [0, 0.02, 0.04]
    public static let nightCost = 0.04
    public static let driveShareByArea: [Double] = [0.2, 0.2, 0.4, 0.4, 0.5, 0.7]

    public static func driveShare(area: Int) -> Double {
        driveShareByArea.indices.contains(area) ? driveShareByArea[area] : 0.4
    }

    public static func deliveryLevel(buyer: TrafficLevel, seller: TrafficLevel, night: Bool) -> TrafficLevel {
        if night { return .free }
        return buyer.rawValue >= seller.rawValue ? buyer : seller
    }

    public static func extraDays(_ days: Int, level: TrafficLevel) -> Int {
        Int((Double(max(0, days)) * timeExtra[level.rawValue]).rounded(.up))
    }

    public static func costFactor(level: TrafficLevel, night: Bool) -> Double {
        night ? 1 + nightCost : 1 + costExtra[level.rawValue]
    }

    public static func minutes(_ minutes: Int, level: TrafficLevel) -> Int {
        Int(saturating: (Double(minutes) * (1 + timeExtra[level.rawValue])).rounded())
    }

    public static func customerFactor(level: TrafficLevel, driveShare: Double) -> Double {
        1 - max(0, min(1, driveShare)) * driveCut[level.rawValue]
    }

    public static func nightDelivery(_ s: GameState, companyID: Int) -> Bool {
        (s.rest[nightKey]?.array ?? []).contains { $0.int == companyID }
    }

    public static func setNightDelivery(_ s: inout GameState, companyID: Int, _ on: Bool) {
        var all = Set((s.rest[nightKey]?.array ?? []).map(\.int))
        if on { all.insert(companyID) } else { all.remove(companyID) }
        s.rest[nightKey] = all.isEmpty ? nil : .array(all.sorted().map { .number(Double($0)) })
    }

    public static func traffic(_ s: GameState, companyID: Int) -> CompanyTraffic {
        let found = s.rest[key]?[String(companyID)]
        return CompanyTraffic(level: TrafficLevel(rawValue: found?["l"].int ?? 0) ?? .free, night: nightDelivery(s, companyID: companyID),
                              driveShare: found?["d"].double ?? 0)
    }

    public static func sellerLevel(_ s: GameState, sellerID: String) -> TrafficLevel {
        TrafficLevel(rawValue: s.rest[sellerKey]?[sellerID].int ?? 0) ?? .free
    }

    public static func deliveryLevel(_ s: GameState, companyID: Int, sellerID: String) -> TrafficLevel {
        let own = traffic(s, companyID: companyID)
        return deliveryLevel(buyer: own.level, seller: sellerLevel(s, sellerID: sellerID), night: own.night)
    }

    public static func store(_ s: inout GameState, companies: [Int: (level: TrafficLevel, driveShare: Double)], sellers: [String: TrafficLevel]) {
        var own: [String: JSONValue] = [:]
        for (id, held) in companies where held.level != .free {
            own[String(id)] = .object(["l": .number(Double(held.level.rawValue)), "d": .number(held.driveShare)])
        }
        var from: [String: JSONValue] = [:]
        for (id, level) in sellers where level != .free { from[id] = .number(Double(level.rawValue)) }
        let ownValue: JSONValue? = own.isEmpty ? nil : .object(own)
        let fromValue: JSONValue? = from.isEmpty ? nil : .object(from)
        if s.rest[key] != ownValue { s.rest[key] = ownValue }
        if s.rest[sellerKey] != fromValue { s.rest[sellerKey] = fromValue }
    }
}
