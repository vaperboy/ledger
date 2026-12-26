import SwiftUI
import Countries
import Businesses

enum AtlasMetrics {
    static let headline: CGFloat = 34
    static let heading: CGFloat = 20
    static let tile: CGFloat = 46
    static let art: CGFloat = 64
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
        switch CoverKind(rawValue: product) {
        case .fire?: return .flame
        case .theft?: return .lock
        case .injury?: return .person
        case .vehicles?: return .truck
        case .claims?: return .team
        case .closed?: return .store
        case .cyber?: return .globe
        case nil: return .shield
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
        .mbFixedUnlessLarge()
    }
}

struct AtlasClaimCard: View {
    var claim: InsuranceClaim
    var today: Int
    var currency: Currency

    static let names: [String] = ["Sent", "Checked", "Approved", "Paid"]

    private var reached: Int { claim.stage(on: today).rawValue }

    static func expected(_ claim: InsuranceClaim, today: Int) -> String {
        let answered: Bool = today >= claim.approvedDay
        let days: Int = max(0, (answered ? claim.due : claim.approvedDay) - today)
        let what: String = answered ? "Payment" : "Answer"
        if days == 0 { return what + " expected today" }
        return "\(what) expected in \(days) \(days == 1 ? "day" : "days")"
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
            Text(Self.expected(claim, today: today)).mbText(.body, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
        .accessibilityElement(children: .combine)
        .mbPhoneStyle(.atlasCover)
    }

    private var name: some View {
        Text(claim.title).mbText(.cardTitle).fixedSize(horizontal: false, vertical: true)
    }

    private var amount: some View {
        Text(currency.amount(today >= claim.approvedDay ? claim.approved : claim.damage)).mbText(.cardTitle).fixedSize()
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
