import SwiftUI
import GameCore
import Countries
import Simulation

struct VentureListScreen: ScreenSummary {
    var rows: [VentureRow]
    var currency: Currency
    var leastCash: Double
    var cash: Double

    static func make(_ e: GameEngine) -> VentureListScreen {
        VentureListScreen(rows: e.ventureRows, currency: e.homeCurrency, leastCash: e.ventureLeastCash, cash: e.state.cash)
    }
}

struct VentureExchangeSection: View {
    @Environment(GameStore.self) var store
    var open: (MarketRoute) -> Void
    @State private var starting = false

    var body: some View {
        if let s = store.summary("venture.rows", { VentureListScreen.make($0) }) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack {
                    Text("Ventures").mbText(.cardTitle, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    Button("Start a venture") { starting = true }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .accessibilityIdentifier("venture-start")
                }
                if s.rows.isEmpty {
                    Text("No ventures yet. Start one, or wait for other players to start theirs.").mbText(.caption, color: MB.inkSoft)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(s.rows.enumerated()), id: \.element.id) { (pair: (offset: Int, element: VentureRow)) in
                            if pair.offset > 0 { Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair) }
                            row(pair.element, s.currency)
                        }
                    }
                    .mbCard(lift: .flat)
                }
            }
            .accessibilityIdentifier("venture-section")
            .mbSheet(isPresented: $starting, title: "Start a venture") {
                StartVentureSheet(currency: s.currency, leastCash: s.leastCash, cash: s.cash) { starting = false }
            }
        }
    }

    private func row(_ r: VentureRow, _ currency: Currency) -> some View {
        Button {
            MBHaptics.play(.tick)
            open(.venture(r.id))
        } label: {
            MBRow(title: r.name, subtitle: subtitle(r, currency), chevron: true) {
                if r.mineShares > 0 { Text(percent(r.minePercent)).mbText(.rowFigure, color: MB.ink) }
            }
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("venture-row-\(r.id)")
    }

    private func subtitle(_ r: VentureRow, _ currency: Currency) -> String {
        let owners = r.ownerCount == 1 ? "1 owner" : "\(r.ownerCount) owners"
        let closing = r.closing ? " \u{00B7} closing" : ""
        return "\(currency.display(r.pricePerShare)) a share \u{00B7} \(owners)\(closing)"
    }

    private func percent(_ v: Double) -> String { NumberStyle.home.percentPoints(v, decimals: 1) }
}

struct StartVentureSheet: View {
    @Environment(GameStore.self) var store
    var currency: Currency
    var leastCash: Double
    var cash: Double
    var done: () -> Void
    @State private var name = ""
    @State private var amount = 0.0

    var body: some View {
        let top = max(leastCash, (cash / 2).rounded(.down))
        let step = max(leastCash, (top / 20).rounded(.down))
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBField(text: $name, placeholder: "Name of the venture")
                .accessibilityIdentifier("venture-name")
            HStack {
                Text("You put in").mbText(.body, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                MBStepper(value: $amount, range: leastCash...top, step: step, label: "Money for the venture")
            }
            Text("\(currency.display(amount)) leaves your account and goes into the venture's own account. You get one share for each \(currency.display(1)).")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            Button("Start for \(currency.short(amount))") { start() }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || cash < amount)
                .accessibilityIdentifier("venture-start-confirm")
        }
        .onAppear { if amount < leastCash { amount = min(max(leastCash, step), top) } }
        .keyboardDismissable()
    }

    private func start() {
        guard let result = store.act({ $0.foundVenture(name: name, cash: amount) }) else { return }
        MBHaptics.play(result.isDone ? .outcomeGood : .refuse)
        store.show(result.words, tone: result.isDone ? "good" : "warn")
        if result.isDone { done() }
    }
}
