import SwiftUI
import Countries
import Businesses

enum StoreForecastWords {
    static func title(_ y: StoreForecast.Year) -> String {
        switch y {
        case .bad: return "Bad year"
        case .normal: return "Normal"
        case .good: return "Good year"
        }
    }

    static func spread(_ month: Int, low: String, high: String) -> String { "After \(month == 1 ? "1 month" : "\(month) months") it could be as bad as \(low) or as good as \(high)." }

    static func moneyBack(_ month: Int?) -> String {
        guard let month else { return "You do not have your money back within \(StoreForecast.months) months." }
        return "You have your money back after \(month == 1 ? "1 month" : "\(month) months")."
    }

    static func after(_ month: Int) -> String { "after \(month == 1 ? "1 month" : "\(month) months") if team, menu, prices and ads stay as they are. An estimate." }

    static func readiness(machines: Bool, team: Bool, knownAfter weeks: Int) -> String {
        let first: String
        switch (machines, team) {
        case (true, true): first = "The machines and the team are ready before the building is."
        case (true, false): first = "It sells nothing until it has a team."
        case (false, true): first = "It sells nothing until it has machines."
        case (false, false): first = "It sells nothing until it has machines and a team."
        }
        return first + " It takes \(weeks) weeks before everyone nearby knows it."
    }
}

struct StoreWorkStrip: View {
    var weeks: Int

    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    private var strong: Color { palette.ink(MB.brass, accent) }

    var body: some View {
        HStack(spacing: MB.Space.xxs) {
            piece("\(weeks) wk building work", strong).layoutPriority(1)
            piece("Open", MB.gain).frame(maxWidth: MB.Space.xxl * 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Building work for \(weeks) weeks, then open")
        .accessibilityIdentifier("store-timeline")
    }

    private func piece(_ title: String, _ color: Color) -> some View {
        Text(title)
            .mbText(.caption, color: MB.cardFill)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, MB.Space.xs)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous).fill(color))
    }
}

struct StoreForecastPanel: View {
    var forecast: StoreForecast
    var cur: Currency
    @Binding var month: Double
    @Binding var year: StoreForecast.Year

    private func signed(_ value: Double) -> String { (value < 0 ? "\u{2212}" : "") + cur.compact(abs(value)) }

    var body: some View {
        let at: Int = Int(month.rounded())
        let money: Double = forecast.balance(year, month: at)
        VStack(alignment: .leading, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(signed(money)).mbText(.dashFigure).lineLimit(1).minimumScaleFactor(0.5)
                Text(StoreForecastWords.after(at)).mbText(.caption, color: MB.inkSoft)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("store-forecast")
            StoreForecastChart(forecast: forecast, year: year, month: at)
            MBSlider(value: $month, range: 1...Double(StoreForecast.months), step: 1, label: "Months ahead")
                .accessibilityIdentifier("store-forecast-months")
            MBSegmented(selection: $year, items: StoreForecast.Year.allCases, title: { (y: StoreForecast.Year) -> String in StoreForecastWords.title(y) }, style: .range, label: "Kind of year",
                        identifier: { (y: StoreForecast.Year) -> String in "store-year-\(y.rawValue)" })
            Text(StoreForecastWords.spread(at, low: signed(forecast.balance(.bad, month: at)), high: signed(forecast.balance(.good, month: at))))
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("store-forecast-spread")
            Text(StoreForecastWords.moneyBack(forecast.monthsToMoneyBack(year))).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct StoreForecastChart: View {
    var forecast: StoreForecast
    var year: StoreForecast.Year
    var month: Int

    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    private var strong: Color { palette.ink(MB.brass, accent) }

    var body: some View {
        let all: [Double] = forecast.money.values.flatMap { (l: [Double]) -> [Double] in l } + [0]
        let low: Double = all.min() ?? 0
        let span: Double = max((all.max() ?? 0) - low, 1)
        let bold: Color = strong
        return Canvas { (ctx: inout GraphicsContext, size: CGSize) in
            let inset: CGFloat = 8
            let width: CGFloat = size.width - inset * 2
            let height: CGFloat = size.height - inset * 2
            let spot: (Int, Double) -> CGPoint = { (m: Int, v: Double) -> CGPoint in
                CGPoint(x: inset + width * CGFloat(m) / CGFloat(StoreForecast.months), y: inset + height * (1 - CGFloat((v - low) / span)))
            }
            let zero: CGFloat = spot(0, 0).y
            var base = Path()
            base.move(to: CGPoint(x: inset, y: zero))
            base.addLine(to: CGPoint(x: size.width - inset, y: zero))
            ctx.stroke(base, with: .color(MB.hairStrong), lineWidth: 1)
            let label = ctx.resolve(Text("Money back").font(MBFont.font(.micro, .large)).foregroundColor(MB.ink))
            ctx.draw(label, at: CGPoint(x: inset, y: zero < 18 ? zero + 4 : zero - 4), anchor: zero < 18 ? .topLeading : .bottomLeading)
            for y in StoreForecast.Year.allCases.filter({ (y: StoreForecast.Year) -> Bool in y != year }) + [year] {
                let on: Bool = y == year
                var path = Path()
                for (m, v) in (forecast.money[y] ?? []).enumerated() {
                    if m == 0 { path.move(to: spot(m, v)) } else { path.addLine(to: spot(m, v)) }
                }
                ctx.stroke(path, with: .color(on ? bold : bold.opacity(0.35)), style: StrokeStyle(lineWidth: on ? 4 : 2, lineCap: .round, lineJoin: .round))
            }
            let p: CGPoint = spot(month, forecast.balance(year, month: month))
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14)), with: .color(bold))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 200)
        .accessibilityHidden(true)
    }
}
