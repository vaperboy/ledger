import SwiftUI
import Countries

struct MBMorningCard: View {
    let summary: MorningSummary
    var onNeeds: () -> Void = {}
    var onContinue: () -> Void = {}

    @Environment(GameStore.self) private var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type

    private enum Tile { case cash, best, coming, needs }

    private var currency: Currency { store.engine?.homeCurrency ?? MBSample.currency }
    private var rows: [[Tile]] {
        let tiles: [Tile] = summary.isQuiet ? [.cash, .coming] : [.cash, .best, .coming, .needs]
        let perRow: Int = type >= .accessibility1 ? 1 : 2
        return stride(from: 0, to: tiles.count, by: perRow).map { (i: Int) -> [Tile] in Array(tiles[i..<min(i + perRow, tiles.count)]) }
    }

    var body: some View {
        VStack(spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                MBPortrait(manager: summary.mood, size: .m)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(summary.managerLine).mbText(.name, color: MB.ink).lineLimit(2)
                    Text("In \(currency.display(summary.moneyIn)) \u{00B7} Out \(currency.display(summary.moneyOut))")
                        .mbText(.caption, color: MB.inkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(spacing: MB.Space.s) {
                ForEach(0..<rows.count, id: \.self) { (r: Int) in
                    HStack(spacing: MB.Space.s) {
                        ForEach(0..<rows[r].count, id: \.self) { (c: Int) in tile(rows[r][c]) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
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
            Button("Continue", action: onContinue)
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("daily-continue")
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
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous).fill(MB.well))
        .overlay(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous).strokeBorder(MB.hairFaint, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private func label(_ text: String) -> some View {
        Text(text).mbText(.overline, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
    }

    private var cashTile: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            label("Cash")
            MBRollingFigure(value: summary.net, currency: currency, role: .rowFigure, kind: .change,
                            start: reduceMotion ? .value(summary.net) : .zero)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
    }

    private var bestTile: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            label("Best")
            if let b = summary.best {
                HStack(spacing: MB.Space.xs) {
                    crest(b.crest)
                    Text(b.name).mbText(.name, color: MB.ink).lineLimit(2)
                }
                Text("\(b.sales) sales").mbText(.caption, color: MB.inkSoft)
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
        .frame(width: 20, height: 20)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(MB.hairStrong, lineWidth: 1))
    }

    private var comingTile: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            label("Next")
            Text(summary.comingLine).mbText(.name, color: MB.ink).lineLimit(2)
            Text(summary.comingWhen).mbText(.caption, color: MB.brass)
        }
    }

    private var needsTile: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            label("Needs you")
            Text("\(summary.needsCount)").mbText(.rowFigure, color: MB.ink).monospacedDigit()
            Text(summary.cashLow ? "Cash is low" : summary.needsLine).mbText(.caption, color: summary.cashLow ? MB.caution : MB.inkSoft).lineLimit(2)
        }
        .contentShape(Rectangle())
        .onTapGesture { onNeeds() }
        .accessibilityAddTraits(.isButton)
    }
}
