import Foundation

public enum HostedEventKind: String, CaseIterable, Sendable {
    case tradeFair, raceDay, gala
}

public enum EventRules {
    public enum Refusal: String, Equatable, Sendable {
        case tooSoon, cityFull, badDay, badStands, needsStadium, ownEvent, alreadyThere, full, newFirst
    }

    public static func cost(_ kind: HostedEventKind, tuning: LateTuning = .bundled) -> Int {
        tuning.events.kinds[kind.rawValue]?.cost ?? 0
    }

    public static func hostRefusal(_ kind: HostedEventKind, stands: Int, daysAhead: Int, daysSinceLastHosted: Int?, cityEventsThatWeek: Int,
                                   cityHasStadium: Bool, tuning: LateTuning = .bundled) -> Refusal? {
        let rules = tuning.events
        if let since = daysSinceLastHosted, since < rules.hostEveryDays { return .tooSoon }
        if daysAhead < rules.minDaysAhead || daysAhead > rules.maxDaysAhead { return .badDay }
        if stands < 1 || stands > (rules.kinds[kind.rawValue]?.stands ?? 0) { return .badStands }
        if stands > rules.stadiumAboveStands && !cityHasStadium { return .needsStadium }
        if cityEventsThatWeek >= rules.cityPerWeek { return .cityFull }
        return nil
    }

    public static func standRefusal(isHost: Bool, hasStand: Bool, taken: Int, stands: Int, newPlayer: Bool, daysAhead: Int,
                                    tuning: LateTuning = .bundled) -> Refusal? {
        if isHost { return .ownEvent }
        if hasStand { return .alreadyThere }
        if daysAhead < 0 { return .badDay }
        if taken >= stands { return .full }
        if !newPlayer && daysAhead > tuning.events.openStandsDays { return .newFirst }
        return nil
    }

    public static func standFee(cost: Int, stands: Int, newPlayer: Bool, repaid: Int) -> Int {
        guard !newPlayer, stands > 0 else { return 0 }
        return max(0, min(cost / stands, cost - repaid))
    }

    public static func newCustomers(visitors: Int, tuning: LateTuning = .bundled) -> Int {
        Int((Double(max(0, visitors)) * tuning.events.visitorsBecomeCustomers).rounded(.down))
    }
}
