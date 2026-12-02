import SwiftUI
import Countries

struct MBMorningCard: View {
    let summary: MorningSummary
    var onNeeds: () -> Void = {}

    @Environment(GameStore.self) private var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @AccessibilityFocusState private var titleFocused: Bool

    private enum Tile { case cash, best, coming, needs }

    private var currency: Currency { store.engine?.homeCurrency ?? MBSample.currency }
    private var tiles: [Tile] { summary.isQuiet ? [.cash, .coming] : [.cash, .best, .coming, .needs] }

    var body: some View {
        VStack(spacing: MB.Space.m) {
            Capsule().fill(MB.hairStrong).frame(width: 36, height: 5)
            Text(summary.dateTitle)
                .mbText(.cardTitle, color: MB.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleFocused)
            grid
            if !summary.lines.isEmpty && !summary.isQuiet {
                MBHairline()
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    ForEach(Array(summary.lines.enumerated()), id: \.offset) { (i: Int, line: String) in
                        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                            Circle().fill(MB.brassHi).frame(width: 6, height: 6)
                            Text(line).mbText(.caption, color: MB.ink)
                        }
                        .mbStagger(i)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(MB.Space.l)
        .mbGlassCard()
        .onAppear { titleFocused = true }
    }

    @ViewBuilder private var grid: some View {
        if type >= .accessibility1 {
            VStack(spacing: MB.Space.s) {
                ForEach(0..<tiles.count, id: \.self) { (i: Int) in tile(tiles[i]) }
            }
        } else {
            VStack(spacing: MB.Space.s) {
                ForEach(0..<(tiles.count + 1) / 2, id: \.self) { (row: Int) in
                    HStack(spacing: MB.Space.s) {
                        ForEach(row * 2..<min(row * 2 + 2, tiles.count), id: \.self) { (i: Int) in tile(tiles[i]) }
                    }
                }
            }
        }
    }

    @ViewBuilder private func tile(_ t: Tile) -> some View {
        Group {
            switch t {
            case .cash: cashTile
            case .best: bestTile
            case .coming: comingTile
            case .needs: needsTile
            }
        }
        .padding(MB.Space.gutter)
        .frame(maxWidth: .infinity, minHeight: 84, maxHeight: type >= .accessibility1 ? nil : 84, alignment: .topLeading)
        .mbWell()
        .accessibilityElement(children: .combine)
    }

    private func label(_ text: String) -> some View {
        Text(text).mbText(.overline, color: MB.inkSoft)
    }

    private var cashTile: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            label("Cash today")
            MBRollingFigure(value: summary.net, currency: currency, role: .cardFigure, kind: .change,
                            start: reduceMotion ? .value(summary.net) : .zero)
            Text("In \(currency.display(summary.moneyIn)) \u{00B7} Out \(currency.display(summary.moneyOut))").mbText(.micro, color: MB.inkSoft).lineLimit(2)
        }
    }

    private var bestTile: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            label("Best company")
            if let b = summary.best {
                HStack(spacing: MB.Space.s) {
                    crest(b.crest)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(b.name).mbText(.name, color: MB.ink).lineLimit(1)
                        Text("\(b.sales) sales").mbText(.caption, color: MB.inkSoft)
                    }
                }
            } else {
                Text("No sales yet").mbText(.caption, color: MB.inkSoft)
            }
        }
    }

    private func crest(_ key: MBArtKey?) -> some View {
        ZStack {
            Circle().fill(MB.well)
            if let key {
                MBArt(key, contentMode: .fit)
            } else {
                MBIconView(.crest, size: 16, color: MB.brass)
            }
        }
        .frame(width: 28, height: 28)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(MB.hairStrong, lineWidth: 1))
    }

    private var comingTile: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            label("Coming up")
            Text(summary.comingLine).mbText(.name, color: MB.ink).lineLimit(2)
            Text(summary.comingWhen).mbText(.micro, color: MB.brass)
        }
    }

    private var needsTile: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            label("Needs you")
            Text("\(summary.needsCount)").mbText(.cardFigure, color: MB.ink).monospacedDigit()
            Text(summary.needsLine).mbText(.caption, color: MB.inkSoft)
            if summary.cashLow { Text("Cash is low").mbText(.caption, color: MB.caution) }
        }
        .contentShape(Rectangle())
        .onTapGesture { onNeeds() }
        .accessibilityAddTraits(.isButton)
    }
}
