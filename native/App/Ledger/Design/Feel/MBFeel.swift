import CoreHaptics

enum MBMoneySize: Hashable, Sendable, CaseIterable {
    case s, m, l, xl

    static func of(change: Double, netWorthBefore: Double) -> MBMoneySize? {
        let amount = abs(change)
        guard amount > 0 else { return nil }
        let base = netWorthBefore > 0 ? netWorthBefore : 1_000
        let share = amount / base
        if share < 0.0001 { return nil }
        if share < 0.001 { return .s }
        if share < 0.01 { return .m }
        if share < 0.05 { return .l }
        return .xl
    }
}

enum MBHapticEvent: Equatable {
    case transient(t: Double, i: Float, s: Float)
    case continuous(t: Double, d: Double, i: Float, s: Float,
                    ramp: [(t: Double, v: Float)]?, sharpRamp: [(t: Double, v: Float)]?)

    static func == (a: MBHapticEvent, b: MBHapticEvent) -> Bool {
        switch (a, b) {
        case let (.transient(t1, i1, s1), .transient(t2, i2, s2)):
            return t1 == t2 && i1 == i2 && s1 == s2
        case let (.continuous(t1, d1, i1, s1, r1, q1), .continuous(t2, d2, i2, s2, r2, q2)):
            return t1 == t2 && d1 == d2 && i1 == i2 && s1 == s2
                && same(r1, r2) && same(q1, q2)
        default:
            return false
        }
    }

    private static func same(_ a: [(t: Double, v: Float)]?, _ b: [(t: Double, v: Float)]?) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case let (x?, y?): return x.count == y.count && zip(x, y).allSatisfy { $0.t == $1.t && $0.v == $1.v }
        default: return false
        }
    }

    var time: Double {
        switch self {
        case .transient(let t, _, _): return t
        case .continuous(let t, _, _, _, _, _): return t
        }
    }

    var end: Double {
        switch self {
        case .transient(let t, _, _): return t
        case .continuous(let t, let d, _, _, _, _): return t + d
        }
    }

    var intensity: Float {
        switch self {
        case .transient(_, let i, _): return i
        case .continuous(_, _, let i, _, _, _): return i
        }
    }

    var sharpness: Float {
        switch self {
        case .transient(_, _, let s): return s
        case .continuous(_, _, _, let s, _, _): return s
        }
    }

    fileprivate func scaled(_ k: Double) -> MBHapticEvent {
        switch self {
        case .transient(let t, let i, let s):
            return .transient(t: t * k, i: i, s: s)
        case .continuous(let t, let d, let i, let s, let r, let q):
            let f = { (p: [(t: Double, v: Float)]?) in p?.map { (t: $0.t * k, v: $0.v) } }
            return .continuous(t: t * k, d: d * k, i: i, s: s, ramp: f(r), sharpRamp: f(q))
        }
    }
}

enum MBFeel: Hashable {
    case tick, select, press, pressMain, holdClimb, holdLand, holdCancel
    case detent, step, open, close, refuse
    case dayTurn
    case moneyIn(MBMoneySize)
    case moneyOut(MBMoneySize)
    case bigPayment, cashLow, cardLand, outcomeGood, outcomeBad
    case personJoin, personLeave, sealThud, dealLost, momentRise, figureLand
    case alarm, powerDown, rewardRise, stamp, crack, gavel, rumble, bell
    case boxBurst(MBRarity)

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
        case .press, .holdClimb: return 8
        case .detent: return 7
        case .select: return 6
        case .open: return 5
        case .close: return 4
        case .tick: return 3
        case .step: return 2
        case .holdCancel: return 1
        }
    }

    var isLong: Bool {
        switch self {
        case .dayTurn, .holdClimb, .momentRise, .alarm, .powerDown: return true
        default: return false
        }
    }

    static var allCases: [MBFeel] {
        let base: [MBFeel] = [
            .tick, .select, .press, .pressMain, .holdClimb, .holdLand, .holdCancel,
            .detent, .step, .open, .close, .refuse,
            .dayTurn, .bigPayment, .cashLow, .cardLand, .outcomeGood, .outcomeBad,
            .personJoin, .personLeave, .sealThud, .dealLost, .momentRise, .figureLand,
            .alarm, .powerDown, .rewardRise, .stamp, .crack, .gavel, .rumble, .bell,
        ]
        return base + MBMoneySize.allCases.map { .moneyIn($0) }
            + MBMoneySize.allCases.map { .moneyOut($0) }
            + MBRarity.allCases.map { .boxBurst($0) }
    }

    var name: String {
        switch self {
        case .moneyIn(let size): return "moneyIn.\(size)"
        case .moneyOut(let size): return "moneyOut.\(size)"
        case .boxBurst(let rarity): return "boxBurst.\(rarity)"
        default: return "\(self)"
        }
    }

    var length: Double { events.map(\.end).max() ?? 0 }

    var events: [MBHapticEvent] { recipe }

    func events(scaledTo duration: Double) -> [MBHapticEvent] {
        let k = duration / 1.10
        return recipe.map { $0.scaled(k) }
    }

    private static func t(_ t: Double, _ i: Float, _ s: Float) -> MBHapticEvent {
        .transient(t: t, i: i, s: s)
    }

    private static func c(_ t: Double, _ d: Double, _ i: Float, _ s: Float,
                          from a: Float? = nil, to b: Float = 0) -> MBHapticEvent {
        .continuous(t: t, d: d, i: i, s: s,
                    ramp: a.map { [(t: t, v: $0), (t: t + d, v: b)] }, sharpRamp: nil)
    }

    private var recipe: [MBHapticEvent] {
        func t(_ t: Double, _ i: Float, _ s: Float) -> MBHapticEvent { Self.t(t, i, s) }
        func c(_ t: Double, _ d: Double, _ i: Float, _ s: Float,
               from a: Float? = nil, to b: Float = 0) -> MBHapticEvent {
            Self.c(t, d, i, s, from: a, to: b)
        }
        switch self {
        case .tick: return [t(0, 0.35, 0.55)]
        case .select: return [t(0, 0.45, 0.80)]
        case .press: return [t(0, 0.55, 0.45)]
        case .pressMain: return [t(0, 0.85, 0.40), t(0.045, 0.30, 0.85)]
        case .holdClimb:
            let climb = MBHapticEvent.continuous(
                t: 0, d: 1.10, i: 1.0, s: 0.30,
                ramp: [(t: 0, v: 0.20), (t: 1.10, v: 1.0)],
                sharpRamp: [(t: 0, v: 0.2), (t: 1.10, v: 0.7)])
            return [climb] + [0.30, 0.52, 0.70, 0.84, 0.95, 1.03].map { t($0, 0.5, 0.9) }
        case .holdLand: return [t(0, 1.0, 0.35), c(0, 0.12, 0.6, 0.15), t(0.14, 0.4, 0.9)]
        case .holdCancel: return [t(0, 0.25, 0.20)]
        case .detent: return [t(0, 0.60, 0.95)]
        case .step: return [t(0, 0.20, 0.60)]
        case .open: return [t(0, 0.50, 0.20)]
        case .close: return [t(0, 0.30, 0.90)]
        case .refuse: return [t(0, 0.60, 0.30), t(0.09, 0.60, 0.30)]
        case .dayTurn:
            return [c(0, 0.50, 0.5, 0.10, from: 0.2, to: 0.6), t(0.55, 0.90, 0.30), t(1.25, 0.50, 0.75)]
        case .moneyIn(let size):
            switch size {
            case .s: return [t(0, 0.35, 0.7)]
            case .m: return [t(0, 0.35, 0.6), t(0.07, 0.50, 0.7)]
            case .l: return [t(0, 0.35, 0.5), t(0.07, 0.50, 0.6), t(0.14, 0.70, 0.7)]
            case .xl: return [t(0, 0.35, 0.5), t(0.07, 0.50, 0.6), t(0.14, 0.70, 0.7), t(0.24, 0.90, 0.4)]
            }
        case .moneyOut(let size):
            switch size {
            case .s: return [t(0, 0.40, 0.4)]
            case .m: return [t(0, 0.55, 0.4), t(0.08, 0.35, 0.3)]
            case .l: return [t(0, 0.70, 0.4), t(0.08, 0.50, 0.3), t(0.16, 0.30, 0.2)]
            case .xl: return [t(0, 0.70, 0.4), t(0.08, 0.50, 0.3), t(0.16, 0.30, 0.2), c(0.22, 0.15, 0.5, 0.1)]
            }
        case .bigPayment: return [t(0, 0.4, 0.8), t(0.06, 0.5, 0.8), t(0.12, 0.6, 0.8), t(0.22, 1.0, 0.3)]
        case .cashLow: return [c(0, 0.18, 0.5, 0.2), c(0.28, 0.18, 0.5, 0.2)]
        case .cardLand: return [t(0, 0.50, 0.30)]
        case .outcomeGood: return [t(0, 0.45, 0.60), t(0.10, 0.70, 0.80)]
        case .outcomeBad: return [t(0, 0.70, 0.30), t(0.12, 0.45, 0.20)]
        case .personJoin: return [t(0, 0.40, 0.50), t(0.12, 0.60, 0.50), c(0.12, 0.20, 0.3, 0.2)]
        case .personLeave: return [c(0, 0.30, 0.5, 0.15, from: 0.5, to: 0)]
        case .sealThud: return [t(0, 1.0, 0.25), c(0, 0.10, 0.7, 0.10), t(0.11, 0.35, 0.9)]
        case .dealLost: return [t(0, 0.50, 0.90), c(0.03, 0.22, 0.4, 0.6, from: 0.4, to: 0)]
        case .momentRise: return [c(0, 0.60, 0.6, 0.20, from: 0.1, to: 0.6), t(0.60, 0.5, 0.6)]
        case .figureLand: return [t(0, 0.45, 0.90)]
        case .alarm: return [t(0, 1.0, 0.20), c(0, 0.14, 0.9, 0.10), t(0.26, 1.0, 0.20), c(0.26, 0.14, 0.9, 0.10)]
        case .powerDown:
            let taps = (0..<6).map { t(Double($0) * 0.09, 0.90 - 0.12 * Float($0), 0.3) }
            return taps + [c(0.55, 0.60, 0.4, 0.05, from: 0.4, to: 0)]
        case .rewardRise: return [t(0, 0.40, 0.60), t(0.08, 0.55, 0.70), t(0.16, 0.80, 0.85)]
        case .stamp: return [t(0, 0.90, 0.50), t(0.05, 0.30, 0.90)]
        case .crack: return [t(0, 1.0, 1.0), c(0.02, 0.25, 0.5, 0.8, from: 0.5, to: 0)]
        case .gavel: return [t(0, 0.90, 0.50), t(0.18, 0.90, 0.50)]
        case .rumble:
            return [.continuous(t: 0, d: 0.50, i: 0.45, s: 0.05,
                                ramp: [(t: 0, v: 0.2), (t: 0.25, v: 0.45), (t: 0.50, v: 0)], sharpRamp: nil)]
        case .bell:
            return [t(0, 0.80, 1.0), c(0, 0.35, 0.3, 0.9, from: 0.3, to: 0),
                    t(0.45, 0.80, 1.0), c(0.45, 0.35, 0.3, 0.9, from: 0.3, to: 0)]
        case .boxBurst(let rarity):
            switch rarity {
            case .common: return [t(0, 0.7, 0.5)]
            case .rare: return [t(0, 0.8, 0.7)]
            case .epic: return [t(0, 0.8, 0.7), t(0.08, 0.9, 0.8)]
            case .legendary: return [t(0, 0.8, 0.7), t(0.08, 0.9, 0.8), c(0.12, 0.30, 0.8, 0.4), t(0.44, 1.0, 0.9)]
            case .mythic: return [t(0, 0.9, 0.8), t(0.08, 1.0, 0.9), c(0.12, 0.45, 0.9, 0.5), t(0.44, 1.0, 1.0), t(0.60, 1.0, 0.7)]
            }
        }
    }

    func pattern(holdDuration: Double = 1.10) throws -> CHHapticPattern {
        let list = self == .holdClimb ? events(scaledTo: holdDuration) : events
        var curves: [CHHapticParameterCurve] = []
        func curve(_ id: CHHapticDynamicParameter.ID, _ points: [(t: Double, v: Float)]?) {
            guard let points else { return }
            curves.append(CHHapticParameterCurve(
                parameterID: id,
                controlPoints: points.map { .init(relativeTime: $0.t, value: $0.v) },
                relativeTime: 0))
        }
        let mapped = list.map { event -> CHHapticEvent in
            let params = [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: event.intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: event.sharpness),
            ]
            switch event {
            case .transient(let t, _, _):
                return CHHapticEvent(eventType: .hapticTransient, parameters: params, relativeTime: t)
            case .continuous(let t, let d, _, _, let r, let q):
                curve(.hapticIntensityControl, r)
                curve(.hapticSharpnessControl, q)
                return CHHapticEvent(eventType: .hapticContinuous, parameters: params,
                                     relativeTime: t, duration: d)
            }
        }
        return try CHHapticPattern(events: mapped, parameterCurves: curves)
    }
}
