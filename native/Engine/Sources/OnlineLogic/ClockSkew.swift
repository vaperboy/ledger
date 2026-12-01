import Foundation

public struct ClockSkew: Sendable {
    private var samples: [Double] = []

    public init() {}

    public mutating func sample(serverNow: Double, sentAt: Double, receivedAt: Double) {
        guard receivedAt >= sentAt, receivedAt - sentAt <= 5 else { return }
        samples.append(serverNow - (sentAt + receivedAt) / 2)
        if samples.count > 5 { samples.removeFirst(samples.count - 5) }
    }

    public var offset: Double {
        guard !samples.isEmpty else { return 0 }
        let s = samples.sorted()
        let n = s.count
        return n % 2 == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2
    }

    public func serverTime(phoneNow: Double) -> Double {
        phoneNow + offset
    }

    public var isOff: Bool { abs(offset) > 120 }

    public var minutesOff: Int { Int((abs(offset) / 60).rounded()) }
}
