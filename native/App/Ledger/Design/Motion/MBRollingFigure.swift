import Countries
import SwiftUI

struct MBRollingFigure: View {
    enum Start {
        case previous, zero, value(Double)
    }

    struct Delta: Identifiable {
        let id = UUID()
        var amount: Double
        var born: Date
    }

    private enum Face {
        case money(Currency, MBTextRole, MBMoneyKind)
        case plain((Double) -> String)
    }

    private let value: Double
    private let face: Face
    private let tint: Color?
    private let delta: Bool
    private let start: Start
    private let duration: Double?
    private let feedback: Bool
    private let netWorthBefore: Double?

    @Environment(GameStore.self) private var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var shown: Double
    @State private var flash: Color? = nil
    @State private var flashToken: Int = 0
    @State private var deltas: [Delta] = []
    @State private var appeared: Bool = false

    init(value: Double, currency: Currency, role: MBTextRole, kind: MBMoney.Kind = .amount, tint: Color? = nil,
         start: Start = .previous, duration: Double? = nil, feedback: Bool = false, netWorthBefore: Double? = nil) {
        self.value = value
        self.face = .money(currency, role, kind)
        self.tint = tint
        self.delta = false
        self.start = start
        self.duration = duration
        self.feedback = feedback
        self.netWorthBefore = netWorthBefore
        _shown = State(initialValue: Self.initial(start, value))
    }

    init(value: Double, format: @escaping (Double) -> String, tint: Color? = nil, delta: Bool = false,
         start: Start = .previous, duration: Double? = nil, feedback: Bool = false, netWorthBefore: Double? = nil) {
        self.value = value
        self.face = .plain(format)
        self.tint = tint
        self.delta = delta
        self.start = start
        self.duration = duration
        self.feedback = feedback
        self.netWorthBefore = netWorthBefore
        _shown = State(initialValue: Self.initial(start, value))
    }

    private static func initial(_ start: Start, _ value: Double) -> Double {
        switch start {
        case .previous: return value
        case .zero: return 0
        case .value(let v): return v
        }
    }

    static func appending(_ change: Double, to deltas: [Delta], at now: Date) -> [Delta] {
        var out = deltas
        if let last = out.last, now.timeIntervalSince(last.born) < 0.3 {
            out[out.count - 1].amount += change
        } else {
            out.append(Delta(amount: change, born: now))
        }
        return out
    }

    var body: some View {
        figure
            .overlay(alignment: .topTrailing) {
                if delta {
                    ForEach(deltas) { d in
                        MBDeltaLabel(amount: d.amount, text: deltaText(d.amount))
                            .offset(y: -2)
                    }
                }
            }
            .onAppear(perform: appear)
            .onChange(of: value) { old, new in changed(from: old, to: new) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken(value))
    }

    @ViewBuilder private var figure: some View {
        switch face {
        case let .money(currency, role, kind):
            money(currency, role, kind)
        case let .plain(format):
            let text = Text(format(shown)).monospacedDigit().contentTransition(digitTransition)
            if let color = flash ?? tint {
                text.foregroundStyle(color)
            } else {
                text
            }
        }
    }

    private func money(_ currency: Currency, _ role: MBTextRole, _ kind: MBMoneyKind) -> some View {
        let p = MBMoneyFormat.parts(shown, currency: currency, signed: kind == .change, short: false)
        let ink: Color? = flash ?? tint ?? restColor(kind)
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            if p.symbolTrails {
                Text(p.sign).mbText(role, color: ink)
                digits(p.digits, role, ink)
                Text(" " + p.symbol).mbText(role, color: ink)
            } else {
                Text(p.sign + p.symbol).mbText(role, color: ink)
                digits(p.digits, role, ink)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    private func digits(_ text: String, _ role: MBTextRole, _ ink: Color?) -> some View {
        Text(text).mbText(role, color: ink).contentTransition(digitTransition)
    }

    private var digitTransition: ContentTransition {
        reduceMotion ? .opacity : .numericText(value: shown)
    }

    private func restColor(_ kind: MBMoneyKind) -> Color {
        switch kind {
        case .amount: return MB.inkBright
        case .change: return MB.change(value)
        case .cost: return MB.ink
        }
    }

    private func spoken(_ v: Double) -> String {
        switch face {
        case let .money(currency, _, _):
            return MBMoneyFormat.parts(v, currency: currency, signed: false, short: false).spoken
        case let .plain(format):
            return format(v)
        }
    }

    private func deltaText(_ v: Double) -> String {
        switch face {
        case let .money(currency, _, _):
            let p = MBMoneyFormat.parts(v, currency: currency, signed: true, short: true)
            return p.symbolTrails ? p.sign + p.digits + p.suffix + " " + p.symbol : p.sign + p.symbol + p.digits + p.suffix
        case let .plain(format):
            return (v > 0 ? "+" : v < 0 ? "\u{2212}" : "") + format(abs(v))
        }
    }

    private func appear() {
        guard !appeared else { return }
        appeared = true
        if case .previous = start { return }
        if reduceMotion {
            shown = value
            return
        }
        let animation: Animation = duration.map { Animation.easeOut(duration: $0).speed(MBMotion.speed) } ?? MBMotion.roll
        DispatchQueue.main.async {
            withAnimation(animation) { shown = value }
        }
    }

    private func changed(from old: Double, to new: Double) {
        let change = new - old
        guard abs(change) >= 0.0001 else { return }
        let motion: Animation? = duration == 0 ? nil : MBMotion.roll
        withAnimation(motion) { shown = new }

        let toneForChange: Color = change > 0 ? MB.gain : MB.loss
        let toned: Color = (tint == MB.gain || tint == MB.loss) ? MB.inkBright : toneForChange
        withAnimation(MBMotion.flashIn) { flash = toned }
        flashToken += 1
        let token = flashToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            guard token == flashToken else { return }
            withAnimation(MBMotion.flashOut) { flash = nil }
        }

        if delta {
            let before = deltas.last?.id
            let updated = Self.appending(change, to: deltas, at: Date())
            deltas = updated
            if let added = updated.last, added.id != before {
                let id = added.id
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                    deltas.removeAll { $0.id == id }
                }
            }
        }

        if feedback {
            if let base = netWorthBefore {
                MBHaptics.money(change, netWorthBefore: base, duringDayTurn: store.isAdvancing)
                if let size = MBMoneySize.of(change: change, netWorthBefore: base) {
                    MBSound.play(change > 0 ? .coinIn(size) : .coinOut(size))
                }
            }
            let direction = change > 0 ? "Up" : "Down"
            AccessibilityNotification.Announcement("\(direction) \(spoken(abs(change))), now \(spoken(new))").post()
        }
    }
}
