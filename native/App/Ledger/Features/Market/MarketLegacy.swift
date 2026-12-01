import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

// Old Market pieces kept only for screens not yet rebuilt (Rankings).

struct MarketHero: View {
    var label: String
    var value: String
    var context: String = ""
    var contextTint: Color? = nil
    var series: [Double] = []
    var seriesTint: Color? = nil
    var identifier: String = ""
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 40
    @Environment(\.outsidePalette) private var P

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(label.tidyText).textStyle(.label, tint: P.inkFaint)
            Text(value.tidyText)
                .font(.system(size: size, weight: .medium, design: .serif)).monospacedDigit()
                .foregroundStyle(P.ink)
                .lineLimit(2).minimumScaleFactor(0.8)
                .accessibilityIdentifier(identifier.isEmpty ? "market-hero" : identifier)
            if !context.isEmpty {
                Text(context.tidyText).textStyle(.body, tint: contextTint ?? P.inkSoft, numeric: true)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if series.count >= 2 {
                Sparkline(values: series, tint: seriesTint ?? P.accent, filled: true)
                    .frame(height: 48)
                    .padding(.top, Theme.Space.s)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct MarketLabel: View {
    var title: String
    var note: String = ""
    @Environment(\.outsidePalette) private var P

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
            Text(title.tidyText).textStyle(.label, tint: P.inkFaint)
            Spacer(minLength: Theme.Space.s)
            if !note.isEmpty { Text(note.tidyText).textStyle(.caption, tint: P.inkFaint).lineLimit(1) }
        }
        .padding(.top, Theme.Space.l)
    }
}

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

struct MarketSignalTile: View {
    var signal: MarketUI.Signal
    var action: () -> Void
    @Environment(\.outsidePalette) private var P

    var body: some View {
        let tint: Color = signal.tone == "bad" ? P.loss : (signal.tone == "gold" ? P.accent : P.inkSoft)
        let opens: Bool = signal.target != MarketUI.Signal.Target.nothing
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            HStack(alignment: .top, spacing: Theme.Space.m) {
                LedgerGlyph(glyph: signal.glyph, size: Theme.Icon.medium, tint: tint)
                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                    Text(signal.title.tidyText).textStyle(.headline).fixedSize(horizontal: false, vertical: true)
                    Text(signal.detail.tidyText).textStyle(.caption).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if opens { LedgerGlyph(glyph: Glyph.chevron, size: Theme.Icon.small, tint: P.inkFaint) }
            }
            .padding(Theme.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous).fill(P.surfaceRaised))
            .elevation(.raised)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(PressableStyle())
        .disabled(!opens)
        .accessibilityIdentifier("market-signal-\(signal.id)")
    }
}
