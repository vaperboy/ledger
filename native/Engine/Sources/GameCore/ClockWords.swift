import Foundation

public enum RealTimeWords {
    public static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    public static func days(_ count: Int) -> String {
        count == 1 ? "1 real day" : "\(count) real days"
    }

    public static func daysLeft(_ count: Int) -> String { days(count) + " left" }

    public static func wait(_ seconds: Double) -> String {
        let s: Int = max(0, Int(saturating: seconds.rounded(.down)))
        if s < 60 { return "under a minute" }
        if s < 3_600 { return "\(s / 60) m" }
        if s < 86_400 {
            let minutes: Int = (s % 3_600) / 60
            return minutes == 0 ? "\(s / 3_600) h" : "\(s / 3_600) h \(minutes) m"
        }
        if s < 172_800 { return "\(s / 3_600) h" }
        return days(s / 86_400)
    }

    public static func day(_ date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let p = calendar.dateComponents([.day, .month, .weekday], from: date)
        let weekday: String = weekdays[((p.weekday ?? 2) + 5) % 7]
        return "\(weekday) \(p.day ?? 1) \(GameCalendar.monthNames[max(0, (p.month ?? 1) - 1) % 12])"
    }

    public static func when(_ date: Date, now: Date = Date(), timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let p = calendar.dateComponents([.hour, .minute, .weekday], from: date)
        let clock: String = String(format: "%02d:%02d", p.hour ?? 0, p.minute ?? 0)
        let away: Int = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        if abs(away) < 7 { return "\(weekdays[((p.weekday ?? 2) + 5) % 7]) \(clock)" }
        return "\(day(date, timeZone: timeZone)) \(clock)"
    }
}

public enum GameDaysWords {
    public static func count(_ days: Int) -> String { "\(days) of your days" }

    public static func after(_ days: Int) -> String {
        if days <= 0 { return "at once" }
        return days == 1 ? "on your next day" : "after \(count(days))"
    }
}

public struct ServerDeadline: Equatable, Sendable {
    public var at: Double
    public var text: String
    public var readAt: Double

    public init(at: Double, text: String, readAt: Double) {
        self.at = at
        self.text = text
        self.readAt = readAt
    }
}

public enum ServerDeadlines {
    public static let freshFor: Double = 1_800
    public static let furthest: Double = 7 * 86_400

    public static func line(_ all: [ServerDeadline], now: Double) -> String? {
        let next: ServerDeadline? = all
            .filter { (d: ServerDeadline) -> Bool in now - d.readAt <= freshFor && d.at > now + 60 && d.at <= now + furthest }
            .min { (a: ServerDeadline, b: ServerDeadline) -> Bool in a.at != b.at ? a.at < b.at : a.text < b.text }
        return next.map { (d: ServerDeadline) -> String in "In \(RealTimeWords.wait(d.at - now)): \(d.text)" }
    }
}
