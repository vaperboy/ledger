import Foundation

public enum RatingPrompt {
    public static let daysNeeded = 3

    public static func daysCompleted(week: Int, day: Int) -> Int { week * 7 + day }

    public static func isDue(week: Int, day: Int, gameOver: Bool, version: String, lastAskedVersion: String?) -> Bool {
        guard !gameOver, lastAskedVersion != version else { return false }
        return daysCompleted(week: week, day: day) >= daysNeeded
    }
}
