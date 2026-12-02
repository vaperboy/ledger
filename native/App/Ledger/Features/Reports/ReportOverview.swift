import SwiftUI
import Countries
import Simulation

struct ReportLineKey: Hashable, Identifiable {
    var id: String
    var title: String
    var glyph: String
    var isCost: Bool
    var strong = false

    func value(_ p: ReportPnL) -> Double {
        switch id {
        case "revenue": return p.revenue
        case "costs": return p.costs
        case "pbt": return p.profitBeforeTax
        case "tax": return p.tax
        case "net": return p.netProfit
        default: return p.costLines.first(where: { $0.id == id })?.amount ?? 0
        }
    }

    static let revenue = ReportLineKey(id: "revenue", title: "Revenue", glyph: MBGlyph.ovCoin, isCost: false, strong: true)
    static let costs = ReportLineKey(id: "costs", title: "Total costs", glyph: MBGlyph.stats, isCost: true, strong: true)
    static let beforeTax = ReportLineKey(id: "pbt", title: "Profit before tax", glyph: MBGlyph.market, isCost: false)
    static let tax = ReportLineKey(id: "tax", title: "Corporate tax", glyph: MBGlyph.bank, isCost: true)
    static let net = ReportLineKey(id: "net", title: "Profit after tax", glyph: MBGlyph.invest, isCost: false, strong: true)

    static func cost(_ line: ReportPnL.Line) -> ReportLineKey {
        let glyph: String
        switch line.id {
        case "wages": glyph = MBGlyph.person
        case "rent": glyph = MBGlyph.home
        case "mkt": glyph = MBGlyph.news
        case "ins": glyph = MBGlyph.ovShield
        case "dep": glyph = MBGlyph.ovCalendar
        case "int": glyph = MBGlyph.bank
        case "fine": glyph = MBGlyph.warning
        default: glyph = MBGlyph.reports
        }
        return ReportLineKey(id: line.id, title: line.label, glyph: glyph, isCost: true)
    }
}

struct ReportChangeText {
    var text: String
    var tint: Color

    init(now: Double, before: Double?, isCost: Bool, format: ReportFormat) {
        guard let before else { text = ""; tint = MB.inkFaint; return }
        let d = now - before
        if abs(d) < 0.5 { text = "no change"; tint = MB.inkFaint; return }
        let size = ReportMath.share(now, before).map { format.percent($0) } ?? format.signed(d)
        text = (d > 0 ? "up " : "down ") + size
        tint = MB.change(isCost ? -d : d)
    }
}

enum ReportChartMetric: String, CaseIterable, Hashable { case profit = "Profit", worth = "Net worth" }

struct ReportDivider: View {
    var body: some View {
        Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair)
    }
}

struct ReportCard<Content: View>: View {
    var title: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(title).mbText(.cardTitle, color: MB.ink).padding(.bottom, MB.Space.s)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}

struct ReportLineDetail: View {
    @Environment(GameStore.self) var store
    var report: PeriodReport
    var history: [PeriodReport]
    var key: ReportLineKey
    var currency: Currency

    private struct Entry: Identifiable { var id: Int; var name: String; var now: Double; var before: Double? }

    private var format: ReportFormat {
        ReportFormat(short: { store.short($0) }, money: { store.money($0) })
    }

    private func entries() -> [Entry] {
        report.companies.compactMap { c in
            let now = key.value(c.pnl)
            let before = report.previous?.companies.first(where: { $0.id == c.id }).map { key.value($0.pnl) }
            return abs(now) < 0.5 && abs(before ?? 0) < 0.5 ? nil : Entry(id: c.id, name: c.name, now: now, before: before)
        }
    }

    var body: some View {
        let now = key.value(report.group.pnl)
        let before = report.previous.map { key.value($0.pnl) }
        let past = Array(history.filter { $0.id <= report.id }.suffix(12))
        let rows = entries()
        MBScroll {
            MBHeroFigure(label: key.title, amount: now, currency: currency,
                         delta: before.map { now - $0 }, deltaCaption: before == nil ? "" : "on last " + report.kind.noun)
                .mbCard()
                .mbStagger(0)
            if before == nil {
                Text("Nothing earlier to compare with.").mbText(.caption, color: MB.inkFaint)
            }
            if past.count >= 2 {
                ReportCard(title: "Last \(report.kind.noun)s") {
                    MBBarSlots(values: past.map { Optional(key.value($0.group.pnl)) },
                               labels: past.map { ReportsSummary.shortTitle($0) },
                               currentIndex: past.firstIndex(where: { $0.id == report.id }) ?? past.count - 1,
                               spoken: key.title + " over the last \(past.count) " + report.kind.noun + "s. " + report.title + ": " + store.short(now))
                }
                .mbStagger(1)
            }
            if !rows.isEmpty {
                ReportCard(title: "By company") {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, e in
                        if i > 0 { ReportDivider() }
                        let change = ReportChangeText(now: e.now, before: e.before, isCost: key.isCost, format: format)
                        MBRow(title: e.name) {
                            VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                                MBMoney(amount: e.now, currency: currency, role: .rowFigure)
                                if !change.text.isEmpty { Text(change.text).mbText(.caption, color: change.tint) }
                            }
                        }
                        .mbStagger(min(i, 12))
                    }
                }
            }
        }
        .mbScreen(title: key.title, subtitle: report.title)
    }
}
