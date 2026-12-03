import Observation

@MainActor
@Observable
final class MBDayTurn {
    enum Phase: Equatable { case idle, dusk, posting, dawn }

    private(set) var phase: Phase = .idle
    private(set) var gate: Int = 0
    private(set) var skipped = false

    var isTurning: Bool { phase != .idle }
    var canSkip: Bool { phase == .posting }

    func set(_ p: Phase) { phase = p }
    func openGate() { gate += 1 }
    func markSkipped() { skipped = true }

    func reset() {
        phase = .idle
        skipped = false
    }
}
