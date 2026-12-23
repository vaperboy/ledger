import SwiftUI
import Countries
import Businesses

enum AtlasMetrics {
    static let headline: CGFloat = 34
    static let heading: CGFloat = 20
    static let tile: CGFloat = 46
    static let segment: CGFloat = 6
    static let segmentStep: Double = 0.08
}

struct AtlasTitle: View {
    var text: String
    var size: CGFloat
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Text(text)
            .font(MBFont.custom(size: size, weight: 800, figure: false, relativeTo: .largeTitle, type: type, family: palette.fonts.title))
            .foregroundStyle(MBInk(MB.ink))
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct AtlasTabs: View {
    @Binding var selection: AtlasTab
    var openClaims: Int
    @Namespace private var space
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.mbPalette) private var palette

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AtlasTab.allCases, id: \.self) { (t: AtlasTab) in button(t) }
        }
        .padding(MB.Space.xs)
        .background(Capsule().fill(palette.well))
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.bottom, MB.Space.s)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Insurance")
    }

    private func button(_ tab: AtlasTab) -> some View {
        let on: Bool = tab == selection
        let count: Int = tab == .claims ? openClaims : 0
        return Button {
            guard !on else { return }
            MBHaptics.play(.select)
            MBSound.play(.select)
            withAnimation(reduceMotion ? nil : MBMotion.pill) { selection = tab }
        } label: {
            HStack(spacing: MB.Space.xs) {
                Text(tab.rawValue)
                    .mbText(.buttonL, color: on ? MB.brass : MB.inkSoft)
                    .mbOneLine(shrinkTo: 0.7)
                if count > 0 { MBBadge(count: count) }
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .background {
                if on {
                    Capsule().fill(palette.surface)
                        .matchedGeometryEffect(id: "atlas-tab-mark", in: space)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle())
        .accessibilityLabel(tab.rawValue)
        .accessibilityValue(count > 0 ? "\(count) open" : "")
        .accessibilityIdentifier("atlas-tab-\(tab.rawValue)")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

struct AtlasRow: View {
    var icon: MBIcon
    var filled: Bool
    var title: String
    var detail: String
    var trailing: String
    var trailingNote: String?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    static func icon(_ product: String) -> MBIcon {
        switch product {
        case "prop": return .flame
        case "liab": return .person
        case "prof": return .signature
        case "cyber": return .lock
        case "bi": return .store
        case "key": return .team
        case "stock": return .truck
        default: return .shield
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            MBHairline()
            HStack(spacing: MB.Space.l) {
                tile
                if type.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        words
                        price
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    words.frame(maxWidth: .infinity, alignment: .leading)
                    price
                }
            }
            .padding(.vertical, MB.Space.l)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var tile: some View {
        let shape = RoundedRectangle(cornerRadius: palette.look.radii.control, style: .continuous)
        return MBIconView(icon, size: MB.Icon.l, color: filled ? MB.brassInk : MB.brass)
            .frame(width: AtlasMetrics.tile, height: AtlasMetrics.tile)
            .background(shape.fill(filled ? accent.color : palette.surface))
            .overlay { if !filled { shape.strokeBorder(palette.edge, lineWidth: MB.Stroke.rim) } }
            .accessibilityHidden(true)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(title).mbText(.cardTitle)
            Text(detail).mbText(.body, color: MB.inkSoft)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var price: some View {
        VStack(alignment: type.isAccessibilitySize ? .leading : .trailing, spacing: MB.Space.xxs) {
            Text(trailing).mbText(.name, color: trailing == "Add" ? MB.brass : MB.ink)
            if let trailingNote { Text(trailingNote).mbText(.micro, color: MB.inkSoft) }
        }
    }
}

struct AtlasClaimCard: View {
    var claim: InsuranceClaim
    var today: Int
    var currency: Currency

    private static let names: [String] = ["Reported", "Checked", "Approved", "Paid"]

    private var reached: Int { claim.stage(on: today).rawValue }

    private var expected: String {
        let days: Int = max(0, claim.due - today)
        if days == 0 { return "Payment expected today" }
        return "Payment expected in \(days) \(days == 1 ? "day" : "days")"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    name
                    Spacer(minLength: MB.Space.s)
                    amount
                }
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    name
                    amount
                }
            }
            AtlasStages(names: Self.names, reached: reached)
            Text(expected).mbText(.body, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
        .accessibilityElement(children: .combine)
        .mbPhoneStyle(.atlasCover)
    }

    private var name: some View {
        Text(claim.title + ", " + claim.place).mbText(.cardTitle).fixedSize(horizontal: false, vertical: true)
    }

    private var amount: some View {
        Text(currency.compact(claim.approved)).mbText(.cardTitle)
    }
}

private struct AtlasStages: View {
    var names: [String]
    var reached: Int
    @State private var drawn = false
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.mbPalette) private var palette

    var body: some View {
        HStack(alignment: .top, spacing: MB.Space.snug) {
            ForEach(Array(names.enumerated()), id: \.element) { (i: Int, name: String) in
                VStack(alignment: .leading, spacing: MB.Space.snug) {
                    bar(i)
                    if !type.isAccessibilitySize {
                        Text(name).mbText(i <= reached ? .bodyStrong : .body, color: i <= reached ? MB.ink : MB.inkSoft)
                            .mbOneLine(shrinkTo: 0.7)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onAppear { drawn = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Stage: \(names[min(max(reached, 0), names.count - 1)])")
    }

    private func bar(_ i: Int) -> some View {
        ZStack(alignment: .leading) {
            Capsule().fill(palette.track)
            if i <= reached {
                Capsule().fill(palette.look.ink)
                    .scaleEffect(x: drawn || reduceMotion ? 1 : 0.001, anchor: .leading)
                    .animation(reduceMotion ? nil : MBMotion.enter.delay(Double(i) * AtlasMetrics.segmentStep), value: drawn)
            }
        }
        .frame(height: AtlasMetrics.segment)
    }
}
