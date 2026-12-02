import Foundation

public enum TrustedClock {
    private struct Anchor { var server: Double; var uptime: TimeInterval }
    private static let lock = NSLock()
    nonisolated(unsafe) private static var anchor: Anchor?
    nonisolated(unsafe) private static var floor: Double = 0

    public static func sync(serverTime: Double, uptime: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard serverTime.isFinite, serverTime > 0 else { return }
        lock.lock(); defer { lock.unlock() }
        anchor = Anchor(server: serverTime, uptime: uptime)
        floor = max(floor, serverTime)
    }

    public static func remember(lastServerTime: Double) {
        guard lastServerTime.isFinite, lastServerTime > 0 else { return }
        lock.lock(); defer { lock.unlock() }
        floor = max(floor, lastServerTime)
    }

    public static var isSynced: Bool {
        lock.lock(); defer { lock.unlock() }
        return anchor != nil
    }

    public static func now(local: Date = Date(), uptime: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Date {
        lock.lock(); defer { lock.unlock() }
        if let a = anchor { return Date(timeIntervalSince1970: a.server + max(0, uptime - a.uptime)) }
        return Date(timeIntervalSince1970: max(local.timeIntervalSince1970, floor))
    }

    public static func today(local: Date = Date(), uptime: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Int {
        Calendar(identifier: .gregorian).ordinality(of: .day, in: .era, for: now(local: local, uptime: uptime)) ?? 0
    }

    public static func utcDay(local: Date = Date(), uptime: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        return calendar.ordinality(of: .day, in: .era, for: now(local: local, uptime: uptime)) ?? 0
    }

    public static func reset() {
        lock.lock(); defer { lock.unlock() }
        anchor = nil
        floor = 0
    }
}
