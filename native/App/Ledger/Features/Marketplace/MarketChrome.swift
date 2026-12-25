import SwiftUI

private struct MarketType: ViewModifier {
    let size: CGFloat
    let weight: CGFloat
    let serif: Bool
    let color: Color
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    func body(content: Content) -> some View {
        content
            .font(MBFont.custom(size: size, weight: weight, figure: false, relativeTo: size >= 22 ? .title1 : .subheadline, type: type,
                                family: serif ? .sourceSerif : palette.fonts.body))
            .foregroundStyle(palette.ink(color, accent))
    }
}

private struct MarketShelf: ViewModifier {
    let index: Int
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var placed = false

    func body(content: Content) -> some View {
        content
            .opacity(placed ? 1 : 0.02)
            .scaleEffect(placed || reduceMotion ? 1 : 0.94)
            .offset(y: placed || reduceMotion ? 0 : 14)
            .onAppear {
                let delay: Double = reduceMotion ? 0 : Double(min(index, 5)) * MBMotion.stagger
                withAnimation((reduceMotion ? MBMotion.fade : MBMotion.enter).delay(delay)) { placed = true }
            }
    }
}

extension View {
    func marketType(_ size: CGFloat, _ weight: CGFloat, _ color: Color = MB.ink) -> some View {
        modifier(MarketType(size: size, weight: weight, serif: false, color: color))
    }

    func marketSerif(_ size: CGFloat, _ color: Color = MB.ink) -> some View {
        modifier(MarketType(size: size, weight: 700, serif: true, color: color))
    }

    func marketShelf(_ index: Int) -> some View { modifier(MarketShelf(index: index)) }
}

struct MarketSectionTitle: View {
    let title: String
    var actionTitle: String? = nil
    var actionID: String = ""
    var action: () -> Void = {}

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(title)
                .marketSerif(19)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: MB.Space.s)
            if let actionTitle {
                Button(action: action) {
                    Text(actionTitle)
                        .marketType(14, 600, MB.brass)
                        .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier(actionID)
            }
        }
    }
}

struct MarketHeadline: View {
    let label: String
    let figure: String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(label).marketType(13, 400, MB.inkSoft)
            Text(figure)
                .marketSerif(38)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct MarketHeader<Trailing: View>: View {
    private let title: String
    private let subtitle: String
    private let trailing: Trailing

    init(title: String, subtitle: String, trailing: Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: MB.Space.s) {
            MBAppBack()
            titleBlock.frame(maxWidth: .infinity, alignment: .leading)
            trailing
            MBAppTools(place: title)
        }
        .mbHeaderRow()
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .marketType(17, 700)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            if !subtitle.isEmpty {
                Text(subtitle).marketType(12, 400, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }
}

struct MarketAuthorKey: PreferenceKey {
    static var defaultValue: ContentAuthor? { nil }
    static func reduce(value: inout ContentAuthor?, nextValue: () -> ContentAuthor?) { value = value ?? nextValue() }
}

extension View {
    func marketReportable(_ author: ContentAuthor?) -> some View {
        preference(key: MarketAuthorKey.self, value: author)
    }
}

private struct MarketScreen<Pinned: View, Trailing: View>: ViewModifier {
    let title: String
    let subtitle: String
    let pinned: Pinned
    let trailing: Trailing
    @Environment(\.mbTrail) private var trail
    @State private var author: ContentAuthor?
    @State private var reporting: ReportTarget?

    private var extra: MBHeaderExtra? {
        author.map { (a: ContentAuthor) -> MBHeaderExtra in
            MBHeaderExtra(title: "Report or block " + a.name, identifier: "author-safety", run: { reporting = ReportTarget(id: a.ref, name: a.name) })
        }
    }

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            MarketHeader(title: title, subtitle: subtitle, trailing: trailing)
                .environment(\.mbHeaderExtra, extra)
            pinned.frame(maxWidth: .infinity)
            content
                .environment(\.mbBack, nil)
                .contentMargins(.bottom, MB.Space.l, for: .scrollContent)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .mbAppPage()
        .environment(\.mbTrail, trail + [title])
        .onPreferenceChange(MarketAuthorKey.self) { (a: ContentAuthor?) in author = a }
        .modifier(AuthorSafetySheets(author: author, reporting: $reporting))
    }
}

extension View {
    func marketScreen<Pinned: View, Trailing: View>(title: String, subtitle: String = "", @ViewBuilder pinned: () -> Pinned,
                                                    @ViewBuilder trailing: () -> Trailing) -> some View {
        modifier(MarketScreen(title: title, subtitle: subtitle, pinned: pinned(), trailing: trailing()))
    }

    func marketScreen(title: String, subtitle: String = "") -> some View {
        marketScreen(title: title, subtitle: subtitle, pinned: { EmptyView() }, trailing: { EmptyView() })
    }
}

struct MarketTabs: View {
    let current: MarketSection
    let items: [MarketSection]
    let deals: Int
    let choose: (MarketSection) -> Void
    @Environment(\.mbPalette) private var palette
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @Namespace private var thumb

    var body: some View {
        Group {
            if type.isAccessibilitySize {
                scrolling
            } else {
                ViewThatFits(in: .horizontal) {
                    strip
                    scrolling
                }
            }
        }
        .padding(MB.Space.xs)
        .background(RoundedRectangle(cornerRadius: palette.look.radii.control, style: .continuous).fill(palette.well))
        .animation(reduceMotion ? nil : MBMotion.pill, value: current)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Marketplace sections")
        .padding(.horizontal, MB.Space.page)
    }

    private var scrolling: some View {
        ScrollView(.horizontal) { strip }
            .scrollIndicators(.hidden)
    }

    private var strip: some View {
        HStack(spacing: MB.Space.xxs) {
            ForEach(items, id: \.self) { (item: MarketSection) in segment(item) }
        }
    }

    private func segment(_ item: MarketSection) -> some View {
        let on: Bool = item == current
        let count: Int = item == .deals ? deals : 0
        return Button {
            guard !on else { return }
            MBHaptics.play(.select)
            MBSound.play(.select)
            choose(item)
        } label: {
            HStack(spacing: MB.Space.xs) {
                Text(item.rawValue)
                    .marketType(13, 600, on ? MB.ink : MB.inkSoft)
                    .lineLimit(1)
                    .fixedSize()
                if count > 0 { MBBadge(count: count) }
            }
            .padding(.horizontal, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: palette.look.radii.segment, style: .continuous)
                        .fill(palette.surface)
                        .matchedGeometryEffect(id: "thumb", in: thumb)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle())
        .accessibilityLabel(item.rawValue)
        .accessibilityValue(count > 0 ? "\(count) new" : "")
        .accessibilityIdentifier("phone-tab-" + item.rawValue)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

struct MarketSellButton: View {
    let selected: Bool
    let action: () -> Void
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Button {
            MBHaptics.play(.select)
            action()
        } label: {
            Text("Sell")
                .marketType(15, 600, MB.brass)
                .padding(.horizontal, MB.Space.s)
                .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: palette.look.radii.segment, style: .continuous).fill(palette.surface)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("phone-tab-" + MarketSection.sell.rawValue)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .mbReceiptTarget("mk-tab-sell")
    }
}

struct MarketSearchBar: View {
    @Binding var query: String
    let placeholder: String
    let filterOn: Bool
    let filter: () -> Void
    @Environment(\.mbPalette) private var palette
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if type.isAccessibilitySize {
            VStack(alignment: .trailing, spacing: MB.Space.s) {
                pill
                filterButton
            }
        } else {
            HStack(spacing: MB.Space.s) {
                pill
                filterButton
            }
        }
    }

    private var pill: some View {
        field
            .padding(.leading, MB.Space.l)
            .padding(.trailing, MB.Space.xs)
            .frame(maxWidth: .infinity, minHeight: MBPhoneGlass.searchHeight)
            .background(Capsule().fill(palette.surface))
            .overlay(Capsule().strokeBorder(palette.edge, lineWidth: MB.Stroke.hair))
    }

    private var field: some View {
        HStack(spacing: MB.Space.xxs) {
            MBIconView(.magnifier, size: MB.Icon.m, color: MB.inkSoft)
            MBField(text: $query, bare: true)
                .overlay(alignment: .leading) {
                    if query.isEmpty {
                        Text(placeholder).marketType(15, 400, MB.inkSoft).mbOneLine(shrinkTo: 0.7)
                            .padding(.leading, MB.Space.fieldInset)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityLabel(placeholder)
                .accessibilityIdentifier("mk-search")
            if !query.isEmpty {
                Button {
                    MBHaptics.play(.tick)
                    query = ""
                } label: {
                    MBIconView(.close, size: MB.Icon.s, color: MB.inkSoft).frame(width: MB.Space.touch, height: MB.Space.touch)
                }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel("Clear search")
                .accessibilityIdentifier("mk-search-clear")
            }
        }
    }

    private var filterButton: some View {
        MBChip(title: "Filter", icon: .filter, isSelected: filterOn) { filter() }
            .accessibilityIdentifier("mk-filter")
    }
}

struct MarketHero: View {
    let source: ArtSource?
    let fallbackIcon: MBIcon
    var place: PlacePictureKey? = nil
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Color.clear
            .aspectRatio(1 / 0.72, contentMode: .fit)
            .overlay {
                GeometryReader { (geo: GeometryProxy) in
                    PlaceArtLayer(key: place) { BrandPhoto(source: source, size: geo.size, icon: fallbackIcon, iconSize: 40) }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: palette.look.radii.photo, style: .continuous))
    }
}
