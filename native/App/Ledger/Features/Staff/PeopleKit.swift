import SwiftUI
import Employees

enum MoodScale {
    static func value(_ word: String) -> Double? {
        switch word {
        case "Happy": return 0.9
        case "Content": return 0.7
        case "Mixed": return 0.5
        case "Unhappy": return 0.25
        case "Leaving": return 0.08
        default: return nil
        }
    }

    static func word(_ value: Double) -> String {
        if value >= 0.8 { return "Happy" }
        if value >= 0.6 { return "Content" }
        if value >= 0.4 { return "Mixed" }
        if value >= 0.15 { return "Unhappy" }
        return "Leaving"
    }

    static func pill(_ word: String) -> MBStatusPill.State {
        switch word {
        case "Happy", "Content": return .ok
        case "Mixed", "Unhappy": return .tight
        case "Leaving": return .bad
        default: return .closed
        }
    }
}

@MainActor
final class TeamWallMemory {
    static let shared = TeamWallMemory()

    private var joins: [Int: Set<Int>] = [:]
    private var leaves: [Int: Set<Int>] = [:]

    func expectLeave(companyID: Int, ids: Set<Int>) {
        leaves[companyID, default: []].formUnion(ids)
    }

    func take(companyID: Int) -> (joins: Set<Int>, leaves: Set<Int>) {
        let result = (joins: joins[companyID] ?? [], leaves: leaves[companyID] ?? [])
        joins[companyID] = nil
        leaves[companyID] = nil
        return result
    }
}
