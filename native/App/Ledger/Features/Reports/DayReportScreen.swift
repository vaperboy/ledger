import SwiftUI
import Countries
import GameCore
import Simulation

struct DayReportSummary: Equatable, Sendable, Identifiable {
    var id: String
    var report: DayReport
    var closedWeek: Bool = false
    var news: [Celebration] = []

    static func make(_ r: DayResult) -> DayReportSummary {
        DayReportSummary(id: GameStore.saveID(r.engine.state) + ".\(r.engine.state.week).\(r.engine.state.day)", report: r.report,
                         closedWeek: r.outcome.completedWeek, news: split(r.celebrations).listed)
    }

    static func split(_ all: [Celebration]) -> (featured: [Celebration], listed: [Celebration]) {
        let best: Celebration? = all.first(where: { (c: Celebration) -> Bool in c.kind == "milestone" && c.title.hasPrefix("Level ") })
            ?? all.first(where: { (c: Celebration) -> Bool in c.kind == "trophy" })
            ?? all.first
        return (best.map { [$0] } ?? [], all.filter { (c: Celebration) -> Bool in c.id != best?.id })
    }

    var headline: String { report.why?.text ?? Self.headline(report) }

    static func headline(_ r: DayReport) -> String {
        let before: Double? = r.recentProfits.dropLast().last
        let mood: String
        if r.profit < -0.5 { mood = "A loss today." }
        else if r.profit <= 0.5 { mood = "A quiet day." }
        else if let before, r.profit < before { mood = "A slower day." }
        else { mood = "A good day." }
        let news: String? = r.profit >= 0 ? r.good.first : r.bad.first
        guard let news, !news.isEmpty else { return mood }
        return mood + " " + GameEngine.firstSentence(news)
    }
}

struct DayReportOpenRows: Equatable, Sendable {
    private(set) var open: Set<String> = []

    func isOpen(_ id: String) -> Bool { open.contains(id) }

    mutating func toggle(_ id: String) {
        if open.contains(id) { open.remove(id) } else { open.insert(id) }
    }
}

struct DayReportTable: View {
    let summary: DayReportSummary
    let homeCurrency: Currency
    var counting = true
    var companyCurrency: (Int) -> Currency
    var onStep: ((Suggestion.Action) -> Void)? = nil
    var onRival: ((String?) -> Void)? = nil
    @State private var rows = DayReportOpenRows()
    @State private var totalPulse = false

    private var r: DayReport { summary.report }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            head
            if !r.yours.isEmpty { yoursCard }
            if !summary.news.isEmpty { newsCard }
            if r.recentProfits.count > 1 { DayReportWeek(profits: r.recentProfits, currency: homeCurrency) }
            if hasReasons { reasons }
            if let onStep, let step = r.nextStep { nextStep(step, onStep) }
            if !r.rivals.isEmpty { rivalsCard }
            if !r.lines.isEmpty { linesCard }
            if r.lines.contains(where: { !$0.countsInResult }) { setAsideCard }
            DayReportNext(promise: r.nextDay)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day-report-table")
        .task {
            guard counting else { return }
            await MBMotion.sleep(0.9)
            totalPulse.toggle()
        }
    }

    private var yoursCard: some View {
        VStack(spacing: 0) {
            ForEach(r.yours) { (line: DayOwnLine) in
                reasonRow(line.text, detail: "", amount: nil, currency: homeCurrency, tone: line.good ? MB.gain : MB.loss)
                if line.id != r.yours.last?.id { MBHairline() }
            }
        }
        .mbCard(lift: .flat)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day-report-yours")
    }

    private var newsCard: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Also today").mbText(.overline, color: MB.inkSoft).accessibilityAddTraits(.isHeader)
            MBRowStack(inset: 0) {
                ForEach(summary.news) { (c: Celebration) in
                    MBRow(title: c.title, subtitle: c.detail, leading: { EmptyView() }, trailing: {
                        MBIconView(c.kind == "trophy" ? .trophy : .flag, size: MB.Icon.m, color: MB.brass)
                    })
                    .accessibilityIdentifier("day-report-news-\(c.id)")
                }
            }
        }
        .mbCard(lift: .flat)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day-report-news")
    }

    private static let rivalsShown = 3

    private var rivalsCard: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Rivals near you").mbText(.overline, color: MB.inkSoft).accessibilityAddTraits(.isHeader)
            ForEach(Array(r.rivals.prefix(Self.rivalsShown).enumerated()), id: \.element.id) { (pair: (offset: Int, element: DayReportRival)) in
                rivalRow(pair.element, at: pair.offset)
            }
            if r.rivals.count > Self.rivalsShown, let onRival {
                Button("See all \(r.rivals.count) rivals") { onRival(nil) }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("day-report-rivals-all")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day-report-rivals")
    }

    @ViewBuilder private func rivalRow(_ rival: DayReportRival, at index: Int) -> some View {
        let line = HStack(spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(rival.name).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Text(rival.owner + " \u{00B7} " + rival.market).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: MB.Space.s)
            Text(PlayerCompetitorsSection.priceWord(rival.priceLevel)).mbText(.caption, color: MB.inkSoft)
            if !rival.placeID.isEmpty, onRival != nil { MBIconView(.pin, size: MB.Icon.m, color: MB.brass) }
        }
        .frame(minHeight: MB.Space.row)
        .contentShape(Rectangle())
        if !rival.placeID.isEmpty, let onRival {
            Button { onRival(rival.placeID) } label: { line }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityHint("Shows it on the map")
                .accessibilityIdentifier("day-report-rival-\(index)")
        } else {
            line.accessibilityElement(children: .combine).accessibilityIdentifier("day-report-rival-\(index)")
        }
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(r.weekdayDate.uppercased()).mbText(.overline, color: MB.inkSoft)
            Text(summary.headline).mbText(.cardTitle).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("day-report-headline")
            if let onStep, let why = r.why, let id = why.companyID {
                Button("See why") { onStep(.openCompany(id, section: why.section)) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                    .accessibilityIdentifier("day-report-why")
            }
            if let win = r.win { winRow(win) }
            MBMoney(amount: r.profit, currency: homeCurrency, role: .dashFigure, kind: .change, countsUp: counting)
                .mbSuccessPulse(totalPulse)
                .accessibilityIdentifier("day-report-total")
            Text("profit today").mbText(.caption, color: MB.inkSoft)
            HStack(spacing: MB.Space.s) {
                Text("Cash after").mbText(.caption, color: MB.inkSoft)
                MBMoney(amount: r.cashEnd, currency: homeCurrency, role: .rowFigure, kind: .amount, countsUp: counting)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("day-report-balance")
            if !r.cashMoves.isEmpty { cashRow }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static let cashRowID = "cash"

    private var cashRow: some View {
        let isOpen: Bool = rows.isOpen(Self.cashRowID)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Button {
                MBHaptics.play(.tick)
                withAnimation(MBMotion.fade) { rows.toggle(Self.cashRowID) }
            } label: {
                HStack(spacing: MB.Space.s) {
                    Text("Cash changed today").mbText(.caption, color: MB.inkSoft)
                    MBMoney(amount: r.cashChange, currency: homeCurrency, role: .rowFigure, kind: .change)
                    MBIconView(.chevron, size: 14, color: MB.inkFaint).rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .frame(minHeight: MB.Space.row)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityValue(isOpen ? "Open" : "Closed")
            .accessibilityHint("Shows what moved your cash")
            .accessibilityIdentifier("day-report-cash")
            if isOpen {
                ForEach(r.cashMoves) { (move: DayReportItem) in
                    HStack(spacing: MB.Space.s) {
                        Text(move.label).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: MB.Space.s)
                        MBMoney(amount: move.amount, currency: homeCurrency, role: .smallFigure, kind: .change)
                    }
                    .padding(.leading, MB.Space.m)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func winRow(_ win: DayWin) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            MBIconView(.check, size: MB.Icon.m, color: MB.gain).accessibilityHidden(true)
            Text(win.text).mbText(.name, color: MB.gain).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("day-report-win")
    }

    private var hasReasons: Bool { !r.missed.isEmpty || !r.good.isEmpty || !r.bad.isEmpty || r.companies.count > 1 }

    private var reasons: some View {
        VStack(spacing: 0) {
            if r.companies.count > 1 {
                ForEach(r.companies) { (c: DayReportCompany) in
                    reasonRow(c.name, detail: "Profit today", amount: c.profit, currency: companyCurrency(c.id), tone: c.profit < 0 ? MB.loss : MB.gain)
                    MBHairline()
                }
            }
            ForEach(r.missed) { (m: DayReportReason) in
                reasonRow(m.text, detail: m.missedSales == nil ? m.company : m.company + " \u{00B7} missed sales", amount: m.missedSales.map { -$0 },
                          currency: homeCurrency, tone: MB.caution)
                MBHairline()
            }
            ForEach(Array(r.good.prefix(3).enumerated()), id: \.offset) { (_: Int, title: String) in
                reasonRow(title, detail: "", amount: nil, currency: homeCurrency, tone: MB.gain)
                MBHairline()
            }
            ForEach(Array(r.bad.prefix(3).enumerated()), id: \.offset) { (_: Int, title: String) in
                reasonRow(title, detail: "", amount: nil, currency: homeCurrency, tone: MB.loss)
                MBHairline()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day-report-reasons")
    }

    private func reasonRow(_ title: String, detail: String, amount: Double?, currency: Currency, tone: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Circle().fill(tone).frame(width: 7, height: 7).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.name).fixedSize(horizontal: false, vertical: true)
                if !detail.isEmpty { Text(detail).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: MB.Space.s)
            if let amount { MBMoney(amount: amount, currency: currency, role: .rowFigure, kind: .change) }
        }
        .padding(.vertical, MB.Space.m)
        .frame(minHeight: MB.Space.row)
        .accessibilityElement(children: .combine)
    }

    private func nextStep(_ step: DayNextStep, _ follow: @escaping (Suggestion.Action) -> Void) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("NEXT").mbText(.overline, color: MB.inkSoft)
            Text(step.title).mbText(.name).fixedSize(horizontal: false, vertical: true)
            Text(step.detail).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Button(step.buttonTitle) { follow(step.action) }
                .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                .accessibilityIdentifier("day-report-step")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private var linesCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(r.resultLines.enumerated()), id: \.element.id) { (n: Int, line: DayReportLine) in
                lineRow(line).mbStagger(n)
                MBHairline()
            }
            HStack(spacing: MB.Space.s) {
                Text("Day result").mbText(.name, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                MBMoney(amount: r.profit, currency: homeCurrency, role: .rowFigure, kind: .change)
            }
            .frame(minHeight: MB.Space.row)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("day-report-result")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private var setAsideCard: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Payments and tax, not in today's result").mbText(.overline, color: MB.inkSoft).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(r.lines.filter { !$0.countsInResult }, id: \.id) { (line: DayReportLine) in
                    lineRow(line)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func lineRow(_ line: DayReportLine) -> some View {
        let isOpen: Bool = rows.isOpen(line.id)
        return VStack(spacing: 0) {
            Button {
                MBHaptics.play(.tick)
                withAnimation(MBMotion.fade) { rows.toggle(line.id) }
            } label: {
                HStack(spacing: MB.Space.s) {
                    Text(line.label).mbText(.name, color: MB.ink)
                    Spacer(minLength: MB.Space.s)
                    MBMoney(amount: line.amount, currency: homeCurrency, role: .rowFigure, kind: line.countsInResult ? .change : .cost)
                    MBIconView(.chevron, size: 14, color: MB.inkFaint).rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .frame(minHeight: MB.Space.row)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityValue(isOpen ? "Open" : "Closed")
            .accessibilityHint("Shows where it came from")
            .accessibilityIdentifier("day-report-line-\(line.id)")
            if isOpen { detail(line) }
        }
    }

    private func detail(_ line: DayReportLine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            ForEach(line.businesses, id: \.id) { (business: DayReportBusinessLine) in
                businessBlock(business, signed: line.id == "settled")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, MB.Space.m)
        .transition(.opacity)
        .accessibilityIdentifier("day-report-detail-\(line.id)")
    }

    private func businessBlock(_ business: DayReportBusinessLine, signed: Bool) -> some View {
        let cur: Currency = companyCurrency(business.id)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.s) {
                Text(business.name).mbText(.body, color: MB.ink).lineLimit(2)
                Spacer(minLength: MB.Space.s)
                MBMoney(amount: abs(business.amount), currency: cur, role: .rowFigure, kind: .cost)
            }
            ForEach(business.items, id: \.id) { (item: DayReportItem) in
                HStack(spacing: MB.Space.s) {
                    Text(itemLabel(item, currency: cur)).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                    Spacer(minLength: MB.Space.s)
                    if signed || item.amount * business.amount < 0 {
                        MBMoney(amount: item.amount, currency: cur, role: .smallFigure, kind: .change)
                    } else {
                        MBMoney(amount: abs(item.amount), currency: cur, role: .smallFigure, kind: .cost)
                    }
                }
                .padding(.leading, MB.Space.m)
            }
            if let reason = business.reason {
                Text(reason).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, MB.Space.m)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func itemLabel(_ item: DayReportItem, currency: Currency) -> String {
        guard item.quantity > 1 else { return item.label }
        return "\(item.quantity) \u{00D7} \(item.label) at \(currency.unitPrice(abs(item.amount) / Double(item.quantity)))"
    }
}

struct DayReportStage: View {
    let summary: DayReportSummary
    var onFinish: () -> Void
    var onStep: (Suggestion.Action) -> Void
    var onRival: (String?) -> Void

    @Environment(GameStore.self) private var store
    @State private var finished = false
    @State private var arrived = false

    private var home: Currency { store.engine?.homeCurrency ?? MBSample.currency }

    private func currency(ofCompany id: Int) -> Currency {
        guard let e = store.engine, let c = e.state.company(id) else { return home }
        return e.currency(for: c)
    }

    var body: some View {
        ZStack {
            Rectangle().fill(MBInk(MB.groundDeep)).ignoresSafeArea()
            ScrollView {
                DayReportTable(summary: summary, homeCurrency: home, companyCurrency: currency(ofCompany:), onStep: { (a: Suggestion.Action) in follow(a) },
                               onRival: { (place: String?) in showRival(place) })
                    .padding(.horizontal, MB.Space.page)
                    .padding(.top, MB.Space.s)
                    .padding(.bottom, MB.Space.l)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) { foot }
            .opacity(arrived ? 1 : 0)
        }
        .onAppear { withAnimation(MBMotion.reveal) { arrived = true } }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("day-report")
        .accessibilityAction(named: "Continue") { finish() }
    }

    private var foot: some View {
        VStack(spacing: MB.Space.s) {
            DoubleGrantLink()
            Button("Continue") { finish() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("report-continue")
        }
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.m)
            .frame(maxWidth: .infinity)
            .background { Rectangle().fill(MBInk(MB.groundDeep)).ignoresSafeArea() }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        onFinish()
    }

    private func showRival(_ placeID: String?) {
        guard !finished else { return }
        finished = true
        onRival(placeID)
    }

    private func follow(_ action: Suggestion.Action) {
        guard !finished else { return }
        finished = true
        onStep(action)
    }
}

struct DayReportHost: ViewModifier {
    @Environment(GameStore.self) private var store
    @Environment(AdCoordinator.self) private var ads
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var leavingID: String?

    private var current: DayReportSummary? { store.events.alarmPending ? nil : store.dayReport }

    func body(content: Content) -> some View {
        content
            .overlay {
                ZStack {
                    if let s = current {
                        DayReportStage(summary: s, onFinish: { finish(nil) }, onStep: { (a: Suggestion.Action) in finish(a) },
                                       onRival: { (place: String?) in finish(nil, then: { if let place { store.openRivalPlace(place) } else { store.openApp(.market) } }) })
                            .mbPlayerStyle(PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID()))
                            .id(s.id)
                            .opacity(leavingID == s.id && reduceMotion ? 0 : 1)
                            .mbRise(from: MBOrigin.nextDay, open: leavingID != s.id || reduceMotion)
                            .animation(reduceMotion ? MBMotion.fade : MBMotion.exit, value: leavingID)
                            .transition(.mbRise(from: MBOrigin.nextDay))
                            .task(id: s.id) { MBHaptics.play(.figureLand) }
                        if leavingID == s.id {
                            Color.clear
                                .contentShape(Rectangle())
                                .ignoresSafeArea()
                                .onTapGesture {}
                                .accessibilityHidden(true)
                        }
                    }
                }
                .animation(MBMotion.enter, value: current?.id)
            }
    }

    private func finish(_ step: Suggestion.Action?, then after: (@MainActor () -> Void)? = nil) {
        guard let id = store.dayReport?.id, leavingID != id else { return }
        leavingID = id
        store.holdNextDay()
        MBHaptics.play(.close)
        Task { @MainActor in
            await MBMotion.sleep(reduceMotion ? 0.15 : 0.28)
            store.finishDayReport(ads: ads)
            if let step { store.go(popup: step) }
            after?()
        }
    }
}

struct DayReportWeek: View {
    let profits: [Double]
    let currency: Currency

    private var top: Double { max(1, profits.map { abs($0) }.max() ?? 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(profits.count == GameEngine.recentDays ? "LAST SEVEN DAYS" : "LAST \(profits.count) DAYS").mbText(.overline, color: MB.inkSoft)
            HStack(alignment: .bottom, spacing: MB.Space.s) {
                ForEach(Array(profits.enumerated()), id: \.offset) { (i: Int, value: Double) in
                    RoundedRectangle(cornerRadius: MB.Radius.tick, style: .continuous)
                        .fill(value < 0 ? MB.loss : MB.gain)
                        .opacity(i == profits.count - 1 ? 1 : 0.45)
                        .frame(maxWidth: .infinity)
                        .frame(height: max(4, 48 * abs(value) / top))
                }
            }
            .frame(height: 48, alignment: .bottom)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Profit over the last \(profits.count) days: " + profits.map { currency.amount($0) }.joined(separator: ", "))
        .accessibilityIdentifier("day-report-week")
    }
}
