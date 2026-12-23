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
                .marketSerif(22)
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
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mbBack) private var back
    @Environment(\.mbHidesBack) private var hidesBack
    @Environment(\.mbPhoneHome) private var phoneHome
    @Environment(\.mbHeaderHelp) private var help
    @State private var feedback: FeedbackModel?

    init(title: String, subtitle: String, trailing: Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.s) {
                backButton
                titleBlock.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: MB.Space.s)
                trailing
                tools
                homeButton
            }
            VStack(alignment: .trailing, spacing: MB.Space.xs) {
                HStack(spacing: MB.Space.s) {
                    backButton
                    titleBlock
                    Spacer(minLength: MB.Space.s)
                    homeButton
                }
                HStack(spacing: MB.Space.m) {
                    trailing
                    tools
                }
            }
        }
        .frame(minHeight: MB.Space.touch)
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.xs)
        .mbFeedbackHost($feedback)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .marketType(17, 700)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if !subtitle.isEmpty {
                Text(subtitle).marketType(12, 400, MB.inkSoft)
            }
        }
    }

    @ViewBuilder private var backButton: some View {
        if !hidesBack {
            Button {
                if let back { back() } else { dismiss() }
            } label: {
                MBIconView(.back, size: 22, color: MB.ink)
                    .frame(width: MB.Space.touch, height: MB.Space.touch, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel("Back")
            .accessibilityIdentifier("back-button")
            .coachAnchor(.back)
        }
    }

    private var tools: some View {
        HStack(spacing: MB.Space.s) {
            if let help { MBHeaderHelpButton(help: help) }
            FeedbackHeaderButton(place: title, model: $feedback)
        }
    }

    @ViewBuilder private var homeButton: some View {
        if let phoneHome, !hidesBack {
            MBRoundButton(icon: .home, label: "Phone home screen", size: 32) { phoneHome() }
                .accessibilityIdentifier("phone-home-button")
        }
    }
}

private struct MarketScreen<Pinned: View, Trailing: View>: ViewModifier {
    let title: String
    let subtitle: String
    let pinned: Pinned
    let trailing: Trailing
    @Environment(\.mbTrail) private var trail

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            MarketHeader(title: title, subtitle: subtitle, trailing: trailing)
            pinned.frame(maxWidth: .infinity)
            content
                .environment(\.mbBack, nil)
                .contentMargins(.bottom, MB.Space.l, for: .scrollContent)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .mbClearsTabBar()
        .background { MBGround() }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .swipeBackEnabled()
        .environment(\.mbTrail, trail + [title])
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
                    .marketType(14, 600, on ? MB.ink : MB.inkSoft)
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
    let sort: () -> Void
    let filter: () -> Void
    @Environment(\.mbPalette) private var palette
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if type.isAccessibilitySize {
            VStack(alignment: .trailing, spacing: MB.Space.s) {
                pill { field }
                HStack(spacing: MB.Space.s) { tools }
            }
        } else {
            pill {
                HStack(spacing: 0) {
                    field
                    tools
                }
            }
        }
    }

    private func pill<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(.leading, MB.Space.l)
            .padding(.trailing, MB.Space.xs)
            .frame(minHeight: MBPhoneGlass.searchHeight)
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

    @ViewBuilder private var tools: some View {
        tool(.sort, "Sort", id: "mk-sort", action: sort)
        tool(.filter, "Filter", id: "mk-filter", action: filter)
            .overlay(alignment: .topTrailing) { if filterOn { MBNewDot().padding(MB.Space.s) } }
    }

    private func tool(_ icon: MBIcon, _ label: String, id: String, action: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            MBIconView(icon, size: MB.Icon.m, color: MB.ink)
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

struct MarketHero: View {
    let source: ArtSource?
    let fallbackIcon: MBIcon
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Color.clear
            .aspectRatio(1 / 0.72, contentMode: .fit)
            .overlay {
                GeometryReader { (geo: GeometryProxy) in
                    BrandPhoto(source: source, size: geo.size, icon: fallbackIcon, iconSize: 40)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: palette.look.radii.photo, style: .continuous))
    }
}
