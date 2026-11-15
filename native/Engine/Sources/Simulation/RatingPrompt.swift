import Foundation

/// Decides when the system rating dialog may be requested: after the third completed in-game day, never after a loss, at most once per app version.
public enum RatingPrompt {
    public static let daysNeeded = 3

    /// Days the player has finished, counted from the calendar position (day 0 of week 0 is the start).
    public static func daysCompleted(week: Int, day: Int) -> Int { week * 7 + day }

    public static func isDue(week: Int, day: Int, gameOver: Bool, version: String, lastAskedVersion: String?) -> Bool {
        guard !gameOver, lastAskedVersion != version else { return false }
        return daysCompleted(week: week, day: day) >= daysNeeded
    }
}
