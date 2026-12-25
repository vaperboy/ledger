import SwiftUI

struct TradeHead<Art: View>: View {
    var height: CGFloat = 250
    @ViewBuilder var art: Art
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background {
                LinearGradient(stops: [.init(color: palette.look.accent.opacity(0.28), location: 0),
                                       .init(color: palette.look.accent.opacity(0.14), location: 0.55),
                                       .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
            }
            .overlay { art }
            .clipped()
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.72), .init(color: .clear, location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .padding(.horizontal, -MB.Space.page)
            .padding(.top, -MB.Space.m)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct TradeSentence: View {
    var title: String
    var story: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if !story.isEmpty { Text(story).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TradeSheetRow<Trailing: View>: View {
    var icon: MBIcon
    var title: String
    var subtitle: String = ""
    @ViewBuilder var trailing: Trailing
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbAccent) private var accent

    var body: some View {
        VStack(spacing: 0) {
            MBHairline()
            let layout: AnyLayout = type.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s))
                : AnyLayout(HStackLayout(spacing: MB.Space.m))
            layout {
                HStack(spacing: MB.Space.m) {
                    MBIconView(icon, size: MB.Icon.m, color: accent.color).frame(width: MBRowMetrics.slot)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(title).mbText(.name, color: MB.ink)
                        if !subtitle.isEmpty { Text(subtitle).mbText(.caption, color: MB.inkSoft) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MB.Space.s)
                }
                .accessibilityElement(children: .combine)
                trailing
            }
            .padding(.vertical, MB.Space.m)
            .frame(minHeight: MB.Space.touch)
        }
    }
}

struct TradeMeter: View {
    var title: String
    var value: String
    var fraction: Double
    var tint: Color = MB.brass

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).mbText(.body, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text(value).mbText(.rowFigure, color: MB.inkBright).monospacedDigit().multilineTextAlignment(.trailing)
            }
            MBProgressBar(fraction: fraction, tint: tint, height: MB.Space.xs)
        }
        .accessibilityElement(children: .combine)
    }
}

struct FactBox: View {
    var items: [MBFigureItem]
    var boxed = true
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if boxed { row.mbCard() } else { row }
    }

    private var row: some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.m))
            : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.m))
        return layout {
            ForEach(items) { (it: MBFigureItem) in
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(it.value).mbText(.bigFigure, color: it.tint).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    Text(it.label).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TradeButtons<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: MB.Space.s))
            : AnyLayout(HStackLayout(spacing: MB.Space.m))
        layout { content }
            .frame(maxWidth: .infinity)
    }
}
