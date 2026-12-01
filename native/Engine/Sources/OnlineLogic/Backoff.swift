import Foundation

public struct Backoff: Sendable {
    public let base: Double
    public let cap: Double
    public let factor: Double

    public init(base: Double, cap: Double, factor: Double = 2) {
        self.base = base
        self.cap = cap
        self.factor = factor
    }

    public func ceiling(attempt: Int) -> Double {
        min(cap, base * pow(factor, Double(attempt)))
    }

    public func delay(attempt: Int, random: Double) -> Double {
        ceiling(attempt: attempt) * min(1, max(0, random))
    }

    public static let read = Backoff(base: 0.5, cap: 4)
    public static let write = Backoff(base: 1, cap: 15)
    public static let probe = Backoff(base: 1, cap: 30)
}

public enum RetryClass: Equatable, Sendable {
    case retry
    case retryAfter(Double)
    case fail
    case auth
}

public enum RetryPolicy {
    public static func classify(status: Int?, urlErrorCode: Int?, retryAfter: Double?) -> RetryClass {
        guard let status else {
            switch urlErrorCode {
            case -1001, -1005, -1004, -1009, -1003: return .retry
            default: return .fail
            }
        }
        switch status {
        case 408, 425, 500, 502, 503, 504:
            return .retry
        case 429:
            if let retryAfter, retryAfter >= 1, retryAfter <= 60 { return .retryAfter(retryAfter) }
            return .retry
        case 401:
            return .auth
        default:
            return .fail
        }
    }

    public static func attempts(keyed: Bool, isRead: Bool) -> Int {
        if isRead { return 3 }
        return keyed ? 5 : 1
    }

    public static func safeToRepeat(method: String, keyed: Bool, sent: Bool) -> Bool {
        let m = method.uppercased()
        if m == "GET" || m == "HEAD" { return true }
        return keyed || !sent
    }
}
