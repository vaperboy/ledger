import Observation

/// The launch sequence's state: the gold mark covers loading once per process, then hands over to the screen beneath.
@MainActor @Observable
final class LaunchState {
    static let shared = LaunchState()

    enum Phase { case drawing, holding, revealing, done }

    var phase: Phase = .drawing
    var arrivalPending = true
    var playedThisProcess = false
}
