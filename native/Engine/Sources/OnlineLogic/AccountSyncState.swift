import Foundation

public enum AccountSyncTrigger: String, Codable, Sendable {
    case weekPlayed, backgrounded, launched, signedIn
}

public enum AccountSyncOutcome: Equatable, Sendable {
    case accepted
    case stale
    case rejected
    case unreachable
    case signedOut
}

public struct AccountSyncState: Codable, Equatable, Sendable {
    public static let retryBackoff = Backoff(base: 5, cap: 900)
    public static let minimumGapBetweenBackgroundSyncs: Double = 60

    public private(set) var pending: AccountSnapshot?
    public private(set) var acceptedWeek: Int
    public private(set) var lastAccepted: AccountSnapshot?
    public private(set) var attempts: Int
    public private(set) var notBefore: Double
    public private(set) var lastAttemptAt: Double
    public private(set) var refusedStale: Int
    public private(set) var refusedInvalid: Int

    public init() {
        pending = nil
        acceptedWeek = -1
        lastAccepted = nil
        attempts = 0
        notBefore = 0
        lastAttemptAt = 0
        refusedStale = 0
        refusedInvalid = 0
    }

    public func wantsSnapshot(trigger: AccountSyncTrigger, gameWeek: Int, now: Double) -> Bool {
        if gameWeek < acceptedWeek { return false }
        switch trigger {
        case .weekPlayed, .launched, .signedIn:
            return true
        case .backgrounded:
            return pending != nil || now - lastAttemptAt >= Self.minimumGapBetweenBackgroundSyncs
        }
    }

    @discardableResult
    public mutating func offer(_ snapshot: AccountSnapshot) -> Bool {
        guard snapshot.gameWeek >= acceptedWeek else { return false }
        if let pending, snapshot.gameWeek < pending.gameWeek { return false }
        if pending == nil, snapshot == lastAccepted { return false }
        pending = snapshot
        return true
    }

    public func due(now: Double) -> AccountSnapshot? {
        guard let pending, notBefore <= now else { return nil }
        return pending
    }

    public mutating func settle(_ outcome: AccountSyncOutcome, sent: AccountSnapshot, now: Double, random: Double) {
        lastAttemptAt = now
        switch outcome {
        case .accepted:
            acceptedWeek = max(acceptedWeek, sent.gameWeek)
            lastAccepted = sent
            attempts = 0
            notBefore = 0
            if pending == sent { pending = nil }
        case .stale:
            refusedStale += 1
            attempts = 0
            if pending == sent { pending = nil }
        case .rejected:
            refusedInvalid += 1
            attempts = 0
            if pending == sent { pending = nil }
        case .unreachable:
            notBefore = now + Self.retryBackoff.delay(attempt: attempts, random: random)
            attempts += 1
        case .signedOut:
            break
        }
    }

    public mutating func discardPending() {
        pending = nil
    }

    public mutating func reset() {
        self = AccountSyncState()
    }
}
