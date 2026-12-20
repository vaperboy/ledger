import SwiftUI
import GameCore
import Countries
import Simulation
import Ventures

struct PitchBuilderScreen: ScreenSummary {
    var builder: PitchBuilder
    var currency: Currency

    static func make(_ e: GameEngine) -> PitchBuilderScreen {
        PitchBuilderScreen(builder: e.pitchBuilder(cityID: nil), currency: e.homeCurrency)
    }
}

struct PitchBuilderSheet: View {
    @Environment(GameStore.self) var store
    var open: (MarketRoute) -> Void
    var done: () -> Void
    @State private var trade: PitchTradeOption?
    @State private var query = ""
    @State private var name = ""
    @State private var styleID = PitchStyle.sampleBox.rawValue
    @State private var weeks = 8
    @State private var goal = 0.0

    var body: some View {
        if let s = store.summary("pitch.builder", { PitchBuilderScreen.make($0) }) {
            if let trade {
                form(s, trade)
            } else {
                tradeList(s)
            }
        }
    }

    private func tradeList(_ s: PitchBuilderScreen) -> some View {
        let words = query.trimmingCharacters(in: .whitespaces).lowercased()
        let shown = s.builder.trades.filter { words.isEmpty || $0.name.lowercased().contains(words) || $0.sector.lowercased().contains(words) }
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("What will the company do?").mbText(.cardTitle, color: MB.ink)
            MBField(text: $query, placeholder: "Search")
                .accessibilityIdentifier("pitch-trade-search")
            MBRowStack {
                ForEach(shown.prefix(40)) { (t: PitchTradeOption) in
                    Button {
                        MBHaptics.play(.select)
                        pick(t, s)
                    } label: {
                        MBRow(title: t.name, subtitle: t.sector, chevron: true) {
                            Text(s.currency.compact(t.startUpCost)).mbText(.rowFigure, color: MB.ink)
                        }
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("pitch-trade-\(t.id)")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pitch-trades")
    }

    private func form(_ s: PitchBuilderScreen, _ t: PitchTradeOption) -> some View {
        let c = s.currency
        let least = (s.builder.leastGoal / c.rate).rounded(.up)
        let top = max(least * 10, (t.startUpCost / c.rate * 4).rounded(.up))
        let style = s.builder.styles.first { $0.id == styleID } ?? s.builder.styles[0]
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MBField(text: $name, placeholder: "Name of the company")
                .submitLabel(.done)
                .accessibilityIdentifier("pitch-name")
            Text("How will you pitch it?").mbText(.cardTitle, color: MB.ink)
            VStack(spacing: MB.Space.xs) {
                ForEach(s.builder.styles) { (o: PitchStyleOption) in
                    MBChoiceRow(title: o.name, subtitle: "\(o.summary) \(o.looks).", trailing: c.compact(o.totalCost), selected: o.id == styleID) { styleID = o.id }
                        .accessibilityIdentifier("pitch-style-\(o.id)")
                }
            }
            HStack {
                Text("Money to raise").mbText(.body, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                MBStepper(value: $goal, range: least...top, step: max(1, (t.startUpCost / c.rate / 20).rounded(.down)), label: "Funding goal")
            }
            MBSegmented(selection: $weeks, items: s.builder.deadlines, title: { (w: Int) -> String in "\(w) weeks" }, style: .range, label: "Deadline")
            Text("\(c.amount(style.samplesCost)) for samples and \(c.amount(style.marketingCost)) for marketing leave your account now. Backers' money is held until the goal is reached. Miss the deadline and they get everything back; the samples and marketing are lost.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            Button("Start the pitch for \(c.compact(style.totalCost))") { start(s, t, style) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || s.builder.cash < style.totalCost)
                .accessibilityIdentifier("pitch-start-confirm")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pitch-form")
    }

    private func pick(_ t: PitchTradeOption, _ s: PitchBuilderScreen) {
        trade = t
        name = ""
        goal = max((s.builder.leastGoal / s.currency.rate).rounded(.up), (t.startUpCost / s.currency.rate).rounded(.up))
    }

    private func start(_ s: PitchBuilderScreen, _ t: PitchTradeOption, _ style: PitchStyleOption) {
        guard let kind = PitchStyle(rawValue: style.id) else { return }
        let money = goal * s.currency.rate
        let city = s.builder.cityID
        var started = false
        let result = store.act { (e: inout GameEngine) -> VentureActionResult in
            let r = e.startPitch(name: name, style: kind, goal: money, deadlineWeeks: weeks, tradeID: t.id, cityID: city)
            started = r.isDone
            return r
        }
        guard let result else { return }
        MBHaptics.play(started ? .outcomeGood : .refuse)
        store.show(result.words, tone: started ? "good" : "warn")
        guard started else { return }
        done()
        if let id = store.engine?.state.pitchWorld.pitches.last?.id { open(.pitch(id)) }
    }
}
