import Observation

@MainActor
@Observable
final class MBDayTurn {
    enum Phase: Equatable { case idle, dusk, posting, dawn }

    private(set) var phase: Phase = .idle
    private(set) var gate: Int = 0
    private(set) var skipped = false

    var canSkip: Bool { phase == .posting }

    static func follows(_ now: Phase, _ next: Phase) -> Bool {
        switch (now, next) {
        case (.idle, .dusk), (.dusk, .posting), (.posting, .dawn): return true
        case (.dusk, .idle), (.posting, .idle), (.dawn, .idle): return true
        default: return false
        }
    }

    @discardableResult
    func enter(_ next: Phase) -> Bool {
        guard Self.follows(phase, next) else { return false }
        phase = next
        return true
    }

    func openGate() { gate += 1 }
    func markSkipped() { skipped = true }

    func reset() {
        phase = .idle
        skipped = false
    }
}
