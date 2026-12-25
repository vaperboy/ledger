import Foundation
import GameCore

public enum StaffModel {
    public static let fullWeekHours = 37.5
    static let learnWeeks: [String: Double] = ["quick": 4, "normal": 8, "slow": 12]
    static let staminaFactor: [String: Double] = ["never": 0, "normal": 1, "quick": 2]

    public static func learningType(_ s: StaffMember) -> String {
        if let l = s.raw["learn"]?.string, !l.isEmpty { return l }
        let r = HashedRandom.first("learn:\(s.id)")
        return r < 0.25 ? "quick" : r < 0.75 ? "normal" : "slow"
    }

    public static func staminaType(_ s: StaffMember) -> String {
        if let l = s.raw["stam"]?.string, !l.isEmpty { return l }
        let r = HashedRandom.first("stam:\(s.id)")
        return r < 0.2 ? "never" : r < 0.8 ? "normal" : "quick"
    }

    public static func outputFactor(skill: Double) -> Double { 0.75 + 0.5 * skill / 100 }

    public static func rampFactor(_ s: StaffMember, week: Int, person: Person?) -> Double {
        if s.raw["w0"] == nil || s.raw["w0"]!.isNull { return 1 }
        let tenure = Double(week - s.hiredWeek)
        let learn = learnWeeks[learningType(s)] ?? 6
        if tenure >= learn { return 1 }
        let st = clamp(0.1 + (person?.skill ?? 40) / 250, 0.15, 0.5)
        return st + (1 - st) * max(0, tenure) / learn
    }

    public static func tirednessFactor(_ s: StaffMember) -> Double {
        let t = s.tiredness
        return t > 40 ? 1 - (t - 40) / 200 : 1
    }

    public static func isSick(_ s: StaffMember, week: Int) -> Bool {
        if let until = s.sickUntilWeek { return week < until }
        return false
    }

    public static let moraleKey = "mor"

    public static func skill(_ s: StaffMember, person: Person?, salesRoles: Set<String>) -> Double {
        guard let p = person else { return 40 }
        var v = p.skill + s.skillGain - (s.num("nr") > 0 ? 10 : 0)
        if let mode = s.commissionMode, salesRoles.contains(s.role) || s.flag("ppx") { v += mode == "com" ? 9 : mode == "mix" ? 4 : 0 }
        return clamp(v, 0, 100)
    }

    public static func fullTimeEquivalents(role: String, staff: [StaffMember], people: [Int: Person], week: Int, salesRoles: Set<String>) -> Double {
        var t = 0.0
        for s in staff where s.role == role && !s.isOffSeason && !isSick(s, week: week) {
            let skill = StaffModel.skill(s, person: people[s.id], salesRoles: salesRoles)
            var pay = 1.0
            if s.commissionMode != nil && (salesRoles.contains(s.role) || s.flag("ppx")) {
                pay = s.commissionMode == "mix" ? 1.06 : s.commissionMode == "com" ? 1.12 : 1
            }
            let lazy = (s.str("flag") == "lazy" ? 0.82 : 1) * (s.value("dis").isNull ? 1 : 0.9)
            let morale = s.value(moraleKey).isNull ? 1 : s.num(moraleKey)
            t += rampFactor(s, week: week, person: people[s.id]) * tirednessFactor(s) * s.partTimeShare * 0.92 * outputFactor(skill: skill) * lazy * pay * morale
        }
        return t
    }
}
