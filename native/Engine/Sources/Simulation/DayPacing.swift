import Foundation
import GameCore

/// A gentle real-time pace for playing days: up to a week can be played at once, after that one more day
/// becomes ready every few seconds, so tapping Next day without stopping cannot rush a company through months.
public enum DayPacing {
    static let key = "pace"
    /// Days that can be played back to back after a rest.
    public static let burstDays = 7
    /// Seconds of real time for one more day to become ready.
    public static let refillSeconds: Double = 10

    public struct Status: Equatable, Sendable {
        /// Whole days that can be played now.
        public var ready: Int
        /// Seconds until the next day is ready; 0 when one is ready now.
        public var wait: Double
    }

    /// Days stored as a fraction, refilled by the time since the last update. A clock set back refills nothing.
    static func level(_ s: GameState, now: Double) -> Double {
        guard let p = s.rest[key], !p["t"].isNull else { return Double(burstDays) }
        let elapsed: Double = max(0, now - p["t"].double)
        return min(Double(burstDays), max(0, p["n"].double) + elapsed / refillSeconds)
    }

    /// The first-company guide is never held up.
    static func exempt(_ s: GameState) -> Bool { !Tutorial.isComplete(s) }

    public static func status(_ s: GameState, now: Double) -> Status {
        if exempt(s) { return Status(ready: burstDays, wait: 0) }
        let n: Double = level(s, now: now)
        if n >= 1 { return Status(ready: Int(n.rounded(.down)), wait: 0) }
        return Status(ready: 0, wait: max(0, (1 - n) * refillSeconds))
    }

    /// Takes one day from what is ready; false when none is ready yet.
    @discardableResult
    public static func spend(_ s: inout GameState, now: Double) -> Bool {
        if exempt(s) { return true }
        let n: Double = level(s, now: now)
        guard n >= 1 else { return false }
        s.rest[key] = .object(["n": .number(n - 1), "t": .number(now)])
        return true
    }

    /// The one line that tells the player why Next day waits.
    public static let explanation: String = "Your companies need time to run: play up to \(burstDays) days in a row, then one more day is ready every \(Int(refillSeconds)) seconds."
}

public extension GameEngine {
    func dayPace(now: Date = TrustedClock.now()) -> DayPacing.Status { DayPacing.status(state, now: now.timeIntervalSince1970) }

    /// Plays the next day if one is ready on the real-time pace; nil when the player has to wait a moment.
    @discardableResult
    mutating func playPacedDay(now: Date = TrustedClock.now()) -> DayOutcome? {
        var ok = false
        let t: Double = now.timeIntervalSince1970
        update { s, _, _ in ok = DayPacing.spend(&s, now: t) }
        return ok ? nextDay() : nil
    }
}
