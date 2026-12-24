import Foundation

public enum LandmarkKindID: String, CaseIterable, Sendable {
    case stadium, bridge, airport
}

public enum LandmarkRules {
    public struct StageSupply: Equatable, Sendable {
        public var total: Int
        public var fromLargeGroups: Int
        public var fromEstablished: Int
        public var fromSupplier: Int

        public init(total: Int = 0, fromLargeGroups: Int = 0, fromEstablished: Int = 0, fromSupplier: Int = 0) {
            self.total = total
            self.fromLargeGroups = fromLargeGroups
            self.fromEstablished = fromEstablished
            self.fromSupplier = fromSupplier
        }
    }

    public struct Supplier: Equatable, Sendable {
        public var companies: Int
        public var newPlayer: Bool

        public init(companies: Int, newPlayer: Bool) {
            self.companies = companies
            self.newPlayer = newPlayer
        }
    }

    public static func price(_ kind: LandmarkKindID, tuning: LateTuning = .bundled) -> Int {
        tuning.landmarks.kinds[kind.rawValue]?.price ?? 0
    }

    public static func stages(_ kind: LandmarkKindID, tuning: LateTuning = .bundled) -> Int {
        tuning.landmarks.kinds[kind.rawValue]?.stages ?? 0
    }

    public static func stageCost(_ kind: LandmarkKindID, stage: Int, tuning: LateTuning = .bundled) -> Int {
        let count = stages(kind, tuning: tuning)
        guard stage >= 0, stage < count else { return 0 }
        let each = price(kind, tuning: tuning) / count
        return stage == count - 1 ? price(kind, tuning: tuning) - each * (count - 1) : each
    }

    public static func materialValue(_ kind: LandmarkKindID, stage: Int, tuning: LateTuning = .bundled) -> Int {
        Int((Double(stageCost(kind, stage: stage, tuning: tuning)) * tuning.landmarks.materialShare).rounded(.down))
    }

    public static func room(for supplier: Supplier, needed: Int, taken: StageSupply, daysOpen: Int, tuning: LateTuning = .bundled) -> Int {
        let rules = tuning.landmarks
        if daysOpen >= rules.supplierWindowDays { return 0 }
        var room = needed - taken.total
        room = min(room, Int(Double(needed) * rules.oneSupplierShare) - taken.fromSupplier)
        if supplier.companies > rules.largeGroupCompanies {
            room = min(room, Int(Double(needed) * rules.largeGroupShare) - taken.fromLargeGroups)
        }
        if !supplier.newPlayer {
            room = min(room, needed - Int(Double(needed) * rules.newPlayerShare) - taken.fromEstablished)
        }
        return max(0, room)
    }

    public static func importFills(needed: Int, taken: Int, daysOpen: Int, tuning: LateTuning = .bundled) -> Int {
        daysOpen >= tuning.landmarks.supplierWindowDays ? max(0, needed - taken) : 0
    }

    public static func isFrozen(daysUnpaid: Int, tuning: LateTuning = .bundled) -> Bool {
        daysUnpaid > tuning.landmarks.freezeAfterDays
    }

    public static func canBeTakenOver(daysUnpaid: Int, tuning: LateTuning = .bundled) -> Bool {
        daysUnpaid > tuning.landmarks.freezeAfterDays + tuning.landmarks.takeoverDays
    }

    public static func effect(_ kind: LandmarkKindID, upkeepPaid: Bool, tuning: LateTuning = .bundled) -> Double {
        let full = tuning.landmarks.kinds[kind.rawValue]?.effect ?? 0
        return upkeepPaid ? full : full * tuning.landmarks.unpaidEffect
    }

    public static func ownerIncome(_ kind: LandmarkKindID) -> Int { 0 }
}
