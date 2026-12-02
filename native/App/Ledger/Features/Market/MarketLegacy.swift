import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum MarketFormat {
    static func percent(_ share: Double, decimals: Int = 1) -> String {
        let v: Double = share * 100
        let body: String = String(format: "%.\(decimals)f%%", abs(v))
        return (v >= 0 ? "+" : "\u{2212}") + body
    }

    static func money(_ v: Double, _ cur: Currency) -> String {
        (v >= 0 ? "+" : "\u{2212}") + cur.tidyShort(abs(v))
    }

    static func points(_ v: Double) -> String {
        (v >= 0 ? "+" : "\u{2212}") + String(format: "%.1f pts", abs(v))
    }
}

struct MarketBarRow: View {
    var glyph: String
    var title: String
    var subtitle: String
    var value: String
    var valueNote: String = ""
    var valueNoteTint: Color? = nil
    var fraction: Double? = nil
    var identifier: String = ""
    var action: () -> Void
    @Environment(\.outsidePalette) private var P

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            HStack(spacing: Theme.Space.m) {
                LedgerGlyph(glyph: glyph, size: Theme.Icon.large, tint: P.inkSoft)
                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                    Text(title.tidyText).textStyle(.headline).lineLimit(1)
                    Text(subtitle.tidyText).textStyle(.caption).lineLimit(1)
                    if let f = fraction {
                        ProgressLine(fraction: f, tint: P.accent.opacity(0.7), height: 2).padding(.top, Theme.Space.xxs)
                    }
                }
                Spacer(minLength: Theme.Space.s)
                VStack(alignment: .trailing, spacing: Theme.Space.xxs) {
                    Text(value.tidyText).textStyle(.headline, numeric: true).lineLimit(1).minimumScaleFactor(0.7)
                    if !valueNote.isEmpty {
                        Text(valueNote.tidyText).textStyle(.caption, tint: valueNoteTint ?? P.inkFaint, numeric: true).lineLimit(1)
                    }
                }
                LedgerGlyph(glyph: Glyph.chevron, size: Theme.Icon.small, tint: P.inkFaint)
            }
            .padding(.vertical, Theme.Space.m)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(AcctPressStyle())
        .modifier(OptionalIdentifier(identifier: identifier))
    }
}
