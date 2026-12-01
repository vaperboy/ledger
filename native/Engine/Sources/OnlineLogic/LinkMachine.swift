import Foundation

public enum LinkQuality: String, Codable, Sendable {
    case online, slow, offline, reconnecting
}

public enum LinkObservation: Equatable, Sendable {
    case reply(seconds: Double)
    case failure(connect: Bool)
    case path(satisfied: Bool, constrained: Bool)
    case probeStarted
    case foreground
    case background
}

public struct LinkMachine: Sendable {
    public private(set) var quality: LinkQuality
    public private(set) var constrained: Bool
    private var slowCount = 0
    private var failureCount = 0
    private var frozen = false

    public init(quality: LinkQuality = .online, constrained: Bool = false) {
        self.quality = quality
        self.constrained = constrained
    }

    @discardableResult
    public mutating func observe(_ o: LinkObservation) -> LinkQuality {
        switch o {
        case .background:
            frozen = true
            return quality
        case .foreground:
            frozen = false
            if quality == .offline { quality = .reconnecting }
            return quality
        default:
            break
        }
        if frozen { return quality }
        switch o {
        case .reply(let seconds):
            failureCount = 0
            if seconds < 1.5 {
                slowCount = 0
                quality = .online
            } else if seconds <= 2.5 {
                slowCount += 1
                quality = slowCount >= 2 ? .slow : .online
            } else {
                slowCount += 1
                quality = .slow
            }
        case .failure(let connect):
            if connect {
                failureCount += 1
                if failureCount >= 2 || quality == .reconnecting { quality = .offline }
            } else {
                quality = .slow
            }
        case .path(let satisfied, let isConstrained):
            constrained = isConstrained
            if !satisfied {
                quality = .offline
                failureCount = 2
            } else if quality == .offline {
                quality = .reconnecting
            }
        case .probeStarted:
            if quality == .offline { quality = .reconnecting }
        case .foreground, .background:
            break
        }
        return quality
    }

    public static func probeDelay(failures: Int, random: Double) -> Double {
        Backoff.probe.delay(attempt: failures, random: random)
    }
}
