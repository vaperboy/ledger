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

    private var topShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: MB.Radius.stage, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: MB.Radius.stage, style: .continuous)
    }

    var body: some View {
        VStack(spacing: MB.Space.m) {
            Capsule().fill(MB.hairStrong).frame(width: 36, height: 5)
            Text(summary.dateTitle)
                .mbText(.cardTitle, color: MB.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleFocused)
            row
            Text("In \(currency.display(summary.moneyIn)) \u{00B7} Out \(currency.display(summary.moneyOut))")
                .mbText(.caption, color: MB.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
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
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.s)
        .padding(.bottom, MB.Space.tabBarClearance)
        .frame(maxWidth: .infinity)
        .background {
            topShape.fill(LinearGradient(colors: [MB.cardTop, MB.cardBottom], startPoint: .top, endPoint: .bottom))
                .overlay { topShape.strokeBorder(MB.cardEdge, lineWidth: MB.Stroke.hair) }
                .ignoresSafeArea(edges: .bottom)
        }
        .onAppear { titleFocused = true }
    }

    @ViewBuilder private var row: some View {
        if type >= .accessibility1 {
            VStack(spacing: MB.Space.s) {
                ForEach(0..<tiles.count, id: \.self) { (i: Int) in tile(tiles[i]) }
            }
        } else {
            HStack(spacing: MB.Space.s) {
                ForEach(0..<tiles.count, id: \.self) { (i: Int) in tile(tiles[i]) }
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
        .padding(.horizontal, MB.Space.s)
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity, minHeight: 84, maxHeight: type >= .accessibility1 ? nil : 84, alignment: .topLeading)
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
                    Text(b.name).mbText(.micro, color: MB.ink).lineLimit(2)
                }
                Text("\(b.sales) sales").mbText(.micro, color: MB.inkSoft)
            } else {
                Text("No sales yet").mbText(.micro, color: MB.inkSoft)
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
            Text(summary.comingLine).mbText(.micro, color: MB.ink).lineLimit(2)
            Text(summary.comingWhen).mbText(.micro, color: MB.brass)
        }
    }

    private var needsTile: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            label("Needs you")
            Text("\(summary.needsCount)").mbText(.rowFigure, color: MB.ink).monospacedDigit()
            Text(summary.cashLow ? "Cash is low" : summary.needsLine).mbText(.micro, color: summary.cashLow ? MB.caution : MB.inkSoft).lineLimit(1)
        }
        .contentShape(Rectangle())
        .onTapGesture { onNeeds() }
        .accessibilityAddTraits(.isButton)
    }
}
