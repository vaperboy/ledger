import SwiftUI
import Businesses
import Countries

enum CompanyPlaceWords {
    static func filled(_ p: StaffingPlan.Places) -> String { "\(p.filled) of \(p.total) \(p.total == 1 ? "place" : "places")" }

    static func open(_ p: StaffingPlan.Places) -> String {
        if p.open.isEmpty { return "every place is filled" }
        let roles: [String] = p.open.map { (r: StaffingPlan.OpenRole) -> String in r.count > 1 ? "\(r.count) \(r.name)" : r.name }
        return "open: " + roles.joined(separator: ", ")
    }
}

enum CompanyHourWords {
    static func clock(_ hour: Int) -> String { "\(hour):00" }

    static func title(_ daysAgo: Int) -> String {
        if daysAgo == 0 { return "Customers today" }
        if daysAgo == 1 { return "Customers yesterday" }
        return "Customers \(daysAgo) days ago"
    }

    static func count(_ served: Int, _ daysAgo: Int) -> String {
        if daysAgo == 0 { return "\(served) today" }
        if daysAgo == 1 { return "\(served) yesterday" }
        return "\(served), \(daysAgo) days ago"
    }

    static func line(_ h: CustomerHours) -> String {
        var parts: [String] = []
        if let busiest = h.busiestHour { parts.append("Busiest at \(clock(busiest)).") }
        let away: Int = h.turnedAway ?? 0
        if away > 0 {
            let who: String = away == 1 ? "1 customer was" : "\(away) customers were"
            parts.append(who + (h.theyWait ? " still waiting at closing." : " turned away."))
        } else if h.served == 0 && h.soldOut == 0 {
            parts.append("No one came.")
        } else if h.turnedAway == 0 && h.soldOut == 0 {
            parts.append("Everyone who came was served.")
        }
        if h.soldOut > 0 { parts.append(soldOut(h.soldOut) + ".") }
        return parts.joined(separator: " ")
    }

    static func soldOut(_ count: Int) -> String { Figures.counted(count, "customer", "customers") + " found it sold out" }

    static func staffDigits(_ count: Int, hour: Int, from: Int, columns: Int, limit: Int) -> String {
        columns <= limit || (hour - from) % 3 == 0 ? "\(count)" : ""
    }

    static func row(_ hour: Int, customers: Int, staff: Int?) -> String {
        let words: String = clock(hour) + ": " + Figures.counted(customers, "customer", "customers")
        return staff.map { words + ", \($0) staff" } ?? words
    }

    static func average(_ days: Int) -> String { days == 1 ? "1 day average" : "\(days) day average" }
}

struct CompanyHoursCard: View {
    var hours: CustomerHours
    @Environment(\.mbAccent) private var accent
    @Environment(\.mbPalette) private var palette
    @Environment(\.dynamicTypeSize) private var type

    private static let barHeight: CGFloat = 112
    private static let staffColumns: Int = 14

    private var open: [Int] { Array(hours.openFrom..<max(hours.openFrom + 1, hours.openTo)) }
    private var peak: Double {
        let day: Double = Double(hours.lastDay.max() ?? 0)
        return max(day, hours.average.max() ?? 0, 1)
    }

    private var spoken: String {
        let head: String = CompanyHourWords.title(hours.daysAgo) + ": \(hours.served). "
        let staff: String = hours.staffTotal > 0 ? " Most staff on shift at once: \(hours.staffByHour.max() ?? 0)." : ""
        return head + CompanyHourWords.line(hours) + staff
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            header
            if type.isAccessibilitySize {
                list
            } else {
                chart
                legend
            }
            Text(CompanyHourWords.line(hours)).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
        }
        .padding(MB.Space.l)
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(palette.surface))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier("company-customer-hours")
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Customers by hour").mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: MB.Space.s)
            Text(CompanyHourWords.count(hours.served, hours.daysAgo)).mbText(.body, color: MB.inkSoft).monospacedDigit()
        }
    }

    private var chart: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(open, id: \.self) { (h: Int) in column(h) }
        }
    }

    private func column(_ h: Int) -> some View {
        let value: Int = hours.lastDay[h]
        let mean: Double = hours.average[h]
        let top: Int = hours.lastDay.max() ?? 0
        let busy: Bool = top > 0 && Double(value) >= 0.85 * Double(top)
        return VStack(spacing: MB.Space.xxs) {
            ZStack(alignment: .bottom) {
                Color.clear.frame(height: Self.barHeight)
                RoundedRectangle(cornerRadius: MB.Radius.tick, style: .continuous)
                    .fill(busy && (hours.turnedAway ?? 0) > 0 ? MB.loss : accent.color.opacity(busy ? 1 : 0.5))
                    .frame(height: max(2, Self.barHeight * CGFloat(Double(value) / peak)))
                    .padding(.horizontal, MB.Space.xxs / 2)
                Rectangle()
                    .fill(MB.ink)
                    .frame(height: 2)
                    .padding(.vertical, MB.Space.xxs / 2)
                    .background(palette.surface)
                    .offset(y: MB.Space.xxs / 2 - Self.barHeight * CGFloat(mean / peak))
            }
            Text(label(h)).mbText(.micro, color: MB.inkSoft).lineLimit(1).fixedSize().frame(maxWidth: .infinity)
            if hours.staffTotal > 0 {
                Text(CompanyHourWords.staffDigits(hours.staffByHour[h], hour: h, from: hours.openFrom, columns: open.count, limit: Self.staffColumns))
                    .mbText(.caption, color: MB.ink).lineLimit(1).fixedSize()
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func label(_ h: Int) -> String {
        let step: Int = open.count > Self.staffColumns ? 6 : 3
        return (h - hours.openFrom) % step == 0 ? "\(h)" : ""
    }

    private var legend: some View {
        var words: String = "Line: " + CompanyHourWords.average(hours.daysAveraged) + "."
        if hours.staffTotal > 0 {
            words += " Bottom row: staff on shift."
        }
        return Text(words).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            ForEach(open, id: \.self) { (h: Int) in
                Text(CompanyHourWords.row(h, customers: hours.lastDay[h], staff: hours.staffTotal > 0 ? hours.staffByHour[h] : nil)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
