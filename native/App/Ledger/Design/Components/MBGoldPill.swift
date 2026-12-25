import SwiftUI

struct MBGoldPill: View {
    let id: String
    var showsPlus: Bool = true
    var short: Bool = false
    var open: (() -> Void)?

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    private let session = StoreSession.shared
    @State private var shown: Int
    @State private var bump = false
    @State private var showPacks = false
    @State private var delta: Delta?

    private struct Delta: Equatable {
        let id = UUID()
        let amount: Int
    }

    init(id: String, showsPlus: Bool = true, short: Bool = false, open: (() -> Void)? = nil) {
        self.open = open
        self.id = id
        self.showsPlus = showsPlus
        self.short = short
        _shown = State(initialValue: StoreSession.shared.gold)
    }

    private var opens: Bool { showsPlus || open != nil }

    var body: some View {
        Button(action: tapped) {
            HStack(spacing: MB.Space.s) {
                MBCoin(size: 24)
                figure
                if showsPlus {
                    MBRoundButton(icon: .plus, label: "Get gold", size: 30, lit: true, action: tapped)
                        .allowsHitTesting(false)
                }
            }
            .padding(.leading, MB.Space.s)
            .padding(.trailing, 5)
            .padding(.vertical, MB.Space.xxs)
            .frame(minHeight: 40)
            .background(Capsule().fill(Color.clear).mbGlass(Capsule()))
            .overlay(Capsule().strokeBorder(MBEdge(MB.cardEdge), lineWidth: MB.Stroke.hair).allowsHitTesting(false))
            .scaleEffect(bump ? 1.08 : 1)
            .contentShape(Capsule())
        }
        .buttonStyle(MBPressStyle())
        .allowsHitTesting(opens)
        .onAppear { shown = session.gold }
        .onChange(of: session.gold) { old, new in roll(from: old, to: new) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(session.adminPowers ? "Unlimited gold" : StoreText.gold(session.gold))
        .accessibilityHint(opens ? "Opens the Gold page" : "")
        .accessibilityAddTraits(opens ? .isButton : [])
        .accessibilityIdentifier("gold-pill-\(id)")
        .modifier(GoldPillPacks(on: showsPlus && open == nil, shown: $showPacks))
    }

    @ViewBuilder private var figure: some View {
        Group {
            if !session.loaded && session.server == nil {
                Text("\u{2026}").mbText(.button, color: MB.brassPale)
            } else if session.adminPowers {
                Text("Unlimited").mbText(.button, color: MB.brassPale)
            } else {
                Text(Self.amountText(shown, short: short))
                    .mbText(.button, color: MB.brassPale)
                    .monospacedDigit()
                    .contentTransition(abs(delta?.amount ?? 100) < 10 ? .identity : .numericText(value: Double(shown)))
            }
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .overlay(alignment: .topTrailing) {
            if let delta {
                MBDeltaLabel(amount: Double(delta.amount), text: deltaText(delta.amount))
                    .id(delta.id)
                    .fixedSize()
                    .offset(x: 6, y: -14)
                    .accessibilityHidden(true)
            }
        }
    }

    static func amountText(_ gold: Int, short: Bool) -> String {
        guard short, gold >= 1_000 else { return gold.whole }
        let million: Bool = gold >= 1_000_000
        let tenths: Int = gold / (million ? 100_000 : 100)
        let figure: String = (Double(tenths) / 10).atMostOneDecimal
        return figure + (million ? "M" : "k")
    }

    private func deltaText(_ n: Int) -> String {
        (n > 0 ? "+" : "\u{2212}") + abs(n).whole
    }

    private func tapped() {
        if let open { open(); return }
        if showsPlus { showPacks = true }
    }

    private func roll(from old: Int, to new: Int) {
        guard old != new else { return }
        withAnimation(reduceMotion ? MBMotion.fade : MBMotion.roll) { shown = new }
        let item = Delta(amount: new - old)
        delta = item
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.0 * TestHooks.shared.slow))
            if delta == item { delta = nil }
        }
        guard new > old, !reduceMotion else { return }
        withAnimation(MBMotion.reward) { bump = true } completion: {
            withAnimation(MBMotion.reward) { bump = false }
        }
    }
}

private struct GoldPillPacks: ViewModifier {
    var on: Bool
    @Binding var shown: Bool

    func body(content: Content) -> some View {
        if on {
            content.goldPacksPage(isPresented: $shown)
        } else {
            content
        }
    }
}
