import Observation

@MainActor
@Observable
final class MBDayTurn {
    enum Phase: Equatable { case idle, dusk, night, posting, dawn }

    private(set) var phase: Phase = .idle
    private(set) var holding = false
    private(set) var gate: Int = 0
    private(set) var skipped = false

    var isTurning: Bool { phase != .idle }
    var canSkip: Bool { phase == .posting || phase == .dawn }

    func set(_ p: Phase) { phase = p }
    func setHolding(_ on: Bool) { holding = on }
    func openGate() { gate += 1 }
    func markSkipped() { skipped = true }

    func reset() {
        phase = .idle
        holding = false
        skipped = false
    }
}
