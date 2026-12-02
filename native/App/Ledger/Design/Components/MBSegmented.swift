import SwiftUI

/// Chooses one of a few short labels: the range switch on a chart, or the sub-tab strip of a screen.
struct MBSegmented<T: Hashable>: View {
    enum Style { case range, tabs }

    @Binding var selection: T
    let items: [T]
    let title: (T) -> String
    var style: Style = .tabs
    var label: String
    var identifier: ((T) -> String)? = nil
    var badges: [T: Int] = [:]

    @Namespace private var ns
    @State private var position: T?
    @Environment(\.mbAccent) private var accent

    init(selection: Binding<T>, items: [T], title: @escaping (T) -> String, style: Style = .tabs, label: String, identifier: ((T) -> String)? = nil, badges: [T: Int] = [:]) {
        _selection = selection
        self.items = items
        self.title = title
        self.style = style
        self.badges = badges
        self.label = label
        self.identifier = identifier
    }

    private var scrolls: Bool { items.count > 5 }
    private var itemHeight: CGFloat { style == .range ? 22 : 34 }
    private var selectedText: Color { accent == .brass ? MB.brass : accent.color }
    private var selectedRing: Color { accent == .brass ? MB.selectedEdge : accent.color.opacity(0.55) }

    var body: some View {
        Group {
            if scrolls {
                ScrollView(.horizontal) {
                    strip.scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollPosition(id: $position, anchor: .center)
                .onAppear { position = selection }
                .onChange(of: selection) { _, new in
                    withAnimation(MBMotion.enter) { position = new }
                }
            } else {
                strip
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(MB.well))
        .overlay(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).strokeBorder(MB.hair, lineWidth: MB.Stroke.hair))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private var strip: some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.self) { (item: T) in
                segment(item)
                    .id(item)
            }
        }
    }

    private func segment(_ item: T) -> some View {
        let on = item == selection
        return Button {
            guard !on else { return }
            MBHaptics.play(.select)
            MBSound.play(.select)
            withAnimation(MBMotion.pill) { selection = item }
        } label: {
            Text(title(item))
                .mbText(style == .range ? .micro : .buttonS, color: on ? selectedText : MB.inkFaint)
                .fontWeight(style == .range ? .bold : nil)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .frame(minWidth: 34, maxWidth: style == .tabs && !scrolls ? .infinity : nil, minHeight: itemHeight)
                .background {
                    if on { thumb }
                }
                .contentShape(Rectangle())
                .overlay(alignment: .topTrailing) {
                    if let count = badges[item], count > 0 {
                        MBBadge(count: count).offset(x: 4, y: -6)
                    }
                }
        }
        .buttonStyle(MBSegmentPressStyle())
        .accessibilityLabel(title(item))
        .accessibilityIdentifier(identifier?(item) ?? "")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// The one selected thumb; it is the same view under every item, so it glides between them.
    @ViewBuilder private var thumb: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous)
        let base = shape.fill(MB.selectedTop).overlay(shape.strokeBorder(selectedRing, lineWidth: MB.Stroke.hair))
        base.matchedGeometryEffect(id: "thumb", in: ns)
    }
}

private struct MBSegmentPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(configuration.isPressed ? MBMotion.pressDown : MBMotion.release, value: configuration.isPressed)
    }
}
