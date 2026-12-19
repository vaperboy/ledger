import Foundation

public enum BusinessHealth: String, CaseIterable, Equatable, Sendable {
    case fresh, setup, struggling, tight, healthy, thriving

    public enum Tone: Equatable, Sendable { case good, neutral, caution, bad }

    public var title: String {
        switch self {
        case .fresh: return "New"
        case .setup: return "Setting up"
        case .struggling: return "Struggling"
        case .tight: return "Tight"
        case .healthy: return "Healthy"
        case .thriving: return "Thriving"
        }
    }

    public var tone: Tone {
        switch self {
        case .thriving, .healthy, .fresh: return .good
        case .setup: return .neutral
        case .tight: return .caution
        case .struggling: return .bad
        }
    }

    public static func reading(isOpen: Bool, months: Int, profit: Double, cash: Double, weeklyCost: Double, growth: Double?) -> BusinessHealth {
        if months < 3 {
            if profit < 0 { return .tight }
            return isOpen ? .fresh : .setup
        }
        if cash < 0 || profit < 0 && cash < weeklyCost * 4 { return .struggling }
        if profit < 0 || cash < weeklyCost * 6 { return .tight }
        if profit > 0, (growth ?? 0) > 0.05 { return .thriving }
        return .healthy
    }

    public static func rival(fortune: Double, trouble: Double) -> BusinessHealth {
        fortune > 1.5 ? .thriving : fortune > 0.8 ? .healthy : fortune > trouble ? .tight : .struggling
    }

    public static func rivalCash(cash: Double, revenue: Double) -> BusinessHealth {
        cash > revenue * 0.15 ? .thriving : cash > revenue * 0.05 ? .healthy : cash > 0 ? .tight : .struggling
    }
}
