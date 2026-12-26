import SwiftUI

struct MBSegmentInks: Equatable {
    let pill: Color
    let chosen: Color
    let rest: Color
    let well: Color

    init(player look: PlayerLook) {
        pill = look.button
        chosen = look.buttonInk
        rest = look.soft
        well = look.tile
    }
}

struct MBSegmented<T: Hashable>: View {
    enum Style { case range, tabs }

    @Binding var selection: T
    let items: [T]
    let title: (T) -> String
    var style: Style = .tabs
    var label: String
    var identifier: ((T) -> String)? = nil
    var badges: [T: Int] = [:]

    @State private var position: T?
    @State private var frames: [T: CGRect] = [:]
    @Environment(\.mbAccent) private var accent
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbCompanyTabs) private var companyTabs

    init(selection: Binding<T>, items: [T], title: @escaping (T) -> String, style: Style = .tabs, label: String, identifier: ((T) -> String)? = nil, badges: [T: Int] = [:]) {
        _selection = selection
        self.items = items
        self.title = title
        self.style = style
        self.badges = badges
        self.label = label
        self.identifier = identifier
    }

    private var progress: MBPageProgress { MBPageProgress.channel(T.self) }
    private var thumbInset: CGFloat { MBSegmentMetrics.thumbInset(range: style == .range, stacked: type.isAccessibilitySize) }

    private var pillRect: CGRect? {
        guard !items.isEmpty else { return nil }
        let last: Int = items.count - 1
        let rested: CGFloat = CGFloat(items.firstIndex(of: selection) ?? 0)
        let at: CGFloat = min(max(progress.fraction ?? rested, 0), CGFloat(last))
        let low: Int = Int(at.rounded(.down))
        let high: Int = min(low + 1, last)
        let share: CGFloat = at - CGFloat(low)
        guard let a = frames[items[low]], let b = frames[items[high]] else { return nil }
        return CGRect(x: a.minX + (b.minX - a.minX) * share, y: a.minY, width: a.width + (b.width - a.width) * share, height: a.height)
    }

    private var dressed: MBSegmentInks? { palette.player.map { (look: PlayerLook) -> MBSegmentInks in MBSegmentInks(player: look) } }
    private var selectedText: Color { filled ? accent.ink : dressed != nil ? (dressed?.chosen ?? MB.ink) : palette.isPhone ? MB.ink : (accent == .brass ? palette.onPage(MB.brass) : accent.color) }
    private var selectedRing: Color { palette.isPhone || dressed != nil ? Color.clear : (accent == .brass ? palette.onPage(MB.selectedEdge) : accent.color.opacity(0.55)) }
    private var containerRadius: CGFloat { palette.isPhone ? palette.look.radii.control : MB.Radius.control }
    private var pillRadius: CGFloat { palette.isPhone ? palette.look.radii.segment : MB.Radius.thumb }
    private var containerFill: Color { palette.isPhone ? (palette.look.isLight ? palette.well : palette.surface) : palette.onPage(MB.well) }
    private var containerEdge: Color { palette.isPhone ? (palette.look.isLight ? Color.clear : palette.edge) : palette.onPage(MB.hair) }
    private var pillFill: Color { filled ? accent.color : dressed != nil ? (dressed?.pill ?? MB.selectedTop) : palette.isPhone ? palette.look.selected : palette.onPage(MB.selectedTop) }
    private var filled: Bool { companyTabs && style == .tabs }

    var body: some View {
        Group {
            if type.isAccessibilitySize {
                strip(fills: true, stacked: true)
            } else {
                ViewThatFits(in: .horizontal) {
                    strip(fills: true, stacked: false)
                    ScrollView(.horizontal) {
                        strip(fills: false, stacked: false).scrollTargetLayout()
                    }
                    .scrollIndicators(.hidden)
                    .scrollPosition(id: $position, anchor: .center)
                    .onAppear { position = selection }
                    .onChange(of: selection) { _, new in
                        withAnimation(MBMotion.enter) { position = new }
                    }
                }
            }
        }
        .padding(MB.Space.xxs)
        .background(RoundedRectangle(cornerRadius: containerRadius, style: .continuous).fill(containerFill))
        .overlay(RoundedRectangle(cornerRadius: containerRadius, style: .continuous).strokeBorder(containerEdge, lineWidth: MB.Stroke.hair))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func strip(fills: Bool, stacked: Bool) -> some View {
        let layout: AnyLayout = stacked ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 2))
        return layout {
            ForEach(items, id: \.self) { (item: T) in
                segment(item, fills: fills, stacked: stacked)
                    .id(item)
            }
        }
        .coordinateSpace(name: "mbSegmentStrip")
        .background(alignment: .topLeading) { pill }
        .geometryGroup()
    }

    @ViewBuilder private var pill: some View {
        if let rect = pillRect {
            let shape = RoundedRectangle(cornerRadius: pillRadius, style: .continuous)
            shape.fill(pillFill).overlay(shape.strokeBorder(selectedRing, lineWidth: MB.Stroke.hair))
                .frame(width: rect.width, height: max(0, rect.height - thumbInset * 2))
                .offset(x: rect.minX, y: rect.minY + thumbInset)
                .animation(progress.fraction == nil ? MBMotion.pill : nil, value: rect)
        }
    }

    private func segment(_ item: T, fills: Bool, stacked: Bool) -> some View {
        let on = item == selection
        let count = badges[item] ?? 0
        return Button {
            guard !on else { return }
            MBHaptics.play(.select)
            MBSound.play(.select)
            withAnimation(MBMotion.pill) { selection = item }
        } label: {
            HStack(spacing: MB.Space.xs) {
                Text(title(item))
                    .mbText(style == .range ? .micro : .buttonS, color: on ? selectedText : MB.inkFaint)
                    .fontWeight(style == .range ? .bold : nil)
                    .lineLimit(stacked ? nil : 1)
                    .fixedSize(horizontal: !stacked, vertical: stacked)
                if count > 0 {
                    MBBadge(count: count)
                }
            }
            .padding(.horizontal, MB.Space.s)
            .padding(.vertical, stacked ? MB.Space.xs : 0)
            .frame(maxWidth: fills ? .infinity : nil, minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle())
        .onGeometryChange(for: CGRect.self) { (g: GeometryProxy) -> CGRect in g.frame(in: .named("mbSegmentStrip")) } action: { (rect: CGRect) in
            if frames[item] != rect { frames[item] = rect }
        }
        .accessibilityLabel(title(item))
        .accessibilityValue(count > 0 ? "\(count) new" : "")
        .accessibilityIdentifier(identifier?(item) ?? "")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

extension EnvironmentValues {
    @Entry var mbCompanyTabs = false
}

enum MBSegmentMetrics {
    static func thumbInset(range: Bool, stacked: Bool) -> CGFloat { range && !stacked ? MB.Space.m - MB.Space.xxs : 0 }
}
