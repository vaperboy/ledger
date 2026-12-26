import Foundation
import GameCore
import Countries
import Finance

public enum Gate: String, CaseIterable, Sendable {
    case hiring, marketing, bank, newCompany, management, accounting, insurance, suppliers, property
    case group, rivals, ventures, luxury, atlas
    case weather, airstay, marketplace, reviews
    case ownerHours

    public var feature: LevelFeature? {
        switch self {
        case .hiring, .accounting, .property, .weather, .ownerHours, .bank: return nil
        case .airstay: return .airStay
        case .marketing: return .marketing
        case .suppliers: return .suppliers
        case .reviews: return .rankings
        case .newCompany: return .newCompany
        case .group: return .group
        case .management: return .management
        case .insurance, .atlas: return .insurance
        case .rivals: return .rivals
        case .ventures: return .ventures
        case .luxury: return .luxury
        case .marketplace: return .marketplace
        }
    }

    public var lockText: String? { feature.map { (f: LevelFeature) -> String in FeatureUnlocks.lockLine(f) } }
}

public enum GateVisibility: Equatable, Sendable {
    case open
    case locked(String)
    case hidden
}

public struct UnlockRoadmapItem: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var condition: String
    public var progress: Double
    public var detail: String
    public var companyID: Int?
}

public enum Gates {
    public static let richMultiple = 50.0
    public static let earlyHoursCap = 45.0

    static let coreTitles: [Gate: String] = [.hiring: "Hiring", .accounting: "Accounting", .property: "Property",
                                             .weather: "Weather", .airstay: "AirStay", .ownerHours: "Owner hours", .group: "Group", .atlas: "Atlas", .reviews: "Reviews"]

    public static func title(_ g: Gate) -> String {
        if let t = coreTitles[g] { return t }
        return g.feature.map { (f: LevelFeature) -> String in FeatureUnlocks.row(f).title } ?? g.rawValue
    }

    public static func ladderOn(_ s: GameState) -> Bool { s.rest["ldr"] != nil }

    public static func goalsDone(_ s: GameState) -> Int { s.rest["ldr"]?["done"].object.count ?? 0 }

    public static func goalDone(_ s: GameState, _ n: Int) -> Bool { !(s.rest["ldr"]?["done"]["M\(n)"] ?? .null).isNull }

    public static func companiesOwned(_ s: GameState) -> Int { s.companies.filter { $0.status.isLive }.count }

    public static func reviewOpen(_ s: GameState) -> Bool { s.week >= 52 }

    public static func isOpen(_ g: Gate, _ s: GameState, data: GameData) -> Bool {
        guard let f = g.feature else { return true }
        return FeatureUnlocks.isUnlocked(f, s)
    }

    public static func visibility(_ g: Gate, _ s: GameState, data: GameData) -> GateVisibility {
        guard let f = g.feature else { return .open }
        return FeatureUnlocks.visibility(f, s)
    }

    public static func ownerHoursCap(_ s: GameState) -> Double {
        ladderOn(s) && s.week < 13 ? earlyHoursCap : OwnerHours.weeklyCap
    }

    public static func roadmap(_ s: GameState, data: GameData, context: FinanceContext) -> [UnlockRoadmapItem] {
        let xp: Int = LevelCurve.xp(s)
        return FeatureUnlocks.listed.filter { (r: FeatureUnlocks.Row) -> Bool in !FeatureUnlocks.isUnlocked(r.feature, s) }.map { (r: FeatureUnlocks.Row) -> UnlockRoadmapItem in
            let need: Int = LevelCurve.threshold(r.level)
            let fraction: Double = need > 0 ? min(1, Double(xp) / Double(need)) : 1
            return UnlockRoadmapItem(id: "gate." + r.feature.rawValue, title: r.title, condition: FeatureUnlocks.lockLine(r.feature),
                                     progress: fraction, detail: "\(max(0, need - xp)) XP to go", companyID: nil)
        }
    }
}
