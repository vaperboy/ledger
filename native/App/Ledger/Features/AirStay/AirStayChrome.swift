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
    var ratio: CGFloat = 350.0 / 220.0
    var badge: String? = nil
    var place: PlacePictureKey? = nil
    var tag: String? = nil
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Color.clear
            .aspectRatio(ratio, contentMode: .fit)
            .overlay {
                GeometryReader { (geo: GeometryProxy) in
                    PlaceArtLayer(key: place) {
                        BrandPhoto(source: source, size: geo.size, icon: .building, iconSize: 40)
                            .modifier(AirStaySettle())
                    }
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
            .overlay(alignment: .bottomLeading) {
                if let tag {
                    Text(tag)
                        .stayType(13, 700, palette.look.onAccent)
                        .padding(.horizontal, MB.Space.l)
                        .padding(.vertical, MB.Space.snug)
                        .background(Capsule().fill(palette.look.accent))
                        .padding(MB.Space.page)
                }
            }
    }
}

struct AirStayHeader: View {
    let title: String
    var subtitle: String = ""
    @Environment(\.mbPalette) private var palette

    var body: some View {
        HStack(spacing: MB.Space.s) {
            MBAppBack()
            Spacer(minLength: MB.Space.s)
            MBAppTools(place: title)
        }
        .overlay {
            VStack(spacing: 0) {
                Text(title)
                    .stayType(19, 800, palette.look.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                if !subtitle.isEmpty { Text(subtitle).stayType(12, 400, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7) }
            }
            .padding(.horizontal, MB.Space.touch * 2)
        }
        .mbHeaderRow()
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
        HStack(spacing: MB.Space.s) {
            MBIconView(.magnifier, size: MB.Icon.m, color: MB.inkSoft)
            TextField("", text: $query)
                .textFieldStyle(.plain)
                .focused($focused)
                .submitLabel(.search)
                .stayType(16, 400)
                .overlay(alignment: .leading) {
                    if query.isEmpty {
                        Text(hint).stayType(16, 400, MB.inkSoft).mbOneLine(shrinkTo: 0.8)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityLabel("Street, city or size")
                .accessibilityIdentifier("stay-search")
            if !query.isEmpty {
                Button {
                    MBHaptics.play(.tick)
                    query = ""
                    focused = false
                } label: {
                    MBIconView(.close, size: MB.Icon.m, color: MB.ink)
                        .frame(width: MB.Space.touch, height: MB.Space.touch)
                }
                .buttonStyle(MBScalePressStyle())
                .accessibilityLabel("Clear search")
                .accessibilityIdentifier("stay-search-clear")
            }
        }
        .padding(.horizontal, MB.Space.l)
        .frame(minHeight: MB.Space.touch + MB.Space.m)
        .background(Capsule().fill(palette.look.ink.opacity(0.06)))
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

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.s), count: 3), spacing: MB.Space.s) {
            ForEach(items) { (item: AirStayCategory) in tile(item) }
        }
    }

    private func tile(_ item: AirStayCategory) -> some View {
        Button {
            MBHaptics.play(.select)
            item.pick()
        } label: {
            VStack(spacing: MB.Space.s) {
                MBIconView(item.icon, size: MB.Icon.l, color: item.selected ? palette.look.onAccent : MB.ink)
                Text(item.title).stayType(14, 600, item.selected ? palette.look.onAccent : MB.ink).lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch * 1.8)
            .background(RoundedRectangle(cornerRadius: palette.look.radii.photo, style: .continuous)
                .fill(item.selected ? palette.look.accent : palette.look.ink.opacity(0.06)))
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
    @Namespace private var thumb

    init(selection: Binding<T>, items: [T], title: @escaping (T) -> String, receipt: @escaping (T) -> String?) {
        _selection = selection
        self.items = items
        self.title = title
        self.receipt = receipt
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.self) { (item: T) in segment(item) }
        }
        .padding(MB.Space.xs)
        .background(Capsule().fill(palette.look.ink.opacity(0.06)))
        .animation(reduceMotion ? nil : MBMotion.pill, value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("AirStay sections")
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
                .stayType(14, 700, on ? palette.look.onAccent : MB.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, MB.Space.s)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                .background {
                    if on { Capsule().fill(palette.look.accent).matchedGeometryEffect(id: "thumb", in: thumb) }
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
        .mbAppPage()
        .environment(\.mbTrail, trail + [title])
    }
}

extension View {
    func airStayScreen(title: String, subtitle: String = "", headed: Bool = true) -> some View {
        modifier(AirStayScreen(title: title, subtitle: subtitle, headed: headed))
    }
}
