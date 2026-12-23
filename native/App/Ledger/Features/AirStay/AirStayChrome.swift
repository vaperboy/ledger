import SwiftUI

private struct AirStayType: ViewModifier {
    let size: CGFloat
    let weight: CGFloat
    let color: Color
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    func body(content: Content) -> some View {
        content
            .font(MBFont.custom(size: size, weight: weight, figure: false, relativeTo: size >= 22 ? .title1 : .subheadline, type: type, family: palette.fonts.body))
            .foregroundStyle(palette.ink(color, accent))
    }
}

private struct AirStaySettle: ViewModifier {
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var settled = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(settled || reduceMotion ? 1 : 1.08)
            .onAppear { withAnimation(MBMotion.reveal) { settled = true } }
    }
}

extension View {
    func stayType(_ size: CGFloat, _ weight: CGFloat, _ color: Color = MB.ink) -> some View {
        modifier(AirStayType(size: size, weight: weight, color: color))
    }
}

struct AirStayPhoto: View {
    let source: ArtSource?
    var ratio: CGFloat = 350.0 / 262.0
    var badge: String? = nil
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Color.clear
            .aspectRatio(ratio, contentMode: .fit)
            .overlay {
                GeometryReader { (geo: GeometryProxy) in
                    BrandPhoto(source: source, size: geo.size, icon: .building, iconSize: 40)
                        .modifier(AirStaySettle())
                }
                .accessibilityHidden(true)
            }
            .clipShape(RoundedRectangle(cornerRadius: palette.look.radii.photo, style: .continuous))
            .overlay(alignment: .topLeading) {
                if let badge {
                    Text(badge)
                        .stayType(13, 700)
                        .padding(.horizontal, MB.Space.l)
                        .padding(.vertical, MB.Space.snug)
                        .background(Capsule().fill(palette.surface))
                        .padding(MB.Space.page)
                }
            }
    }
}

private struct AirStayBackButton: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mbBack) private var back
    @Environment(\.mbHidesBack) private var hidesBack

    var body: some View {
        if !hidesBack {
            Button {
                if let back { back() } else { dismiss() }
            } label: {
                MBIconView(.back, size: 22, color: MB.ink)
                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel("Back")
            .accessibilityIdentifier("back-button")
            .coachAnchor(.back)
        }
    }
}

private struct AirStayTools: View {
    let place: String
    @Environment(\.mbHidesBack) private var hidesBack
    @Environment(\.mbPhoneHome) private var phoneHome
    @Environment(\.mbHeaderHelp) private var help
    @State private var feedback: FeedbackModel?

    init(place: String) {
        self.place = place
    }

    var body: some View {
        HStack(spacing: MB.Space.m) {
            if let help { MBHeaderHelpButton(help: help) }
            FeedbackHeaderButton(place: place, model: $feedback)
            if let phoneHome, !hidesBack {
                MBRoundButton(icon: .home, label: "Phone home screen", size: 32) { phoneHome() }
                    .accessibilityIdentifier("phone-home-button")
            }
        }
        .mbFeedbackHost($feedback)
    }
}

struct AirStayHeader: View {
    let title: String
    var subtitle: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            HStack(spacing: MB.Space.s) {
                AirStayBackButton()
                Spacer(minLength: MB.Space.s)
                AirStayTools(place: title)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .stayType(26, 800)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if !subtitle.isEmpty { Text(subtitle).stayType(13, 400, MB.inkSoft) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.xs)
    }
}

struct AirStaySearchPill: View {
    @Binding var query: String
    let hint: String
    @FocusState private var focused: Bool
    @Environment(\.mbPalette) private var palette

    init(query: Binding<String>, hint: String) {
        _query = query
        self.hint = hint
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: MB.Space.s) {
            AirStayTools(place: "AirStay")
            pill
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.xs)
    }

    private var pill: some View {
        HStack(spacing: MB.Space.xs) {
            AirStayBackButton()
            VStack(alignment: .leading, spacing: 0) {
                Text("Where should you open?")
                    .stayType(15, 700)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                field
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                MBHaptics.play(.tick)
                if query.isEmpty {
                    focused = true
                } else {
                    query = ""
                    focused = false
                }
            } label: {
                MBIconView(query.isEmpty ? .magnifier : .close, size: MB.Icon.m, color: MB.brassInk)
                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                    .background(Circle().fill(palette.look.accent))
            }
            .buttonStyle(MBScalePressStyle())
            .accessibilityLabel(query.isEmpty ? "Search" : "Clear search")
            .accessibilityIdentifier(query.isEmpty ? "stay-search-button" : "stay-search-clear")
        }
        .padding(MB.Space.s)
        .background(Capsule().fill(palette.surface).mbDrop(palette.look.shadow, radius: MBPhoneGlass.shadowRadius, y: MB.Space.xs))
        .overlay(Capsule().strokeBorder(palette.edge, lineWidth: MB.Stroke.hair).allowsHitTesting(false))
    }

    private var field: some View {
        TextField("", text: $query)
            .textFieldStyle(.plain)
            .focused($focused)
            .submitLabel(.search)
            .stayType(13, 400)
            .frame(minHeight: MB.Space.xl)
            .overlay(alignment: .leading) {
                if query.isEmpty {
                    Text(hint).stayType(13, 400, MB.inkSoft).mbOneLine(shrinkTo: 0.8)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityLabel("City, street or type of place")
            .accessibilityIdentifier("stay-search")
    }
}

struct AirStayCategory: Identifiable {
    let id: String
    let title: String
    let icon: MBIcon
    let selected: Bool
    let pick: () -> Void
}

struct AirStayCategoryTabs: View {
    let items: [AirStayCategory]
    @Environment(\.mbPalette) private var palette
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @Namespace private var line

    private var chosen: String { items.first { (c: AirStayCategory) -> Bool in c.selected }?.id ?? "" }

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
        .overlay(alignment: .bottom) { Rectangle().fill(palette.hair).frame(height: MB.Stroke.hair) }
        .animation(reduceMotion ? nil : MBMotion.pill, value: chosen)
    }

    private var scrolling: some View {
        ScrollView(.horizontal) { strip }
            .scrollIndicators(.hidden)
    }

    private var strip: some View {
        HStack(spacing: MB.Space.xl) {
            ForEach(items) { (item: AirStayCategory) in
                tab(item).frame(maxWidth: .infinity)
            }
        }
    }

    private func tab(_ item: AirStayCategory) -> some View {
        Button {
            MBHaptics.play(.select)
            item.pick()
        } label: {
            VStack(spacing: MB.Space.xs) {
                MBIconView(item.icon, size: 24, color: item.selected ? MB.ink : MB.inkSoft)
                Text(item.title).stayType(12, 600, item.selected ? MB.ink : MB.inkSoft).lineLimit(1).fixedSize()
            }
            .padding(.vertical, MB.Space.s)
            .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
            .overlay(alignment: .bottom) {
                if item.selected {
                    Rectangle().fill(palette.look.ink).frame(height: MB.Stroke.rim).matchedGeometryEffect(id: "line", in: line)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle())
        .accessibilityLabel(item.title)
        .accessibilityIdentifier("stay-chip-" + item.id)
        .accessibilityAddTraits(item.selected ? .isSelected : [])
    }
}

struct AirStayTabCapsule<T: Hashable>: View {
    @Binding var selection: T
    let items: [T]
    let title: (T) -> String
    let receipt: (T) -> String?
    @Environment(\.mbPalette) private var palette
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @Namespace private var thumb

    init(selection: Binding<T>, items: [T], title: @escaping (T) -> String, receipt: @escaping (T) -> String?) {
        _selection = selection
        self.items = items
        self.title = title
        self.receipt = receipt
    }

    var body: some View {
        Group {
            if type.isAccessibilitySize {
                ScrollView(.horizontal) { strip }
                    .scrollIndicators(.hidden)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                strip
            }
        }
        .padding(.horizontal, MB.Space.snug)
        .background(Capsule().fill(palette.look.ink).mbDrop(0.25, radius: MBPhoneGlass.shadowRadius, y: MB.Space.snug))
        .clipShape(Capsule())
        .animation(reduceMotion ? nil : MBMotion.pill, value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("AirStay sections")
    }

    private var strip: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.self) { (item: T) in segment(item) }
        }
    }

    @ViewBuilder private func segment(_ item: T) -> some View {
        let on: Bool = item == selection
        let button = Button {
            guard !on else { return }
            MBHaptics.play(.select)
            MBSound.play(.select)
            selection = item
        } label: {
            Text(title(item))
                .stayType(14, 700, MB.brassInk)
                .opacity(on ? 1 : 0.75)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, MB.Space.page)
                .frame(minHeight: MB.Space.touch + MB.Space.xxs)
                .overlay(alignment: .bottom) {
                    if on {
                        Capsule().fill(palette.look.onAccent).frame(height: MB.Stroke.rim)
                            .padding(.horizontal, MB.Space.page)
                            .padding(.bottom, MB.Space.snug)
                            .matchedGeometryEffect(id: "thumb", in: thumb)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle())
        .accessibilityLabel(title(item))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        if let target = receipt(item) {
            button.mbReceiptTarget(target)
        } else {
            button
        }
    }
}

private struct AirStayScreen: ViewModifier {
    let title: String
    let subtitle: String
    let headed: Bool
    @Environment(\.mbTrail) private var trail

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            if headed { AirStayHeader(title: title, subtitle: subtitle) }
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
    func airStayScreen(title: String, subtitle: String = "", headed: Bool = true) -> some View {
        modifier(AirStayScreen(title: title, subtitle: subtitle, headed: headed))
    }
}
