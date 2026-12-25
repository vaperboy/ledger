import Foundation

public enum HomeDayWords {
    public static func weekHeadline(total: Double, companies: [(name: String, profit: Double)]) -> String {
        guard !companies.isEmpty else { return "Start your first business" }
        if total < -0.5 {
            guard let worst = companies.min(by: { $0.profit < $1.profit }), worst.profit < -0.5 else { return "A hard week" }
            return "A hard week for " + worst.name
        }
        if total > 0.5 {
            guard let best = companies.max(by: { $0.profit < $1.profit }), best.profit > 0.5 else { return "A good week" }
            return "A good week for " + best.name
        }
        return "A quiet week"
    }

    public static func dayMood(profit: Double, before: Double?) -> String {
        if abs(profit) < 0.5 { return "Broke even." }
        if profit > 0 { return "A profit." }
        if let before, before < 0, -profit < -before / 2 { return "A small loss." }
        return "A loss."
    }

    public static func resultsHeadline(_ days: [DayProfit]) -> String {
        guard days.count >= 2, let last = days.last else { return "Your results so far" }
        guard let low = days.indices.min(by: { days[$0].profit < days[$1].profit }) else { return "Your last 7 days" }
        if low == days.count - 1 { return last.profit < -0.5 ? "\(last.weekday) was the hardest day" : "Your last 7 days" }
        if days[low].profit >= -0.5 { return "Every day made money" }
        return last.profit < -0.5 ? "Smaller losses since " + days[low].weekday : "Better since " + days[low].weekday
    }
}

public extension GameEngine {
    var longDate: String { weekdayToday + " " + date }

    var shortDay: String { Self.weekdayDate(week: state.week, day: state.day) }

    private var weekdayToday: String { Self.weekdayName(day: state.week * 7 + state.day) }
}
