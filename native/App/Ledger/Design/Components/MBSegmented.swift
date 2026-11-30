import SwiftUI

/// Chooses one of a few short labels: the range switch on a chart, or the sub-tab strip of a screen.
struct MBSegmented<T: Hashable>: View {
    enum Style { case range, tabs }

    @Binding var selection: T
    let items: [(value: T, title: String)]
    var style: Style = .tabs
    var accessibilityLabel: String = ""

    @Namespace private var ns
    @State private var position: T?
    @Environment(\.mbAccent) private var accent
    @Environment(\.mbMotion) private var motion

    init(selection: Binding<T>, items: [(value: T, title: String)], style: Style = .tabs, accessibilityLabel: String = "") {
        _selection = selection
        self.items = items
        self.style = style
        self.accessibilityLabel = accessibilityLabel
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
                    withAnimation(MBMotion.pill) { position = new }
                }
            } else {
                strip
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(MB.well))
        .overlay(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).strokeBorder(MB.hair, lineWidth: MB.Stroke.hair))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
    }

    private var strip: some View {
        HStack(spacing: 2) {
            ForEach(items.indices, id: \.self) { index in
                segment(items[index])
                    .id(items[index].value)
            }
        }
    }

    private func segment(_ item: (value: T, title: String)) -> some View {
        let on = item.value == selection
        return Button {
            guard !on else { return }
            MBHaptics.play(.select)
            MBSound.play(.select)
            withAnimation(MBMotion.pill) { selection = item.value }
        } label: {
            Text(item.title)
                .mbText(style == .range ? .micro : .buttonS, color: on ? selectedText : MB.inkFaint)
                .fontWeight(style == .range ? .bold : nil)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .frame(minWidth: 34, maxWidth: style == .tabs && !scrolls ? .infinity : nil, minHeight: itemHeight)
                .background {
                    if on { thumb }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(MBSegmentPressStyle())
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// The one selected thumb; it is the same view under every item, so it glides between them.
    @ViewBuilder private var thumb: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous)
        let base = shape.fill(MB.selectedTop).overlay(shape.strokeBorder(selectedRing, lineWidth: MB.Stroke.hair))
        if motion.reduceMotion {
            base.transition(.opacity)
        } else {
            base.matchedGeometryEffect(id: "segmentThumb", in: ns)
        }
    }
}

private struct MBSegmentPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(configuration.isPressed ? MBMotion.pressDown : MBMotion.release, value: configuration.isPressed)
    }
}
