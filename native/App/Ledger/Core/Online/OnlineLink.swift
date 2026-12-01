import Foundation
import Observation

@MainActor @Observable
final class OnlineLink {
    static let shared = OnlineLink()

    private(set) var clockOffset: Double = 0
    @ObservationIgnored private var samples: [Double] = []

    var serverNow: Date { Date(timeIntervalSince1970: Date().timeIntervalSince1970 + clockOffset) }
    var clockIsOff: Bool { abs(clockOffset) > 120 }
    var minutesOff: Int { Int((abs(clockOffset) / 60).rounded()) }

    func sample(serverNow: Double, sentAt: Date, receivedAt: Date) {
        guard receivedAt.timeIntervalSince(sentAt) <= 5 else { return }
        samples.append(serverNow - (sentAt.timeIntervalSince1970 + receivedAt.timeIntervalSince1970) / 2)
        if samples.count > 5 { samples.removeFirst(samples.count - 5) }
        clockOffset = samples.sorted()[samples.count / 2]
    }
}
