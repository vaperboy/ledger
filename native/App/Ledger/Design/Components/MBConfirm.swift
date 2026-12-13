import SwiftUI
import Countries
import enum Events.ConfirmRule

private struct MBConfirmModifier: ViewModifier {
    @Binding var pending: PendingAction?
    @State private var asked: PendingAction?
    @State private var last: PendingAction?
    @Environment(\.outcomeStore) private var outcomeStore

    func body(content: Content) -> some View {
        let current: PendingAction? = asked
        return content
            .onChange(of: pending?.id) { _, _ in settle() }
            .modifier(MBPopupModifier(key: current.map { (p: PendingAction) -> String in "confirm-" + p.id.uuidString } ?? "confirm", priority: .confirm,
                                          active: current != nil, draw: .drawer(title: "", detent: .fit, bleed: false, paper: false),
                                          onClose: { if let p = current { answer(p, go: false) } }, onDismiss: nil,
                                          card: { () -> AnyView in
                                              guard let p = current ?? last else { return AnyView(EmptyView()) }
                                              return AnyView(MBConfirmCard(action: p, onConfirm: { answer(p, go: true) }, onCancel: { answer(p, go: false) }))
                                          }))
    }

    private func settle() {
        guard let p = pending else { asked = nil; return }
        if ConfirmThreshold.skips(p) {
            pending = nil
            run(p)
        } else {
            asked = p
            last = p
        }
    }

    private func answer(_ p: PendingAction, go: Bool) {
        guard asked?.id == p.id else { return }
        asked = nil
        pending = nil
        if go { DispatchQueue.main.async { run(p) } }
    }

    private func run(_ p: PendingAction) {
        if let s = outcomeStore { s.runConfirmed(p) } else { p.run() }
    }
}

extension View {
    func mbConfirm(_ pending: Binding<PendingAction?>) -> some View {
        modifier(MBConfirmModifier(pending: pending))
    }
}

struct MBConfirmCard: View {
    var action: PendingAction
    var onConfirm: () -> Void
    var onCancel: () -> Void

    private var effect: String { action.message.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var riskText: String {
        if !action.risk.isEmpty { return action.risk }
        return action.destructive ? "This cannot be undone." : ""
    }

    private var actionLabel: String {
        guard let amount = action.amount, let currency = action.currency, amount > 0, !action.destructive else { return action.button }
        let money: String = currency.short(amount)
        return action.button.contains(money) ? action.button : action.button + " · " + money
    }

    private var tone: MBConfirmTone {
        if let t = action.tone { return t == .danger && !action.destructive ? .warning : t }
        if action.destructive { return .warning }
        return action.amount != nil ? .investment : .info
    }

    private var icon: MBIcon {
        switch tone {
        case .danger, .warning: return .warning
        case .investment: return .chartUp
        case .success: return .check
        case .prestige: return .crown
        case .info, .neutral: return .question
        }
    }

    private var iconColor: Color {
        switch tone {
        case .danger: return MB.loss
        case .warning: return MB.caution
        default: return MB.brass
        }
    }

    private var holdDuration: Double? {
        guard let amount = action.amount, let currency = action.currency, !action.destructive, !action.plainConfirm else { return nil }
        let limit: Double = ConfirmThreshold.limit(step: ConfirmThreshold.step, currency: currency)
        guard limit > 0 else { return nil }
        if amount > 10 * limit { return 1.1 }
        if action.alwaysAsk && amount < limit { return 0.8 }
        return nil
    }

    var body: some View {
        VStack(spacing: MB.Space.m) {
            top
            Text(action.title)
                .mbText(.cardTitle)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let price = action.goldPrice {
                HStack(spacing: 8) {
                    MBIconView(.coin, size: 22, color: MB.brassHi)
                    Text(price.formatted()).mbText(.bigFigure)
                    Text("gold").mbText(.caption)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Price \(price.formatted()) gold. " + balanceLine(price))
                Text(balanceLine(price))
                    .mbText(.caption, color: MB.inkSoft)
                    .multilineTextAlignment(.center)
                    .accessibilityHidden(true)
            } else if let amount = action.amount, let currency = action.currency {
                MBMoney(amount: amount, currency: currency, role: .bigFigure, kind: .cost)
            }
            if !effect.isEmpty {
                Text(effect)
                    .mbText(.caption, color: MB.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !riskText.isEmpty {
                Text(riskText)
                    .mbText(.caption, color: action.destructive ? MB.loss : MB.caution)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, MB.Space.s)
        .mbSheetFooter {
            commit
            Button("Cancel", role: .cancel) { onCancel() }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .accessibilityIdentifier("confirm-cancel")
        }
    }

    private func balanceLine(_ price: Int) -> String {
        let have: Int = StoreSession.shared.available
        return "You have \(have.formatted()) gold, \((have - price).formatted()) after."
    }

    @ViewBuilder private var top: some View {
        if let picture = action.picture {
            RewardPicture(item: picture, size: 72)
                .frame(width: 88, height: 88)
                .mbWell()
        } else if let raw = action.icon, raw.hasPrefix("art:") {
            MBArt(.file(String(raw.dropFirst(4))))
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
        } else if let raw = action.icon, let named = MBIcon(rawValue: raw) {
            MBIconView(named, size: 28, color: MB.brass)
                .frame(width: 64, height: 64)
                .mbWell(radius: 32)
        } else {
            MBIconView(icon, size: 28, color: iconColor)
                .frame(width: 64, height: 64)
                .mbWell(radius: 32)
        }
    }

    @ViewBuilder private var commit: some View {
        if action.destructive {
            MBHoldButton(title: "Hold to " + action.button.lowercased(), doneTitle: "Done", tone: .danger, identifier: "confirm-go", action: onConfirm)
        } else if let duration = holdDuration {
            MBHoldButton(title: "Hold to pay", doneTitle: "Paid", tone: .gold, duration: duration, identifier: "confirm-go", action: onConfirm)
        } else {
            Button(actionLabel) { onConfirm() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("confirm-go")
        }
    }
}

enum MBConfirmTone {
    case neutral, success, danger, warning, info, investment, prestige
}

struct PendingAction: Identifiable {
    let id = UUID()
    var title: String
    var message: String
    var button: String
    var destructive = false
    var alwaysAsk = false
    var amount: Double? = nil
    var currency: Currency? = nil
    var goldPrice: Int? = nil
    var risk = ""
    var tone: MBConfirmTone? = nil
    var icon: String? = nil
    var picture: Unlockable? = nil
    var waitsForAnswer = false
    var plainConfirm = false
    var run: () -> Void
}

enum ConfirmThreshold {
    static let sizes: [Double] = [0, 500, 2_000, 10_000, 50_000, 250_000]
    static let defaultStep = 2
    static let key = "askBelowStep"
    static var delegated: (() -> (limit: Double, rate: Double))?
    static var step: Int {
        get {
            guard UserDefaults.standard.object(forKey: key) != nil else { return defaultStep }
            return min(max(UserDefaults.standard.integer(forKey: key), 0), sizes.count - 1)
        }
        set { UserDefaults.standard.set(min(max(newValue, 0), sizes.count - 1), forKey: key) }
    }

    static func skips(_ p: PendingAction, step: Int) -> Bool {
        var size: Double? = nil
        if let currency = p.currency {
            size = limit(step: step, currency: currency)
            if let d = delegated?(), d.limit > 0, abs(d.rate - currency.rate) < 1e-9 { size = max(size ?? 0, d.limit) }
        }
        return !ConfirmRule.asks(irreversible: p.destructive || p.alwaysAsk, amount: p.amount, limit: size)
    }
    static func skips(_ p: PendingAction) -> Bool { skips(p, step: step) }

    static func limit(step: Int, currency: Currency) -> Double {
        let i = min(max(step, 0), sizes.count - 1)
        return sizes[i] == 0 ? 0 : currency.scaledPrice(sizes[i])
    }
}
