import SwiftUI
import GameCore
import Countries
import Simulation

enum PriceWords {
    static func day(_ stamp: Int) -> String {
        let d = GameCalendar.date(week: stamp / 7, dayOffset: stamp % 7)
        return "\(d.day) \(GameCalendar.monthNames[d.month]) \(d.year)"
    }

    static func date(_ bar: PriceBar, daily: Bool) -> String { day(daily ? bar.stamp : bar.stamp * 7) }

    static func axis(_ bars: [PriceBar], daily: Bool) -> [String] {
        guard let first = bars.first, let last = bars.last, bars.count >= 2 else { return [] }
        let word: (PriceBar) -> String = { (b: PriceBar) -> String in
            let stamp: Int = daily ? b.stamp : b.stamp * 7
            let d = GameCalendar.date(week: stamp / 7, dayOffset: stamp % 7)
            return daily ? "\(d.day) \(GameCalendar.monthNames[d.month])" : "\(GameCalendar.monthNames[d.month]) \(d.year)"
        }
        let ends: (String, String) = (word(first), word(last))
        return ends.0 == ends.1 ? [ends.1] : [ends.0, ends.1]
    }

    static func spoken(_ bar: PriceBar, daily: Bool, money: (Double) -> String) -> String {
        let when: String = daily ? date(bar, daily: true) : "Week of " + date(bar, daily: false)
        return "\(when), open \(money(bar.open)), high \(money(bar.high)), low \(money(bar.low)), close \(money(bar.close))"
    }

    static func sinceNote(_ series: PriceSeries, range: MarketRange) -> String? {
        guard let since = series.since else { return "The chart starts after the next day." }
        let shown: Int = range.bars(series).count
        if shown >= range.count { return nil }
        if shown == 0 { return "No full day yet. History since \(day(since))." }
        return "History since \(day(since))."
    }
}

struct PriceChart: View {
    var series: PriceSeries
    var currency: Currency
    var title: String
    var reference: Double? = nil
    var referenceLabel: String = ""
    @Binding var range: MarketRange
    var selection: Binding<Int?>? = nil

    var body: some View {
        let bars: [PriceBar] = range.bars(series)
        let daily: Bool = range.daily
        let cur: Currency = currency
        VStack(spacing: MB.Space.s) {
            if !bars.isEmpty {
                MarketCandles(bars: bars, labels: PriceWords.axis(bars, daily: daily),
                              pointTexts: bars.map { (b: PriceBar) -> String in
                                  PriceWords.spoken(b, daily: daily, money: { (v: Double) -> String in MBMoneyFormat.price(v, cur).text })
                              },
                              reference: reference, referenceLabel: referenceLabel, title: title, selection: selection)
                    .id(range)
            }
            if let note = PriceWords.sinceNote(series, range: range) {
                Text(note).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("chart-since")
            }
            MarketRangeBar(selection: $range)
                .onChange(of: range) { _, _ in selection?.wrappedValue = nil }
        }
    }
}
