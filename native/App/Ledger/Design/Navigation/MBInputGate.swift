import SwiftUI
import Observation

@MainActor @Observable
final class MBInputGate {
    static let shared = MBInputGate()
    static let settle: TimeInterval = 0.15

    private(set) var locked = false
    @ObservationIgnored private var until = Date.distantPast
    @ObservationIgnored private var releaseTask: Task<Void, Never>?

    func lock(for seconds: TimeInterval = MBInputGate.settle) {
        let end: Date = Date().addingTimeInterval(seconds)
        guard end > until else { return }
        until = end
        locked = true
        releaseTask?.cancel()
        releaseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self else { return }
            self.locked = false
        }
    }

    func unlock() {
        releaseTask?.cancel()
        until = .distantPast
        locked = false
    }
}

struct MBInputGateModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.allowsHitTesting(!MBInputGate.shared.locked)
    }
}

extension View {
    func mbInputGated() -> some View { modifier(MBInputGateModifier()) }
}

@MainActor @Observable
final class MBSheetWatch {
    static let shared = MBSheetWatch()
    static var settle: TimeInterval = 0.45

    private(set) var open = 0
    @ObservationIgnored private var waiting: [() -> Void] = []
    @ObservationIgnored private var releaseTask: Task<Void, Never>?

    func opened() {
        open += 1
        releaseTask?.cancel()
        MBInputGate.shared.lock()
    }

    func closed() {
        open = max(0, open - 1)
        MBInputGate.shared.lock()
        guard open == 0, !waiting.isEmpty else { return }
        releaseTask?.cancel()
        releaseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(Self.settle))
            guard !Task.isCancelled, let self, self.open == 0 else { return }
            let work: [() -> Void] = self.waiting
            self.waiting = []
            for w in work { w() }
        }
    }

    func afterClose(_ work: @escaping () -> Void) {
        waiting.append(work)
    }

    func reset() {
        open = 0
        waiting = []
        releaseTask?.cancel()
    }
}
