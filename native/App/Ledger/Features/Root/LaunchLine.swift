import SwiftUI
import Observation

@MainActor @Observable
final class LaunchState {
    enum Phase { case drawing, holding, revealing, done }

    static let shared = LaunchState()

    var phase: Phase = .drawing
    var arrivalPending = true
    var playedThisProcess = false
}

enum MarkPosition {
    static let centreY: CGFloat = 0.40
}
