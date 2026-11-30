import Foundation

enum PopupCue { case tap, success, warning }

/// Old haptic calls, each forwarded to the nearest Core Haptics feel until its call site moves to MBHaptics.
@MainActor
enum Haptics {
    static var enabled: Bool {
        get { MBHaptics.enabled }
        set { MBHaptics.enabled = newValue }
    }

    static func nextDay() { MBHaptics.play(.dayTurn) }
    static func countDone() { MBHaptics.play(.figureLand) }
    static func goalDone() { MBHaptics.play(.outcomeGood) }
    static func option() { MBHaptics.play(.select) }
    static func cashWarning() { MBHaptics.play(.cashLow) }

    static func play(_ cue: PopupCue) {
        switch cue {
        case .tap: MBHaptics.play(.tick)
        case .success: MBHaptics.play(.outcomeGood)
        case .warning: MBHaptics.play(.refuse)
        }
    }

    static func tap() { MBHaptics.play(.tick) }
    static func choose() { MBHaptics.play(.select) }
    static func success() { MBHaptics.play(.outcomeGood) }
    static func warning() { MBHaptics.play(.refuse) }
    static func failure() { MBHaptics.play(.refuse) }
}
