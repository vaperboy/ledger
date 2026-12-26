import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct CustomerRatingCard: View {
    var review: ReviewSummary

    var body: some View {
        let total: Double = Double(max(1, review.count))
        let h: [Int] = review.histogram
        let happy: Double = Double(h.count > 4 ? h[3] + h[4] : 0) / total
        let neutral: Double = Double(h.count > 2 ? h[2] : 0) / total
        let unhappy: Double = Double(h.count > 1 ? h[0] + h[1] : 0) / total
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if review.count > 0 {
                StarRow(rating: review.enough ? review.rating : 0)
                RatioBar(parts: [(happy, MB.gain), (neutral, MB.inkFaint), (unhappy, MB.loss)], track: false, height: 8)
                    .padding(.top, MB.Space.s)
                HStack {
                    splitLabel("Happy", happy, MB.gain)
                    Spacer()
                    splitLabel("Neutral", neutral, MB.inkSoft)
                    Spacer()
                    splitLabel("Unhappy", unhappy, unhappy > 0.25 ? MB.loss : MB.inkSoft)
                }
                VStack(spacing: 0) {
                    ForEach(Array((0..<h.count).reversed()), id: \.self) { i in
                        HStack(spacing: MB.Space.m) {
                            Text("\(i + 1)").mbText(.caption, color: MB.inkSoft).frame(width: 14, alignment: .trailing)
                            RatioBar(parts: [(Double(h[i]) / total, i >= 3 ? MB.gain : (i == 2 ? MB.brass : MB.loss))], track: true, height: 6)
                            Text("\(h[i])").mbText(.caption, color: MB.inkSoft).frame(width: 32, alignment: .trailing)
                        }
                        .frame(minHeight: MB.Space.row / 2)
                    }
                }
                .padding(.top, MB.Space.s)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func splitLabel(_ title: String, _ share: Double, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(Figures.percent(share, decimals: 0)).mbText(.rowFigure, color: tint)
            Text(title).mbText(.caption, color: MB.inkSoft)
        }
    }
}

private struct StarRow: View {
    var rating: Double

    var body: some View {
        HStack(spacing: MB.Space.xxs) {
            ForEach(0..<5, id: \.self) { i in
                Star(fill: min(1, max(0, rating - Double(i))), index: i)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct Star: View {
    var fill: Double
    var index: Int
    @State private var lit = false
    @Environment(\.mbMotion) private var motion

    var body: some View {
        ZStack(alignment: .leading) {
            MBIconView(.star, size: MB.Icon.m, color: MB.hair)
            MBIconView(.star, size: MB.Icon.m, color: MB.brassHi)
                .mask(alignment: .leading) { Rectangle().frame(width: MB.Icon.m * fill) }
                .opacity(lit ? 1 : 0)
        }
        .frame(width: MB.Icon.m, height: MB.Icon.m)
        .onAppear {
            let delay: Double = motion.reduceMotion ? 0 : Double(index) * MBMotion.stagger
            withAnimation(MBMotion.enter.delay(delay)) { lit = true }
        }
    }
}

private struct RatioBar: View {
    var parts: [(Double, Color)]
    var track: Bool
    var height: CGFloat
    @State private var width: CGFloat = 0
    @State private var settled = false
    @Environment(\.mbMotion) private var motion

    var body: some View {
        let live: [(Double, Color)] = parts.filter { $0.0 > 0 }
        let total: Double = live.reduce(0) { $0 + $1.0 }
        let room: CGFloat = max(0, width - MB.Space.xxs * CGFloat(max(0, live.count - 1)) - 2 * CGFloat(live.count))
        Capsule()
            .fill(track ? MB.hair : Color.clear)
            .frame(minWidth: 0, maxWidth: .infinity)
            .frame(height: height)
            .overlay(alignment: .leading) {
                HStack(spacing: MB.Space.xxs) {
                    ForEach(Array(live.enumerated()), id: \.offset) { _, part in
                        Capsule().fill(part.1).frame(width: settled ? 2 + room * CGFloat(part.0 / max(1, total)) : 0)
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .mbGaugeSettle(settled ? 1.0 : 0.0)
        .onAppear { settled = true }
    }
}

struct WhoBuysCard: View {
    var mix: CustomersSummary.Mix
    var salesADay: Int
    @Environment(\.mbAccent) private var accent

    private static let ring: CGFloat = 120
    private static let thickness: CGFloat = 20

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(spoken)
            .accessibilityIdentifier("customers-who")
    }

    private var content: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.l) {
                donut
                legend
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: MB.Space.m) {
                donut
                legend
            }
        }
    }

    private var people: Double { min(1, max(0, mix.consumerShare)) }

    private var segments: [CustomersSummary.WhoBuysSegment] {
        CustomersSummary.whoBuysRing(kind: mix.kind, consumerShare: people, salesADay: salesADay)
    }

    private var lines: [String] {
        CustomersSummary.whoBuysLines(kind: mix.kind, consumerShare: people, salesADay: salesADay)
    }

    private var spoken: String {
        let words: String = "Who buys: " + lines.joined(separator: ", ") + "."
        return mix.kind == .consumers || salesADay <= 0 ? words : words + " " + Figures.counted(salesADay, "sale", "sales") + " a day."
    }

    private func tint(_ id: String) -> Color { id == "People" ? accent.color : MB.brassHi }

    private var everyoneWalksIn: Bool { mix.kind == .consumers && salesADay > 0 }

    private var donut: some View {
        ZStack {
            if segments.isEmpty {
                Circle().stroke(everyoneWalksIn ? accent.color : MB.inkFaint.opacity(0.35), lineWidth: Self.thickness)
            }
            ForEach(Array(segments.enumerated()), id: \.element.id) { (i: Int, p: CustomersSummary.WhoBuysSegment) in
                let start: Double = segments.prefix(i).reduce(0) { $0 + $1.share }
                Circle().trim(from: start, to: max(start, start + p.share - 0.008)).stroke(tint(p.id), lineWidth: Self.thickness).rotationEffect(.degrees(-90))
            }
            if salesADay > 0 {
                VStack(spacing: 0) {
                    Text("\(salesADay)").mbText(.cardFigure).monospacedDigit()
                    Text("sales a day").mbText(.micro, color: MB.inkSoft)
                }
            }
        }
        .padding(Self.thickness / 2)
        .frame(width: Self.ring, height: Self.ring)
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if segments.isEmpty {
                ForEach(lines, id: \.self) { (line: String) in
                    Text(line).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                ForEach(segments.filter { mix.kind != .businesses || $0.id == "Businesses" }) { (p: CustomersSummary.WhoBuysSegment) in
                    key(p.id, p.share, tint(p.id))
                }
            }
        }
    }

    private func key(_ title: String, _ share: Double, _ tint: Color) -> some View {
        HStack(spacing: MB.Space.s) {
            Circle().fill(tint).frame(width: 10, height: 10)
            Text(title + " " + Figures.percent(share, decimals: 0)).mbText(.body, color: MB.ink)
        }
    }
}

struct WhyTheyLeftSection: View {
    var leaving: CustomersSummary.Leaving
    var lost: LostCustomers

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .firstTextBaseline) {
                Text(leaving.total == 0 ? "Why some left" : "Why some left " + (leaving.today ? "today" : "in the last 7 days")).mbText(.name)
                Spacer(minLength: MB.Space.s)
                if leaving.total > 0 {
                    Text(Figures.counted(leaving.total, "person", "people")).mbText(.caption, color: MB.inkSoft)
                }
            }
            if leaving.total == 0 {
                Text("Nobody was turned away.").mbText(.body, color: MB.inkSoft)
            } else {
                ForEach(leaving.causes) { (c: LostCause) in bar(c.kind.title, c.count, note: note(c.kind)) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("customers-lost")
    }

    private func note(_ kind: LostCause.Kind) -> String? {
        if leaving.today {
            if kind == .queue { return lost.queueLastWeek > 0 ? "\(lost.queueLastWeek) in the last 7 days" : nil }
            return lost.soldOutLastWeek > 0 ? "\(lost.soldOutLastWeek) in the last 7 days" : nil
        }
        if kind == .queue || kind == .staff { return lost.queueToday > 0 ? "\(lost.queueToday) today" : nil }
        guard kind == .soldOut else { return nil }
        if lost.soldOutToday > 0 { return "\(lost.soldOutToday) today" }
        return lost.soldOutDays > 0 ? "on " + Figures.counted(lost.soldOutDays, "day", "days") : nil
    }

    @ViewBuilder private func bar(_ title: String, _ count: Int, note: String?) -> some View {
        if count > 0 {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).mbText(.body, color: MB.ink)
                    if let note { Text(note).mbText(.caption, color: MB.inkSoft) }
                    Spacer(minLength: MB.Space.s)
                    Text("\(count)").mbText(.rowFigure, color: MB.ink)
                }
                RatioBar(parts: [(Double(count) / Double(max(1, leaving.total)), MB.loss)], track: true, height: 8)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

struct CustomerSalesCard: View {
    var mix: CustomersSummary.Mix
    var currency: Currency

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Sales by customer").mbText(.cardTitle, color: MB.ink)
            if mix.kind != .businesses { lane("Consumers", "Simulated shoppers", mix.consumers) }
            if mix.kind != .consumers { lane("Businesses", "Real companies", mix.businesses) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("customer-sales")
    }

    private func lane(_ title: String, _ caption: String, _ weeks: [Double]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbText(.rowFigure, color: MB.ink)
                    Text(caption).mbText(.caption, color: MB.inkSoft)
                }
                Spacer()
                Text(weeks.last.map { currency.compact($0) + " in the last 7 days" } ?? "No sales yet").mbText(.caption, color: MB.inkSoft)
            }
            if weeks.count >= 2 { MBSparkline(points: weeks, spoken: title + " sales by week").frame(height: 40) }
        }
        .accessibilityElement(children: .combine)
    }
}
