import Foundation
import GameCore
import Simulation

enum DayCoverSeason: String, CaseIterable, Sendable {
    case spring, summer, autumn, winter

    static func of(month: Int) -> DayCoverSeason {
        switch month {
        case 2, 3, 4: return .spring
        case 5, 6, 7: return .summer
        case 8, 9, 10: return .autumn
        default: return .winter
        }
    }

    var filmName: String { "next-day-" + rawValue }
}

enum DayCoverTiming {
    static let minimum: Double = 2.0
    static let reduced: Double = 0.6
    static let flipAt: Double = 0.5
    static let afterDay: Double = 0.8

    static func flip(reduceMotion: Bool) -> Double { whole(reduceMotion: reduceMotion) * flipAt }

    static func whole(reduceMotion: Bool) -> Double { reduceMotion ? reduced : minimum }

    static func remaining(shownFor: Double, reduceMotion: Bool) -> Double {
        let whole: Double = whole(reduceMotion: reduceMotion)
        return min(whole, max(reduceMotion ? 0 : afterDay, whole - shownFor))
    }
}

struct DayCover: Equatable, Sendable {
    var fromDate: String
    var toDate: String
    var season: DayCoverSeason
    var started: Date

    static func make(_ e: GameEngine) -> DayCover {
        let today = GameCalendar.date(week: e.state.week, dayOffset: e.state.day)
        let next = GameCalendar.date(week: e.state.week, dayOffset: e.state.day + 1)
        return DayCover(fromDate: label(today), toDate: label(next), season: DayCoverSeason.of(month: next.month), started: Date())
    }

    private static func label(_ d: GameCalendar.Date) -> String { "\(d.day) \(GameCalendar.monthNames[d.month])" }
}
