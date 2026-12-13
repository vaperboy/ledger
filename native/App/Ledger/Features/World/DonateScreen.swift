import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct DonateEntry: Equatable, Sendable, Identifiable {
    let id: Int
    let name: String
    let date: String
    let amount: Double
}

struct DonateSummary: ScreenSummary {
    let cash: Double
    let balance: Double
    let total: Double
    let entries: [DonateEntry]

    static func make(_ e: GameEngine, _ r: WorldRead) -> DonateSummary {
        let rows: [DonateEntry] = r.gov.donations.prefix(30).map { (d: GovDonation) -> DonateEntry in
            DonateEntry(id: d.id, name: r.shown(d.name, account: d.account), date: CivicWords.date(d.week), amount: d.amount)
        }
        let total: Double = r.gov.donations.reduce(0) { $0 + $1.amount }
        return DonateSummary(cash: e.state.cash, balance: r.gov.treasury.balance, total: total, entries: rows)
    }
}

struct WorldBackRow: View {
    var action: () -> Void

    var body: some View {
        HStack {
            MBRoundButton(icon: .back, label: "Back", size: 32, action: action)
            Spacer(minLength: 0)
        }
    }
}

struct DonateScreen: View {
    var e: GameEngine
    var r: WorldRead
    var back: () -> Void
    @Environment(GameStore.self) var store
    @State private var text = ""
    @State private var known: Set<Int>? = nil

    private var summary: DonateSummary {
        store.summary("world.donate") { (g: GameEngine) -> DonateSummary in DonateSummary.make(g, r) } ?? DonateSummary.make(e, r)
    }

    private func amount() -> Double? {
        guard let v = CivicWords.number(text) else { return nil }
        let a: Double = v.rounded()
        return a >= 1 ? a : nil
    }

    private func blocked(_ s: DonateSummary) -> String? {
        guard let a = amount() else { return "Type an amount of at least \(r.cur.display(1))." }
        if a > s.cash { return "You hold \(r.cur.display(s.cash)) in cash." }
        return nil
    }

    var body: some View {
        let s: DonateSummary = summary
        return MBScroll {
            WorldBackRow(action: back)
            MBHeroFigure(label: "The treasury", amount: s.balance, currency: r.cur, unit: "", delta: nil, deltaCaption: "")
            pledge(s)
            roll(s)
        }
        .accessibilityIdentifier("world-donate")
        .mbScreen(title: "Donate", subtitle: "A gift to the world treasury", accent: MBAccent.pledge, showsBack: false)
    }

    private func pledge(_ s: DonateSummary) -> some View {
        let reason: String? = blocked(s)
        let a: Double? = amount()
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            Text("What this does not buy").mbText(.cardTitle, color: MB.ink)
            VStack(alignment: .leading, spacing: MB.Space.s) {
                noLine("No office and no vote.")
                noLine("No price support and no favours.")
                noLine("The gift is public, with your name, and is final.")
            }
            MBField(text: $text, prefix: r.cur.country.currencySymbol, message: text.isEmpty ? nil : reason, isAmount: true)
            HStack(spacing: MB.Space.s) {
                ForEach([0.01, 0.05, 0.25], id: \.self) { (f: Double) in
                    let v: Double = (s.cash * f).rounded()
                    MBChip(title: CivicWords.pct(f) + " of cash", isSelected: a == v && v >= 1) {
                        MBHaptics.play(.tick)
                        text = String(Int(v))
                    }
                    .disabled(v < 1)
                }
                Spacer(minLength: 0)
            }
            HStack {
                Text("You hold").mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                MBRollingFigure(value: s.cash, currency: r.cur, role: .rowFigure)
            }
            MBHoldButton(title: "Hold to give" + (a.map { " " + r.cur.display($0) } ?? ""), doneTitle: "Given", tone: .gold, identifier: "donate-give") {
                if let a { donate(a, s) }
            }
            .disabled(reason != nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func noLine(_ t: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text("\u{2013}").mbText(.body, color: MB.inkFaint)
            Text(t).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func donate(_ a: Double, _ s: DonateSummary) {
        let before: Set<Int> = Set(s.entries.map(\.id))
        let ok: Bool = store.govRun { (st: inout GameState, _: GameData, _: FinanceContext) -> Void in
            try GovernmentBridge.donate(&st, amount: a)
        }
        guard ok else { return }
        withAnimation(MBMotion.fade) { text = "" }
        withAnimation(MBMotion.enter) { known = before }
        store.tell("", "The gift is in the treasury and on the public roll.", tone: "good")
    }

    private func roll(_ s: DonateSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack {
                Text("Roll of donors").mbText(.cardTitle, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                if !s.entries.isEmpty {
                    HStack(spacing: MB.Space.s) {
                        Text("Given in all").mbText(.caption, color: MB.inkSoft)
                        MBMoney(amount: s.total, currency: r.cur, role: .rowFigure, kind: .amount, countsUp: true)
                    }
                }
            }
            if s.entries.isEmpty {
                Text("No one has given yet. The first name goes at the top.").mbText(.body, color: MB.inkSoft)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(s.entries) { (d: DonateEntry) in
                        MBRow(title: d.name, subtitle: d.date, isNew: known.map { !$0.contains(d.id) } ?? false) {
                            MBMoney(amount: d.amount, currency: r.cur, role: .rowFigure, kind: .amount)
                        }
                        .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .opacity))
                    }
                }
                .animation(MBMotion.enter, value: s.entries.map(\.id))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}
