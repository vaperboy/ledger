import SwiftUI
import Countries
import Simulation

struct MBRecapCard: View {
    let summary: RecapCardSummary
    let currency: Currency
    var onFlare: () -> Void = {}

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var sheen: CGFloat = -0.4

    var body: some View {
        let content = VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(summary.title).mbText(.caption, color: MB.inkSoft)
            if let figure = summary.figure {
                MBMoney(amount: figure, currency: currency, role: .cardFigure, kind: summary.figureKind)
            }
            Text(summary.line).mbText(.caption, color: MB.ink).lineLimit(2)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 140 - 2 * MB.Space.l, maxHeight: 140 - 2 * MB.Space.l, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            if let crest = summary.crest {
                MBCrestWell(art: crest, size: .s44, label: summary.title)
                    .frame(width: 28, height: 28)
            }
        }
        Group {
            if summary.isRecord {
                content.mbFeatureCard(sheenPhase: sheen).task { await flare() }
            } else {
                content.mbCard()
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func flare() async {
        await MBMotion.sleep(reduceMotion ? 0 : 0.2)
        guard !Task.isCancelled else { return }
        onFlare()
        guard !reduceMotion else { return }
        withAnimation(MBMotion.timed(.easeInOut, 1.2)) { sheen = 1.4 }
    }
}

struct MBRecapGrid: View {
    let cards: [RecapCardSummary]
    let currency: Currency
    var onFlare: () -> Void = {}

    private var items: [MBGridItem] {
        cards.enumerated().map { (i: Int, c: RecapCardSummary) -> MBGridItem in
            let lone: Bool = i == cards.count - 1 && cards.count % 2 == 1
            return MBGridItem(id: c.id, span: lone ? .full : .half, kind: .half, priority: i)
        }
    }

    var body: some View {
        MBCardGrid(items: items) { (item: MBGridItem) in
            if let index = cards.firstIndex(where: { $0.id == item.id }) {
                MBRecapCard(summary: cards[index], currency: currency, onFlare: onFlare).mbStagger(index)
            }
        }
    }
}

struct MBRecapStage: View {
    let summary: RecapSummary
    var onFinish: () -> Void
    var onFigureLand: () -> Void = {}
    var onFlare: () -> Void = {}

    @Environment(GameStore.self) private var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var headIn = false
    @State private var figureIn = false
    @State private var storyIn = false
    @State private var cardsIn = false
    @State private var finished = false
    @AccessibilityFocusState private var titleFocused: Bool

    private var currency: Currency { store.engine?.homeCurrency ?? MBSample.currency }

    var body: some View {
        ZStack {
            MB.groundDeep.ignoresSafeArea()
            MBGround(phase: .dawn)
            ScrollView {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    head
                    if cardsIn {
                        MBRecapGrid(cards: summary.cards, currency: currency, onFlare: onFlare)
                    }
                    if cardsIn { chapters }
                    if cardsIn, let day = summary.day { dayChapter(day) }
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.top, MB.Space.xxl)
                .padding(.bottom, MB.Space.l)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) { foot }
            .onScrollGeometryChange(for: Bool.self) { (g: ScrollGeometry) -> Bool in
                g.contentSize.height > g.containerSize.height && g.contentOffset.y > g.contentSize.height - g.containerSize.height + 80
            } action: { (_: Bool, over: Bool) in
                if over { finish() }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(named: "Finish") { finish() }
        .task { await play() }
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                MBStatusPill(text: summary.range, state: .mark)
                Text(summary.title).mbText(.momentTitle, color: MB.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($titleFocused)
            }
            .offset(y: headIn || reduceMotion ? 0 : 12)
            .opacity(headIn ? 1 : 0)
            figure
            Text(summary.story).mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(storyIn ? 1 : 0)
        }
    }

    private var figure: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Profit").mbText(.cardTitle, color: MB.ink)
            ZStack(alignment: .leading) {
                MBMoney(amount: summary.headline, currency: currency, role: .heroFigure, kind: .change)
                    .hidden()
                    .accessibilityHidden(true)
                if figureIn {
                    MBRollingFigure(value: summary.headline, currency: currency, role: .heroFigure, kind: .change,
                                    start: reduceMotion ? .value(summary.headline) : .zero, duration: 0.7)
                }
            }
            if let previous = summary.previous {
                HStack(spacing: 8) {
                    let delta: Double = summary.headline - previous
                    MBPill(text: deltaText(delta), direction: delta > 0 ? .up : delta < 0 ? .down : .flat)
                    Text(summary.vsWord).mbText(.caption)
                }
                .opacity(figureIn ? 1 : 0)
                .animation(MBMotion.fade, value: figureIn)
            }
        }
        .opacity(figureIn ? 1 : 0)
        .animation(MBMotion.fade, value: figureIn)
        .accessibilityElement(children: .combine)
    }

    private func deltaText(_ d: Double) -> String {
        let p = MBMoneyFormat.parts(d, currency: currency, signed: true, short: true)
        return p.symbolTrails ? p.sign + p.digits + p.suffix + " " + p.symbol : p.sign + p.symbol + p.digits + p.suffix
    }

    @ViewBuilder private var chapters: some View {
        ForEach(Array(summary.chapters.enumerated()), id: \.offset) { (_: Int, chapter: RecapChapter) in
            switch chapter {
            case .month(let m): monthChapter(m)
            case .year(let y): yearChapter(y)
            case .digest(let d): digestChapter(d)
            }
        }
        if let annual = summary.annual {
            AnnualReportBook(summary: annual, currency: currency)
        }
    }

    private func dayChapter(_ day: DayReportSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            heading(day.title)
            Text(day.headline).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Profit that day").mbText(.cardTitle, color: MB.ink)
                MBMoney(amount: day.report.profit, currency: currency, role: .cardFigure, kind: .change)
            }
            .accessibilityElement(children: .combine)
            DayReportTable(summary: day, homeCurrency: currency, counting: false, companyCurrency: { (_: DayReportCompany) -> Currency in currency })
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recap-day")
    }

    private func heading(_ text: String) -> some View {
        Text(text).mbText(.momentTitle, color: MB.ink).accessibilityAddTraits(.isHeader).mbStagger(0)
    }

    private func monthChapter(_ m: MonthChapter) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            heading("The month")
            if !m.movers.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(m.movers.enumerated()), id: \.offset) { (n: Int, mover: WeekMover) in
                        if n > 0 { MBHairline() }
                        MBRow(title: mover.label, subtitle: nil, trailing: {
                            MBMoney(amount: mover.isCost ? -mover.change : mover.change, currency: currency, role: .rowFigure, kind: .change)
                        })
                        .mbStagger(n + 1)
                    }
                }
                .mbCard()
            }
            if !m.extremes.isEmpty {
                MBRecapGrid(cards: m.extremes.enumerated().map { (n: Int, x: WeekExtreme) -> RecapCardSummary in
                    RecapCardSummary(id: "extreme\(n)", title: x.heading, line: x.title, figure: x.profit, figureKind: .change, crest: nil, isRecord: false)
                }, currency: currency)
            }
        }
    }

    private func yearChapter(_ y: YearChapter) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            heading("The year")
            if !y.monthStrip.isEmpty {
                let labels: [String] = Array(["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"].prefix(y.monthStrip.count))
                MBBarSlots(values: y.monthStrip.map { (v: Double) -> Double? in v }, labels: labels, currentIndex: y.monthStrip.count - 1,
                           spoken: "Profit by month across the year")
                    .mbCard()
            }
            MBRecapGrid(cards: [
                RecapCardSummary(id: "taxpaid", title: "Tax paid", line: "This year", figure: y.taxPaid, figureKind: .cost, crest: nil, isRecord: false),
                RecapCardSummary(id: "networth", title: "Net worth", line: "Change this year", figure: y.netWorthChange, figureKind: .change, crest: nil, isRecord: false),
            ], currency: currency)
            if !y.tax.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(y.tax.enumerated()), id: \.element.id) { (n: Int, l: TaxLine) in
                        if n > 0 { MBHairline() }
                        MBRow(title: l.title, subtitle: l.rule, trailing: {
                            MBMoney(amount: l.amount, currency: currency, role: .rowFigure, kind: .cost)
                        })
                    }
                }
                .mbCard()
            }
        }
    }

    private func digestChapter(_ d: DigestChapter) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if !d.changes.isEmpty {
                list("What changed", d.changes, dot: MB.brassHi)
            }
            if !d.risks.isEmpty {
                list("Risks", d.risks, dot: MB.caution)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Decisions").mbText(.cardTitle, color: MB.ink)
                Text(decisionsLine(d)).mbText(.caption, color: MB.inkSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func decisionsLine(_ d: DigestChapter) -> String {
        let answered: String = d.decisionsAnswered == 1 ? "1 answered" : "\(d.decisionsAnswered) answered"
        let open: String = d.decisionsOpen == 0 ? "none waiting" : "\(d.decisionsOpen) waiting"
        return answered + ", " + open
    }

    private func list(_ title: String, _ lines: [String], dot: Color) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.cardTitle, color: MB.ink)
            ForEach(Array(lines.enumerated()), id: \.offset) { (n: Int, line: String) in
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Circle().fill(dot).frame(width: 6, height: 6)
                    Text(line).mbText(.caption, color: MB.ink)
                }
                .mbStagger(n)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private var foot: some View {
        VStack(spacing: MB.Space.s) {
            if summary.offersGrant && !summary.isReplay { DoubleGrantLink() }
            Button(summary.isReplay ? "Close the report" : summary.nextWeekTitle) { finish() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("report-continue")
            Text("or swipe up to finish").mbText(.micro, color: MB.inkFaint)
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.m)
        .frame(maxWidth: .infinity)
        .background(MB.groundDeep.ignoresSafeArea())
        .opacity(cardsIn ? 1 : 0)
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        onFinish()
    }

    private func play() async {
        titleFocused = true
        if reduceMotion {
            withAnimation(MBMotion.fade) { headIn = true; figureIn = true; storyIn = true; cardsIn = true }
            onFigureLand()
            return
        }
        await MBMotion.sleep(0.15)
        guard !Task.isCancelled else { return }
        withAnimation(MBMotion.enter) { headIn = true }
        await MBMotion.sleep(0.15)
        guard !Task.isCancelled else { return }
        figureIn = true
        await MBMotion.sleep(0.7)
        guard !Task.isCancelled else { return }
        onFigureLand()
        await MBMotion.sleep(0.05)
        guard !Task.isCancelled else { return }
        withAnimation(MBMotion.timed(.easeOut, 0.2)) { storyIn = true }
        await MBMotion.sleep(0.15)
        guard !Task.isCancelled else { return }
        cardsIn = true
    }
}
