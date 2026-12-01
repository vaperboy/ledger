import SwiftUI
import GameCore
import Countries
import Events
import Simulation

struct ReportDigestSheet: View {
    @Environment(GameStore.self) var store
    var digest: ReportDigest

    var body: some View {
        WeekReportShell(digest: digest) { sections }
    }

    private var sections: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            header.mbStagger(0)
            figures.mbStagger(1)
            list("Major changes", digest.changes, tint: Theme.ivory).mbStagger(2)
            list("Risks", digest.risks, tint: Theme.caution).mbStagger(3)
            decisions.mbStagger(4)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(digest.kind.title + " report").capsLabel()
            Text(digest.range).popupText(.caption)
            Text(headline).popupText(.title)
        }
    }

    private var headline: String {
        let profit: Double = digest.netProfit
        var s: String = profit >= 0 ? "A profit of \(store.short(profit))" : "A loss of \(store.short(abs(profit)))"
        if digest.revenue > 0.5 { s += " on \(store.short(digest.revenue)) of sales" }
        s += "."
        if profit > 0 && digest.cashChange < 0 { s += " Cash still fell by \(store.short(abs(digest.cashChange))): see where the money went." }
        else if profit < 0 && digest.cashChange > 0 { s += " Cash rose anyway, so a loan or a sale is behind it." }
        else if abs(digest.netWorthChange) > 0.5 { s += " Net worth \(digest.netWorthChange > 0 ? "rose" : "fell") by \(store.short(abs(digest.netWorthChange)))." }
        return s
    }

    private var figures: some View {
        let profit: Double = digest.netProfit
        return Card(padding: 12, radius: Theme.Radius.hero) {
            VStack(spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    figure("Revenue", digest.revenue, Theme.ivory) { store.short($0) }
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Profit").popupText(.rowLabel)
                        ArrowAmount(gain: profit, format: { (v: Double) -> String in store.short(v) }, live: true, font: PopupVariant.standard.figureFont).lineLimit(2).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack(alignment: .top, spacing: 12) {
                    figure("Cash", digest.cashEnd, digest.cashEnd < 0 ? Theme.loss : Theme.ivory) { store.short($0) }
                    figure("Debt", digest.debt, digest.debt > 0.5 ? Theme.loss : Theme.ivory) { store.short($0) }
                }
                HStack(alignment: .top, spacing: 12) {
                    figure("Payroll", digest.payroll, Theme.ivory) { store.short($0) }
                    figure("Taxes paid", digest.taxes, Theme.ivory) { store.short($0) }
                }
                Rectangle().fill(Theme.divider).frame(height: 1)
                HStack {
                    Text("Net worth").popupText(.rowLabel)
                    Spacer()
                    MBRollingFigure(value: digest.netWorthEnd, format: { (v: Double) -> String in store.short(v) }, tint: Theme.ivory, start: .zero, duration: 0.7).font(PopupVariant.standard.valueFont)
                    ArrowAmount(gain: digest.netWorthChange, format: { (v: Double) -> String in store.short(v) }, live: true, font: PopupVariant.standard.valueFont)
                }
            }
        }
    }

    private func figure(_ label: String, _ value: Double, _ tint: Color, _ text: @escaping (Double) -> String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).popupText(.rowLabel)
            MBRollingFigure(value: value, format: text, tint: tint, start: .zero, duration: 0.7).font(PopupVariant.standard.figureFont).lineLimit(2).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func list(_ title: String, _ lines: [String], tint: Color) -> some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).capsLabel()
                ForEach(lines, id: \.self) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle().fill(tint).frame(width: 5, height: 5).offset(y: -2)
                        Text(line.tidyMoney).popupText(.body)
                    }
                }
            }
        }
    }

    private var decisions: some View {
        let answered: String = digest.decisionsAnswered == 1 ? "1 decision answered" : "\(digest.decisionsAnswered) decisions answered"
        let waiting: String = digest.decisionsOpen == 0 ? "none waiting" : "\(digest.decisionsOpen) waiting in the Inbox"
        return VStack(alignment: .leading, spacing: 4) {
            Text("Decisions").capsLabel()
            Text(answered + ", " + waiting).popupText(.body)
            if !digest.delegation.isEmpty { Text(digest.delegation).popupText(.caption) }
        }
    }
}
