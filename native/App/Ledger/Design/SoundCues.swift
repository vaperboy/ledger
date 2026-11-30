import Foundation

enum SoundCue {
    case dayClose, weekReport, goal, paymentOut, record, unlock, warning

    fileprivate var mapped: MBSoundCue {
        switch self {
        case .dayClose: .dayTurn
        case .weekReport: .weekClose
        case .goal: .outcomeGood
        case .paymentOut: .coinOut(.m)
        case .record, .unlock: .reward
        case .warning: .cashLow
        }
    }
}

/// Old sound calls, forwarded to the game's own sound set until each call site moves to MBSound.
@MainActor
enum SoundCues {
    static var enabled: Bool {
        get { MBSound.isEnabled }
        set { MBSound.isEnabled = newValue }
    }

    static func play(_ cue: SoundCue) {
        MBSound.play(cue.mapped)
    }

    /// Plays a cue even with sounds off, for the gallery.
    static func preview(_ cue: SoundCue) {
        MBSound.preview(cue.mapped)
    }
}
