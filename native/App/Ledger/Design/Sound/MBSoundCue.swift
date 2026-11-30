import Foundation

/// The game's sound cues; each one is a `.caf` file in the app bundle.
enum MBSoundCue: Hashable {
    case tap, tapMain, select, holdRise, refuse, toast
    case coinIn(MBMoneySize), coinOut(MBMoneySize)
    case till, cashLow, dayTurn, weekClose, closingBell, signature, stamp
    case momentRise, figureLand, reward, outcomeGood, outcomeBad, personJoin
    case personLeave, dealLost, crack, gavel, thunder, alarm, powerDown
    case boxBuild, boxBurst

    /// File name without the extension. Size XL plays the L file.
    var fileName: String {
        switch self {
        case .tap: "ui_tap"
        case .tapMain: "ui_tap_main"
        case .select: "ui_select"
        case .holdRise: "ui_hold_rise"
        case .refuse: "ui_refuse"
        case .toast: "ui_toast"
        case .coinIn(let size): "coin_in_\(Self.letter(size))"
        case .coinOut(let size): "coin_out_\(Self.letter(size))"
        case .till: "till"
        case .cashLow: "cash_low"
        case .dayTurn: "day_turn"
        case .weekClose: "week_close"
        case .closingBell: "closing_bell"
        case .signature: "signature"
        case .stamp: "stamp"
        case .momentRise: "moment_rise"
        case .figureLand: "figure_land"
        case .reward: "reward"
        case .outcomeGood: "outcome_good"
        case .outcomeBad: "outcome_bad"
        case .personJoin: "person_join"
        case .personLeave: "person_leave"
        case .dealLost: "deal_lost"
        case .crack: "crack"
        case .gavel: "gavel"
        case .thunder: "thunder"
        case .alarm: "alarm"
        case .powerDown: "power_down"
        case .boxBuild: "box_build"
        case .boxBurst: "box_burst"
        }
    }

    /// Peak level in dBFS, used to decide which sound yields when too many play at once.
    var level: Double {
        switch self {
        case .tap: -20
        case .tapMain: -16
        case .select: -20
        case .holdRise: -12
        case .refuse: -16
        case .toast: -22
        case .coinIn(let size), .coinOut(let size):
            switch size {
            case .s: -20
            case .m: -18
            case .l, .xl: -14
            }
        case .till: -12
        case .cashLow: -14
        case .dayTurn: -14
        case .weekClose: -12
        case .closingBell: -12
        case .signature: -18
        case .stamp: -10
        case .momentRise: -12
        case .figureLand: -18
        case .reward: -12
        case .outcomeGood: -18
        case .outcomeBad: -16
        case .personJoin: -16
        case .personLeave: -16
        case .dealLost: -16
        case .crack: -10
        case .gavel: -10
        case .thunder: -14
        case .alarm: -6
        case .powerDown: -8
        case .boxBuild: -16
        case .boxBurst: -8
        }
    }

    /// What triggers the cue, shown beside it in the gallery.
    var firesWhen: String {
        switch self {
        case .tap: "Secondary and small controls release"
        case .tapMain: "Primary button release"
        case .select: "Tab, segment, switch change"
        case .holdRise: "While a hold button is held (stopped on release, 40 ms fade)"
        case .refuse: "Refused or locked action"
        case .toast: "A toast or an event card arrives"
        case .coinIn(let size):
            switch size {
            case .s: "Money in, size S"
            case .m: "Money in, size M"
            case .l, .xl: "Money in, size L and XL"
            }
        case .coinOut(let size):
            switch size {
            case .s: "Money out, size S"
            case .m: "Money out, size M"
            case .l, .xl: "Money out, size L and XL"
            }
        case .till: "A receipt; a big payment card"
        case .cashLow: "The cash figure turns amber or red"
        case .dayTurn: "Next day"
        case .weekClose: "The week recap opens"
        case .closingBell: "The market's day close"
        case .signature: "A signature draws (founder card, contract)"
        case .stamp: "A seal lands; a hold completes; a goal is stamped"
        case .momentRise: "A moment's stage appears"
        case .figureLand: "The moment figure's underline finishes; game-over figure rests"
        case .reward: "A claim; level up; rank; trophy"
        case .outcomeGood: "A decision resolves well; a goal completes"
        case .outcomeBad: "A decision resolves badly or expires"
        case .personJoin: "A hire joins the team"
        case .personLeave: "A person leaves"
        case .dealLost: "A deal is lost"
        case .crack: "Something breaks"
        case .gavel: "Law and authority events"
        case .thunder: "Weather and economy shocks"
        case .alarm: "An alarm card lands"
        case .powerDown: "Game over"
        case .boxBuild: "A box's hold to open (looped while held)"
        case .boxBurst: "A box bursts"
        }
    }

    /// The 34 cues that have their own file, in table order.
    static var allFiles: [MBSoundCue] {
        [
            .tap, .tapMain, .select, .holdRise, .refuse, .toast,
            .coinIn(.s), .coinIn(.m), .coinIn(.l), .coinOut(.s), .coinOut(.m), .coinOut(.l),
            .till, .cashLow, .dayTurn, .weekClose, .closingBell, .signature, .stamp,
            .momentRise, .figureLand, .reward, .outcomeGood, .outcomeBad, .personJoin,
            .personLeave, .dealLost, .crack, .gavel, .thunder, .alarm, .powerDown,
            .boxBuild, .boxBurst,
        ]
    }

    private static func letter(_ size: MBMoneySize) -> String {
        switch size {
        case .s: "s"
        case .m: "m"
        case .l, .xl: "l"
        }
    }
}
