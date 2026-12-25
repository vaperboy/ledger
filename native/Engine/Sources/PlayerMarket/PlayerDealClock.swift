public enum PlayerDealClock {
    public static let listingDays = 21
    public static let answerDays = 3
    public static let secondsPerDay = 86_400.0

    public static func daysLeft(since start: Double, lasting days: Int, now: Double) -> Int {
        let left: Double = start + Double(days) * secondsPerDay - now
        guard left > 0 else { return 0 }
        return min(days, Int((left / secondsPerDay).rounded(.up)))
    }

    public static func listingDaysLeft(postedAt: Double, now: Double) -> Int {
        daysLeft(since: postedAt, lasting: listingDays, now: now)
    }

    public static func answerDaysLeft(askedAt: Double, now: Double) -> Int {
        daysLeft(since: askedAt, lasting: answerDays, now: now)
    }
}
