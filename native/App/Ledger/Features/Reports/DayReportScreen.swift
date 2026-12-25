import SwiftUI
import Countries
import GameCore
import Simulation

struct DayReportSummary: Equatable, Sendable, Identifiable {
    var id: String
    var report: DayReport
    var closedWeek: Bool = false
    var news: [Celebration] = []
    var again = false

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
        let before: Double? = r.dayBefore?.profit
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

enum DayReportEntry: Identifiable, Equatable {
    case line(DayReportLine)

    var id: String {
        switch self {
        case .line(let line): return line.id
        }
    }

    var line: DayReportLine {
        switch self {
        case .line(let line): return line
        }
    }

    static func entries(_ lines: [DayReportLine]) -> [DayReportEntry] { lines.map { .line($0) } }
}

enum DayReportWords {
    static func caption(_ profit: Double) -> String {
        if profit < -0.5 { return "lost today" }
        if profit > 0.5 { return "earned today" }
        return "today"
    }

    static let total = "Today\u{2019}s total"

    static func wholeDayDetail(lines: Int, week: Bool) -> String {
        let money: String = lines == 1 ? "1 money line" : "All \(lines) money lines"
        return week ? money + " and the last 7 days" : money
    }

    static let companiesShown = 4

    static func homeProfit(_ company: DayReportCompany, report: DayReport) -> Double {
        report.resultLines.flatMap(\.businesses).filter { (b: DayReportBusinessLine) -> Bool in b.id == company.id }
            .reduce(0) { (sum: Double, b: DayReportBusinessLine) -> Double in sum + b.homeAmount }
    }

    static func shownCompanies<Row>(_ all: [Row], profit: (Row) -> Double) -> [Row] {
        guard all.count > companiesShown else { return all }
        let ranked: [Row] = all.sorted { profit($0) < profit($1) }
        return Array(ranked.prefix(companiesShown - 1)) + ranked.suffix(1)
    }

    static func companyReason(_ c: DayReportCompany, report: DayReport) -> (text: String, good: Bool) {
        if let win = report.win, win.companyID == c.id { return (win.text, true) }
        if let missed = report.missed.first(where: { (m: DayReportReason) -> Bool in m.id == c.id }) { return (missed.text, false) }
        if c.units > 0 { return ("\(c.units) sold today", false) }
        return ("Nothing sold today", false)
    }

    static func endLines(_ r: DayReport) -> [String] {
        r.nextDay.map { ["Next day: " + $0.text] } ?? []
    }

    static func chevronTurn(open: Bool) -> Double { open ? -90 : 90 }

    static func showsBusinessFigure(_ line: DayReportLine, companies: Int) -> Bool {
        if line.businesses.count > 1 || companies > 1 { return true }
        return line.note == nil && line.businesses.allSatisfy { $0.items.isEmpty && $0.reason == nil }
    }

    static func icon(_ id: String) -> MBIcon {
        switch id {
        case "revenue": return .till
        case "wages": return .team
        case "rent": return .building
        case "supplies": return .truck
        case "marketing": return .bell
        case "equipment": return .wrench
        case "insurance": return .shield
        case "interest": return .bank
        case "oneoff": return .tag
        case "fines": return .gavel
        case "losses": return .exchange
        case "contracts": return .signature
        case "tax", "taxbill": return .document
        default: return .coinOut
        }
    }
}

struct DayReportCompanyRow: View {
    let company: DayReportCompany
    let report: DayReport
    let currency: Currency
    var body: some View {
        let why = DayReportWords.companyReason(company, report: report)
        return HStack(spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(company.name).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Text(why.text).mbText(.caption, color: why.good ? MB.gain : MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: MB.Space.s)
            MBMoney(amount: DayReportWords.homeProfit(company, report: report), currency: currency, role: .rowFigure, kind: .change)
        }
        .padding(.vertical, MB.Space.m)
        .frame(minHeight: MB.Space.row)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("day-report-company-\(company.id)")
    }
}

struct DayReportAct: Equatable {
    var button: String
    var title: String
    var detail: String
    var id: String
    var action: Suggestion.Action

    static func of(_ r: DayReport) -> DayReportAct? {
        if let step = r.nextStep { return DayReportAct(button: step.buttonTitle, title: step.title, detail: step.detail, id: "day-report-step", action: step.action) }
        guard let why = r.why, let id = why.companyID else { return nil }
        return DayReportAct(button: "See why", title: "", detail: "", id: "day-report-why", action: .openCompany(id, section: why.section))
    }
}

struct DayReportBars: View {
    let profits: [Double]
    let currency: Currency

    static let height: CGFloat = 68

    var body: some View {
        let kept: [Double] = Array(profits.suffix(DayReportWeekLayout.slotCount))
        let largest: Double = max(1, kept.map { abs($0) }.max() ?? 1)
        return HStack(alignment: .bottom, spacing: MB.Space.s) {
            ForEach(Array(kept.enumerated()), id: \.offset) { (i: Int, value: Double) in
                let last: Bool = i == kept.count - 1
                RoundedRectangle(cornerRadius: MB.Radius.tick, style: .continuous)
                    .fill(MBInk(last ? (value < 0 ? MB.loss : MB.gain) : MB.inkFaint))
                    .opacity(last ? 1 : 0.35)
                    .frame(maxWidth: .infinity)
                    .frame(height: max(DayReportWeekLayout.stub, Self.height * CGFloat(abs(value) / largest)))
            }
        }
        .frame(height: Self.height, alignment: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Profit over the last \(kept.count) days: " + kept.map { currency.amount($0) }.joined(separator: ", "))
        .accessibilityIdentifier("day-report-bars")
    }
}

struct DayReportTable: View {
    let summary: DayReportSummary
    let homeCurrency: Currency
    var counting = true
    var companyCurrency: (Int) -> Currency
    var onClose: (() -> Void)? = nil
    var onWhole: () -> Void = {}
    @State private var totalPulse = false

    private var r: DayReport { summary.report }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            date
            head
            if DayReportWeekLayout.shows(r.recentProfits) { DayReportBars(profits: r.recentProfits, currency: homeCurrency) }
            if !r.companies.isEmpty { companies }
            whole
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day-report-table")
        .task {
            guard counting else { return }
            await MBMotion.sleep(0.9)
            totalPulse.toggle()
        }
    }

    private var date: some View {
        HStack(spacing: MB.Space.xs) {
            if let onClose, DayReportAct.of(r) != nil {
                Button {
                    MBHaptics.play(.tick)
                    onClose()
                } label: {
                    MBIconView(.back, size: MB.Icon.m, color: MB.ink)
                        .frame(width: MB.Space.touch, height: MB.Space.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBScalePressStyle(scale: 0.94))
                .accessibilityLabel("Continue")
                .accessibilityIdentifier("report-continue")
            }
            Text(r.weekdayDate).mbText(.name, color: MB.ink)
        }
        .frame(minHeight: MB.Space.touch)
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(summary.headline).mbText(.momentTitle).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("day-report-headline")
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                MBMoney(amount: r.profit, currency: homeCurrency, role: .displayFigure, kind: .change, countsUp: counting)
                    .mbSuccessPulse(totalPulse)
                    .accessibilityLabel(homeCurrency.change(r.profit) + " " + DayReportWords.caption(r.profit))
                    .accessibilityIdentifier("day-report-total")
                Text(DayReportWords.caption(r.profit)).mbText(.caption, color: MB.inkSoft).accessibilityHidden(true)
            }
            HStack(spacing: MB.Space.xs) {
                MBMoney(amount: r.cashEnd, currency: homeCurrency, role: .rowFigure, kind: .amount, countsUp: counting)
                Text("in the bank").mbText(.caption, color: MB.inkSoft)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("day-report-balance")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var companies: some View {
        VStack(spacing: 0) {
            let shown: [DayReportCompany] = DayReportWords.shownCompanies(r.companies, profit: { (c: DayReportCompany) -> Double in DayReportWords.homeProfit(c, report: r) })
            ForEach(shown) { (c: DayReportCompany) in
                if c.id != shown.first?.id { MBHairline() }
                DayReportCompanyRow(company: c, report: r, currency: homeCurrency)
            }
            if r.companies.count > shown.count {
                MBHairline()
                Button("All \(r.companies.count) companies") { onWhole() }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                    .accessibilityIdentifier("day-report-companies-all")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day-report-reasons")
    }

    private var whole: some View {
        VStack(spacing: 0) {
            MBHairline()
            Button {
                MBHaptics.play(.tick)
                onWhole()
            } label: {
                HStack(spacing: MB.Space.m) {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("The whole day").mbText(.name, color: MB.ink)
                        Text(DayReportWords.wholeDayDetail(lines: r.resultLines.count, week: DayReportWeekLayout.shows(r.recentProfits)))
                            .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: MB.Space.s)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
                }
                .padding(.vertical, MB.Space.m)
                .frame(minHeight: MB.Space.row)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("day-report-whole")
        }
    }
}

struct DayReportWholeDay: View {
    let summary: DayReportSummary
    let homeCurrency: Currency
    var companyCurrency: (Int) -> Currency
    var onRival: ((String?) -> Void)? = nil
    var onBack: () -> Void = {}
    @State private var rows = DayReportOpenRows()

    private var r: DayReport { summary.report }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            top
            if let win = r.win { winRow(win) }
            if DayReportWeekLayout.shows(r.recentProfits) { DayReportWeek(profits: r.recentProfits, day: r.day, currency: homeCurrency) }
            if !r.lines.isEmpty { linesCard }
            if r.companies.count > DayReportWords.companiesShown { allCompanies }
            if !r.yours.isEmpty { yoursCard }
            if !summary.news.isEmpty { newsCard }
            if hasReasons { reasons }
            if !r.rivals.isEmpty { rivalsCard }
            DayReportNext(promise: r.nextDay)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day-report-whole-page")
    }

    private var top: some View {
        ZStack {
            VStack(spacing: 0) {
                Text("The whole day").mbText(.screenTitle).accessibilityAddTraits(.isHeader)
                Text(r.weekdayDate).mbText(.caption, color: MB.inkSoft)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, MB.Space.touch)
            HStack {
                Button {
                    MBHaptics.play(.tick)
                    onBack()
                } label: {
                    MBIconView(.back, size: MB.Icon.m, color: MB.ink)
                        .frame(width: MB.Space.touch, height: MB.Space.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBScalePressStyle(scale: 0.94))
                .accessibilityLabel("Back")
                .accessibilityIdentifier("day-report-back")
                Spacer()
            }
        }
    }

    private var allCompanies: some View {
        VStack(spacing: 0) {
            ForEach(r.companies) { (c: DayReportCompany) in
                if c.id != r.companies.first?.id { MBHairline() }
                DayReportCompanyRow(company: c, report: r, currency: homeCurrency)
            }
        }
        .mbCard(lift: .flat)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day-report-all-companies")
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
                    MBIconView(.chevron, size: 14, color: MB.inkFaint).rotationEffect(.degrees(DayReportWords.chevronTurn(open: isOpen)))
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

    private var hasReasons: Bool { !r.missed.isEmpty || !r.good.isEmpty || !r.bad.isEmpty }

    private var reasons: some View {
        VStack(spacing: 0) {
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
        .accessibilityIdentifier("day-report-missed")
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

    private var linesCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(DayReportEntry.entries(r.resultLines).enumerated()), id: \.element.id) { (n: Int, entry: DayReportEntry) in
                lineRow(entry.line)
                    .mbStagger(n)
                MBHairline()
            }
            HStack(spacing: MB.Space.s) {
                Text(DayReportWords.total).mbText(.name, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                MBMoney(amount: r.profit, currency: homeCurrency, role: .rowFigure, kind: .change)
            }
            .frame(minHeight: MB.Space.row)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("day-report-result")
            if r.lines.contains(where: { !$0.countsInResult }) { setAside }
            MBHairline()
            HStack(spacing: MB.Space.s) {
                Text("In the bank now").mbText(.name, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                MBMoney(amount: r.cashEnd, currency: homeCurrency, role: .rowFigure, kind: .amount)
            }
            .frame(minHeight: MB.Space.row)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("day-report-bank")
            if r.cashMoves.isEmpty {
                HStack(spacing: MB.Space.s) {
                    Text("Cash change").mbText(.caption, color: MB.inkSoft)
                    MBMoney(amount: r.cashChange, currency: homeCurrency, role: .smallFigure, kind: .change)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("day-report-cash-change")
            } else {
                cashRow
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private var setAside: some View {
        VStack(alignment: .leading, spacing: 0) {
            MBHairline()
            Text("Not in today\u{2019}s result").mbText(.overline, color: MB.inkSoft)
                .padding(.top, MB.Space.m)
                .accessibilityAddTraits(.isHeader)
            ForEach(r.lines.filter { !$0.countsInResult }, id: \.id) { (line: DayReportLine) in
                lineRow(line)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rowButton(_ id: String, label: String, amount: Double, kind: MBMoney.Kind) -> some View {
        let isOpen: Bool = rows.isOpen(id)
        return Button {
            MBHaptics.play(.tick)
            withAnimation(MBMotion.fade) { rows.toggle(id) }
        } label: {
            HStack(spacing: MB.Space.s) {
                MBIconView(DayReportWords.icon(id), size: MB.Icon.m, color: MB.inkSoft)
                Text(label).mbText(.name, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                MBMoney(amount: amount, currency: homeCurrency, role: .rowFigure, kind: kind)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint).rotationEffect(.degrees(DayReportWords.chevronTurn(open: isOpen)))
            }
            .frame(minHeight: MB.Space.row)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityValue(isOpen ? "Open" : "Closed")
        .accessibilityHint("Shows where it came from")
        .accessibilityIdentifier("day-report-line-\(id)")
    }

    private func lineRow(_ line: DayReportLine) -> some View {
        VStack(spacing: 0) {
            rowButton(line.id, label: line.label, amount: line.amount, kind: line.countsInResult ? .change : .cost)
            if rows.isOpen(line.id) { detail(line) }
        }
    }

    private func detail(_ line: DayReportLine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            ForEach(line.businesses, id: \.id) { (business: DayReportBusinessLine) in
                businessBlock(business, signed: line.id == "settled",
                              figured: DayReportWords.showsBusinessFigure(line, companies: r.companies.count))
            }
            if let note = line.note { Text(note).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, MB.Space.m)
        .transition(.opacity)
        .accessibilityIdentifier("day-report-detail-\(line.id)")
    }

    private func businessBlock(_ business: DayReportBusinessLine, signed: Bool, figured: Bool) -> some View {
        let cur: Currency = companyCurrency(business.id)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.s) {
                Text(business.name).mbText(figured ? .body : .caption, color: figured ? MB.ink : MB.inkSoft).lineLimit(2)
                Spacer(minLength: MB.Space.s)
                if figured { MBMoney(amount: abs(business.amount), currency: cur, role: .rowFigure, kind: .cost) }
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
    @State private var whole = false

    private var home: Currency { store.engine?.homeCurrency ?? MBSample.currency }

    private func currency(ofCompany id: Int) -> Currency {
        guard let e = store.engine, let c = e.state.company(id) else { return home }
        return e.currency(for: c)
    }

    private static let fade: CGFloat = MB.Space.xxl

    var body: some View {
        ZStack {
            Rectangle().fill(MBInk(MB.groundDeep)).ignoresSafeArea()
            ScrollView {
                Group {
                    if whole {
                        DayReportWholeDay(summary: summary, homeCurrency: home, companyCurrency: currency(ofCompany:),
                                          onRival: { (place: String?) in showRival(place) }, onBack: { turn(false) })
                    } else {
                        DayReportTable(summary: summary, homeCurrency: home, companyCurrency: currency(ofCompany:),
                                       onClose: { finish() }, onWhole: { turn(true) })
                    }
                }
                .transition(.opacity)
                .padding(.horizontal, MB.Space.page)
                .padding(.top, MB.Space.s)
                .padding(.bottom, Self.fade + MB.Space.s)
            }
            .id(whole)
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
            if !whole { DayReportNext(promise: summary.report.nextDay) }
            DoubleGrantLink()
            if !whole, let act = DayReportAct.of(summary.report) {
                if !act.title.isEmpty {
                    VStack(spacing: 0) {
                        Text(act.title).mbText(.name, color: MB.ink)
                        Text(act.detail).mbText(.caption, color: MB.inkSoft)
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                }
                Button(act.button) { follow(act.action) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier(act.id)
            } else {
                Button("Continue") { finish() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("report-continue")
            }
        }
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.m)
            .frame(maxWidth: .infinity)
            .background { Rectangle().fill(MBInk(MB.groundDeep)).ignoresSafeArea() }
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(MBInk(MB.groundDeep))
                    .mask(LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom))
                    .frame(height: Self.fade)
                    .offset(y: -Self.fade)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }

    private func turn(_ to: Bool) {
        withAnimation(MBMotion.fade) { whole = to }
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
            if let step { store.followReport(step) }
            after?()
        }
    }
}

struct DayReportWeekLayout: Equatable {
    enum Tone: Equatable { case gain, loss, neutral }

    struct Slot: Equatable, Identifiable {
        var id: Int
        var letter: String
        var value: Double?
        var tone: Tone
    }

    static let slotCount = 7
    static let fewestDays = 3
    static let barWidth: CGFloat = 22
    static let height: CGFloat = 40
    static let stub: CGFloat = 3
    static let letters: [String] = ["M", "T", "W", "T", "F", "S", "S"]

    var slots: [Slot]
    var above: CGFloat
    var below: CGFloat
    private var scale: CGFloat

    static func shows(_ profits: [Double]) -> Bool { profits.count >= fewestDays }

    static func tone(_ value: Double) -> Tone {
        if abs(value) < 0.5 { return .neutral }
        return value < 0 ? .loss : .gain
    }

    init(profits: [Double], day: Int) {
        let kept: [Double] = Array(profits.suffix(Self.slotCount))
        let missing: Int = Self.slotCount - kept.count
        slots = (0..<Self.slotCount).map { (i: Int) -> Slot in
            let weekday: Int = ((day - (Self.slotCount - 1 - i)) % 7 + 7) % 7
            let value: Double? = i < missing ? nil : kept[i - missing]
            return Slot(id: i, letter: Self.letters[weekday], value: value, tone: Self.tone(value ?? 0))
        }
        let gain: Double = max(0, kept.max() ?? 0)
        let loss: Double = max(0, -(kept.min() ?? 0))
        let span: Double = max(1, gain + loss)
        scale = Self.height / CGFloat(span)
        above = CGFloat(gain) * scale
        below = CGFloat(loss) * scale
        if above + below < 1 { above = Self.height }
    }

    func barHeight(_ slot: Slot) -> CGFloat {
        guard let value = slot.value else { return 0 }
        return max(Self.stub, CGFloat(abs(value)) * scale)
    }
}

struct DayReportWeek: View {
    let profits: [Double]
    let day: Int
    let currency: Currency

    var body: some View {
        let layout = DayReportWeekLayout(profits: profits, day: day)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(profits.count == GameEngine.recentDays ? "LAST SEVEN DAYS" : "LAST \(profits.count) DAYS").mbText(.overline, color: MB.inkSoft)
            VStack(spacing: 0) {
                HStack(alignment: .bottom, spacing: MB.Space.s) {
                    ForEach(layout.slots) { (slot: DayReportWeekLayout.Slot) in
                        bar(slot, layout, shown: slot.tone != .loss)
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: max(DayReportWeekLayout.stub, layout.above), alignment: .bottom)
                MBHairline()
                HStack(alignment: .top, spacing: MB.Space.s) {
                    ForEach(layout.slots) { (slot: DayReportWeekLayout.Slot) in
                        bar(slot, layout, shown: slot.tone == .loss)
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: layout.below, alignment: .top)
                HStack(spacing: MB.Space.s) {
                    ForEach(layout.slots) { (slot: DayReportWeekLayout.Slot) in
                        Text(slot.value.map { (v: Double) -> String in NumberStyle.home.number(v / max(currency.rate, 0.000001), signed: true) } ?? "")
                            .mbText(.micro, color: slot.id == DayReportWeekLayout.slotCount - 1 ? MB.ink : MB.inkFaint)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, MB.Space.xs)
                HStack(spacing: MB.Space.s) {
                    ForEach(layout.slots) { (slot: DayReportWeekLayout.Slot) in
                        Text(slot.letter).mbText(.micro, color: slot.id == DayReportWeekLayout.slotCount - 1 ? MB.ink : MB.inkFaint)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, MB.Space.xs)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Profit over the last \(profits.count) days: " + profits.map { currency.amount($0) }.joined(separator: ", "))
        .accessibilityIdentifier("day-report-week")
    }

    private func bar(_ slot: DayReportWeekLayout.Slot, _ layout: DayReportWeekLayout, shown: Bool) -> some View {
        RoundedRectangle(cornerRadius: MB.Radius.tick, style: .continuous)
            .fill(MBInk(colour(slot.tone)))
            .opacity(slot.id == DayReportWeekLayout.slotCount - 1 ? 1 : 0.45)
            .frame(width: DayReportWeekLayout.barWidth, height: shown ? layout.barHeight(slot) : 0)
    }

    private func colour(_ tone: DayReportWeekLayout.Tone) -> Color {
        switch tone {
        case .gain: return MB.gain
        case .loss: return MB.loss
        case .neutral: return MB.inkFaint
        }
    }
}
