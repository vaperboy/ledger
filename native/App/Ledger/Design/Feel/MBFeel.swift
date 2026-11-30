import CoreHaptics

/// Size of a money change relative to net worth; picks the haptic and sound weight.
enum MBMoneySize: Hashable, Sendable {
    case s, m, l, xl

    /// Nil when the change is under 0.01% of net worth, else the size band.
    static func of(_ change: Double, netWorth: Double) -> MBMoneySize? {
        let amount = abs(change)
        let base = abs(netWorth)
        guard amount > 0 else { return nil }
        guard base > 0 else { return .xl }
        let share = amount / base
        if share < 0.0001 { return nil }
        if share < 0.001 { return .s }
        if share < 0.01 { return .m }
        if share < 0.05 { return .l }
        return .xl
    }
}

/// Every haptic the game plays: 12 control feels and 23 event patterns.
enum MBFeel: Hashable {
    // Controls
    case tick, select, press, pressMain, holdClimb, holdLand, holdCancel
    case detent, step, open, close, refuse
    // Events
    case dayTurn
    case moneyIn(MBMoneySize)
    case moneyOut(MBMoneySize)
    case bigPayment, cashLow, cardLand, outcomeGood, outcomeBad
    case personJoin, personLeave, sealThud, dealLost, momentRise, figureLand
    case alarm, powerDown, rewardRise, stamp, crack, gavel, rumble, bell
    case boxBurst(MBRarity)

    /// Order for the one-per-turn rule; the larger number wins.
    var priority: Int {
        switch self {
        case .alarm: return 34
        case .powerDown: return 33
        case .dayTurn: return 32
        case .sealThud: return 31
        case .holdLand: return 30
        case .momentRise: return 29
        case .bigPayment: return 28
        case .boxBurst: return 27
        case .rewardRise: return 26
        case .stamp: return 25
        case .crack: return 24
        case .gavel: return 23
        case .bell: return 22
        case .rumble: return 21
        case .outcomeBad: return 20
        case .outcomeGood: return 19
        case .personJoin: return 18
        case .personLeave: return 17
        case .dealLost: return 16
        case .cashLow: return 15
        case .moneyOut: return 14
        case .moneyIn: return 13
        case .figureLand: return 12
        case .cardLand: return 11
        case .refuse: return 10
        case .pressMain: return 9
        case .press: return 8
        case .detent: return 7
        case .select: return 6
        case .open: return 5
        case .close: return 4
        case .tick: return 3
        case .step: return 2
        case .holdClimb: return 1
        case .holdCancel: return 0
        }
    }

    /// Patterns longer than 0.3 s that lower-priority requests must not cut off.
    var isLong: Bool {
        switch self {
        case .dayTurn, .holdClimb, .momentRise, .alarm, .powerDown: return true
        default: return false
        }
    }

    // MARK: Recipes

    private enum Kind { case transient, continuous }

    private struct Beat {
        let kind: Kind
        let time: Double
        let duration: Double
        let intensity: Double
        let sharpness: Double
    }

    private struct Ramp {
        let sharpness: Bool
        let points: [(time: Double, value: Double)]
    }

    private static func tap(_ t: Double, _ i: Double, _ s: Double) -> Beat {
        Beat(kind: .transient, time: t, duration: 0, intensity: i, sharpness: s)
    }

    private static func hum(_ t: Double, _ d: Double, _ i: Double, _ s: Double) -> Beat {
        Beat(kind: .continuous, time: t, duration: d, intensity: i, sharpness: s)
    }

    /// Intensity ramp from `a` to `b` across a continuous event that starts at `t`.
    private static func ramp(_ t: Double, _ d: Double, _ a: Double, _ b: Double) -> Ramp {
        Ramp(sharpness: false, points: [(t, a), (t + d, b)])
    }

    private func recipe(holdDuration: Double) -> (beats: [Beat], ramps: [Ramp]) {
        let t = Self.tap, c = Self.hum
        switch self {
        case .tick: return ([t(0, 0.35, 0.55)], [])
        case .select: return ([t(0, 0.45, 0.80)], [])
        case .press: return ([t(0, 0.55, 0.45)], [])
        case .pressMain: return ([t(0, 0.85, 0.40), t(0.045, 0.30, 0.85)], [])
        case .holdClimb:
            let k = holdDuration / 1.10
            let ticks = [0.30, 0.52, 0.70, 0.84, 0.95, 1.03].map { t($0 * k, 0.5, 0.9) }
            return ([c(0, 1.10 * k, 1.0, 0.30)] + ticks,
                    [Self.ramp(0, 1.10 * k, 0.20, 1.0),
                     Ramp(sharpness: true, points: [(0, 0.2), (1.10 * k, 0.7)])])
        case .holdLand: return ([t(0, 1.0, 0.35), c(0, 0.12, 0.6, 0.15), t(0.14, 0.4, 0.9)], [])
        case .holdCancel: return ([t(0, 0.25, 0.20)], [])
        case .detent: return ([t(0, 0.60, 0.95)], [])
        case .step: return ([t(0, 0.20, 0.60)], [])
        case .open: return ([t(0, 0.50, 0.20)], [])
        case .close: return ([t(0, 0.30, 0.90)], [])
        case .refuse: return ([t(0, 0.60, 0.30), t(0.09, 0.60, 0.30)], [])
        case .dayTurn:
            return ([c(0, 0.50, 0.5, 0.10), t(0.55, 0.90, 0.30), t(1.25, 0.50, 0.75)],
                    [Self.ramp(0, 0.50, 0.2, 0.6)])
        case .moneyIn(let size):
            switch size {
            case .s: return ([t(0, 0.35, 0.7)], [])
            case .m: return ([t(0, 0.35, 0.6), t(0.07, 0.50, 0.7)], [])
            case .l: return ([t(0, 0.35, 0.5), t(0.07, 0.50, 0.6), t(0.14, 0.70, 0.7)], [])
            case .xl:
                return ([t(0, 0.35, 0.5), t(0.07, 0.50, 0.6), t(0.14, 0.70, 0.7), t(0.24, 0.90, 0.4)], [])
            }
        case .moneyOut(let size):
            switch size {
            case .s: return ([t(0, 0.40, 0.4)], [])
            case .m: return ([t(0, 0.55, 0.4), t(0.08, 0.35, 0.3)], [])
            case .l: return ([t(0, 0.70, 0.4), t(0.08, 0.50, 0.3), t(0.16, 0.30, 0.2)], [])
            case .xl:
                return ([t(0, 0.70, 0.4), t(0.08, 0.50, 0.3), t(0.16, 0.30, 0.2), c(0.22, 0.15, 0.5, 0.1)], [])
            }
        case .bigPayment:
            return ([t(0, 0.4, 0.8), t(0.06, 0.5, 0.8), t(0.12, 0.6, 0.8), t(0.22, 1.0, 0.3)], [])
        case .cashLow: return ([c(0, 0.18, 0.5, 0.2), c(0.28, 0.18, 0.5, 0.2)], [])
        case .cardLand: return ([t(0, 0.50, 0.30)], [])
        case .outcomeGood: return ([t(0, 0.45, 0.60), t(0.10, 0.70, 0.80)], [])
        case .outcomeBad: return ([t(0, 0.70, 0.30), t(0.12, 0.45, 0.20)], [])
        case .personJoin: return ([t(0, 0.40, 0.50), t(0.12, 0.60, 0.50), c(0.12, 0.20, 0.3, 0.2)], [])
        case .personLeave: return ([c(0, 0.30, 0.5, 0.15)], [Self.ramp(0, 0.30, 0.5, 0.0)])
        case .sealThud: return ([t(0, 1.0, 0.25), c(0, 0.10, 0.7, 0.10), t(0.11, 0.35, 0.9)], [])
        case .dealLost:
            return ([t(0, 0.50, 0.90), c(0.03, 0.22, 0.4, 0.6)], [Self.ramp(0.03, 0.22, 0.4, 0.0)])
        case .momentRise:
            return ([c(0, 0.60, 0.6, 0.20), t(0.60, 0.5, 0.6)], [Self.ramp(0, 0.60, 0.1, 0.6)])
        case .figureLand: return ([t(0, 0.45, 0.90)], [])
        case .alarm:
            return ([t(0, 1.0, 0.20), c(0, 0.14, 0.9, 0.10), t(0.26, 1.0, 0.20), c(0.26, 0.14, 0.9, 0.10)], [])
        case .powerDown:
            let levels = [0.90, 0.78, 0.66, 0.54, 0.42, 0.30]
            let taps = levels.enumerated().map { t(Double($0.offset) * 0.09, $0.element, 0.3) }
            return (taps + [c(0.55, 0.60, 0.4, 0.05)], [Self.ramp(0.55, 0.60, 0.4, 0.0)])
        case .rewardRise: return ([t(0, 0.40, 0.60), t(0.08, 0.55, 0.70), t(0.16, 0.80, 0.85)], [])
        case .stamp: return ([t(0, 0.90, 0.50), t(0.05, 0.30, 0.90)], [])
        case .crack: return ([t(0, 1.0, 1.0), c(0.02, 0.25, 0.5, 0.8)], [Self.ramp(0.02, 0.25, 0.5, 0.0)])
        case .gavel: return ([t(0, 0.90, 0.50), t(0.18, 0.90, 0.50)], [])
        case .rumble:
            return ([c(0, 0.50, 0.45, 0.05)],
                    [Ramp(sharpness: false, points: [(0, 0.2), (0.25, 0.45), (0.50, 0.0)])])
        case .bell:
            return ([t(0, 0.80, 1.0), c(0, 0.35, 0.3, 0.9), t(0.45, 0.80, 1.0), c(0.45, 0.35, 0.3, 0.9)],
                    [Self.ramp(0, 0.35, 0.3, 0.0), Self.ramp(0.45, 0.35, 0.3, 0.0)])
        case .boxBurst(let rarity):
            switch rarity {
            case .common: return ([t(0, 0.7, 0.5)], [])
            case .rare: return ([t(0, 0.8, 0.7)], [])
            case .epic: return ([t(0, 0.8, 0.7), t(0.08, 0.9, 0.8)], [])
            case .legendary:
                return ([t(0, 0.8, 0.7), t(0.08, 0.9, 0.8), c(0.12, 0.30, 0.8, 0.4), t(0.44, 1.0, 0.9)], [])
            }
        }
    }

    /// Builds the Core Haptics pattern; `holdDuration` only stretches `holdClimb`.
    func pattern(holdDuration: Double = 1.10) throws -> CHHapticPattern {
        let (beats, ramps) = recipe(holdDuration: holdDuration)
        let events = beats.map { beat -> CHHapticEvent in
            let params = [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(beat.intensity)),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(beat.sharpness)),
            ]
            switch beat.kind {
            case .transient:
                return CHHapticEvent(eventType: .hapticTransient, parameters: params, relativeTime: beat.time)
            case .continuous:
                return CHHapticEvent(eventType: .hapticContinuous, parameters: params,
                                     relativeTime: beat.time, duration: beat.duration)
            }
        }
        let curves = ramps.map { ramp in
            CHHapticParameterCurve(
                parameterID: ramp.sharpness ? .hapticSharpnessControl : .hapticIntensityControl,
                controlPoints: ramp.points.map {
                    CHHapticParameterCurve.ControlPoint(relativeTime: $0.time, value: Float($0.value))
                },
                relativeTime: 0)
        }
        return try CHHapticPattern(events: events, parameterCurves: curves)
    }
}
