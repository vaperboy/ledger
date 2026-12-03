import SwiftUI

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

    private var selectedText: Color { accent == .brass ? MB.brass : accent.color }
    private var selectedRing: Color { accent == .brass ? MB.selectedEdge : accent.color.opacity(0.55) }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            strip(fills: true)
            ScrollView(.horizontal) {
                strip(fills: false).scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollPosition(id: $position, anchor: .center)
            .onAppear { position = selection }
            .onChange(of: selection) { _, new in
                withAnimation(MBMotion.enter) { position = new }
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(MB.well))
        .overlay(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).strokeBorder(MB.hair, lineWidth: MB.Stroke.hair))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func strip(fills: Bool) -> some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.self) { (item: T) in
                segment(item, fills: fills)
                    .id(item)
            }
        }
    }

    private func segment(_ item: T, fills: Bool) -> some View {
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
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                if count > 0 {
                    MBBadge(count: count)
                }
            }
            .padding(.horizontal, MB.Space.s)
            .frame(maxWidth: fills ? .infinity : nil, minHeight: MB.Space.touch)
            .background {
                if on { thumb(fills: fills) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBSegmentPressStyle())
        .accessibilityLabel(title(item))
        .accessibilityValue(count > 0 ? "\(count) new" : "")
        .accessibilityIdentifier(identifier?(item) ?? "")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder private func thumb(fills: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous)
        let base = shape.fill(MB.selectedTop).overlay(shape.strokeBorder(selectedRing, lineWidth: MB.Stroke.hair))
        base
            .padding(.vertical, style == .range ? MB.Space.m - MB.Space.xxs : 0)
            .matchedGeometryEffect(id: fills ? "thumb-fill" : "thumb-scroll", in: ns)
    }
}

private struct MBSegmentPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(configuration.isPressed ? MBMotion.pressDown : MBMotion.release, value: configuration.isPressed)
    }
}
