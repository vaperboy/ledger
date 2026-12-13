import SwiftUI
import Countries
import Simulation

struct AnnualReportBook: View {
    let summary: AnnualReportSummary
    var currency: Currency

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            cover
            profit
            figures
            if summary.companies.count >= 2 { companies }
            if !summary.quarters.isEmpty { quarters }
            letter
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var cover: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Annual report").mbText(.overline, color: MB.brassHi)
            Text(String(summary.year)).mbText(.displayFigure, color: MB.inkBright)
            Text(summary.company).mbText(.screenTitle, color: MB.inkBright).lineLimit(2)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .aspectRatio(0.72, contentMode: .fit)
        .background {
            if MBEventCatalog.paintingExists("moment.yearend") {
                MBArt(.painting("moment.yearend"))
                    .opacity(0.3)
                    .clipped()
            }
        }
        .mbFeatureCard()
        .accessibilityElement(children: .combine)
    }

    private var profit: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(summary.profit < 0 ? "Loss after tax" : "Profit after tax").mbText(.cardTitle, color: MB.ink)
            MBMoney(amount: summary.profit, currency: currency, role: .heroFigure, kind: .change, countsUp: true)
            if let before = summary.profitBefore {
                HStack(spacing: MB.Space.s) {
                    MBMoney(amount: summary.profit - before, currency: currency, role: .caption, kind: .change, countsUp: true)
                    Text("on the year before").mbText(.caption, color: MB.inkSoft)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
    }

    private var figures: some View {
        VStack(spacing: MB.Space.gutter) {
            ForEach(0..<(summary.figures.count + 1) / 2, id: \.self) { (row: Int) in
                HStack(spacing: MB.Space.gutter) {
                    ForEach(summary.figures[row * 2..<min(row * 2 + 2, summary.figures.count)]) { (f: AnnualFigure) in
                        tile(f)
                    }
                }
            }
        }
    }

    private func tile(_ f: AnnualFigure) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(f.label).mbText(.caption, color: MB.inkSoft)
            if f.isCount {
                Text(String(Int(f.value))).mbText(.cardFigure, color: MB.inkBright).monospacedDigit()
            } else {
                MBMoney(amount: f.value, currency: currency, role: .cardFigure, countsUp: true)
            }
            if let c = f.change, abs(c) >= 0.5 {
                MBMoney(amount: c, currency: currency, role: .caption, kind: .change, countsUp: true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .mbCard()
    }

    private var companies: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("The companies").mbText(.cardTitle, color: MB.ink).padding(.bottom, MB.Space.s)
            ForEach(Array(summary.companies.enumerated()), id: \.element.id) { (n: Int, c: AnnualCompany) in
                if n > 0 { MBHairline() }
                MBRow(title: c.name, subtitle: nil, trailing: {
                    MBMoney(amount: c.profit, currency: currency, role: .rowFigure, kind: .change, countsUp: true)
                })
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private var quarters: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Quarterly reviews").mbText(.cardTitle, color: MB.ink).padding(.bottom, MB.Space.s)
            ForEach(Array(summary.quarters.enumerated()), id: \.element.id) { (n: Int, q: AnnualQuarter) in
                if n > 0 { MBHairline() }
                MBRow(title: q.label, subtitle: nil, trailing: { grade(q.grade) })
            }
            if let g = summary.yearGrade {
                MBHairline()
                MBRow(title: "The year", subtitle: nil, trailing: { grade(g) })
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    @ViewBuilder private func grade(_ g: ReviewGrade?) -> some View {
        switch g {
        case .beat: MBStatusPill(text: "Beat", state: .ok)
        case .met: MBStatusPill(text: "Met", state: .live)
        case .missed: MBStatusPill(text: "Missed", state: .bad)
        case nil: MBStatusPill(text: "Not graded", state: .closed)
        }
    }

    private var letter: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("A letter from the owner").mbText(.cardTitle, color: MB.ink)
            Text("To my partners, lenders and staff,").mbText(.bodyStrong, color: MB.ink)
            ForEach(Array(summary.letter.enumerated()), id: \.offset) { (_: Int, p: String) in
                Text(p).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            }
            Text(summary.closing).mbText(.bodyStrong, color: MB.brass).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}
