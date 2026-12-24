import SwiftUI

struct HomeArrangeArea<Content: View>: View {
    static var spacing: CGFloat { MB.Space.s }

    private let look: PlayerLook
    private let done: () -> Void
    private let content: (HomePart) -> Content

    @State private var drag: HomeDrag?
    @State private var heights: [HomePart: CGFloat] = [:]
    private let store: HomeLayoutStore = HomeLayoutStore.shared

    init(look: PlayerLook, done: @escaping () -> Void, @ViewBuilder content: @escaping (HomePart) -> Content) {
        self.look = look
        self.done = done
        self.content = content
    }

    var body: some View {
        let layout: HomeLayout = store.layout
        VStack(spacing: Self.spacing) {
            bar(layout)
            ForEach(layout.order) { (part: HomePart) in row(part, layout: layout) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-arrange-area")
    }

    private func bar(_ layout: HomeLayout) -> some View {
        HStack(spacing: MB.Space.s) {
            Button("Reset") {
                MBHaptics.play(.tick)
                withAnimation(MBMotion.enter) { store.reset() }
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            .disabled(layout == HomeLayout.standard)
            .accessibilityIdentifier("home-arrange-reset")
            Button("Done") { done() }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("home-arrange-done")
        }
    }

    private func row(_ part: HomePart, layout: HomeLayout) -> some View {
        let hidden: Bool = layout.hidden.contains(part)
        let held: Bool = drag?.part == part
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return VStack(spacing: MB.Space.xxs) {
            head(part, layout: layout, hidden: hidden)
            if !hidden {
                content(part)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, MB.Space.s)
        .padding(.bottom, hidden ? 0 : MB.Space.xs)
        .background(shape.fill(look.panel))
        .clipShape(shape)
        .overlay(shape.strokeBorder(held ? look.accent : look.line, lineWidth: held ? 2 : 1))
        .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.height } action: { (h: CGFloat) in heights[part] = h }
        .offset(y: held ? (drag?.offset ?? 0) : 0)
        .zIndex(held ? 1 : 0)
        .transaction { (t: inout Transaction) in if held { t.animation = nil } }
    }

    private func head(_ part: HomePart, layout: HomeLayout, hidden: Bool) -> some View {
        let place: Int = layout.order.firstIndex(of: part) ?? 0
        return HStack(spacing: MB.Space.xs) {
            MBIconView(.grid, size: MB.Icon.m, color: look.ink)
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .contentShape(Rectangle())
                .highPriorityGesture(pull(part))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Move " + part.title)
                .accessibilityValue("\(place + 1) of \(layout.order.count)")
                .accessibilityAction(named: "Move up") { move(part, -1) }
                .accessibilityAction(named: "Move down") { move(part, 1) }
                .accessibilityIdentifier("home-arrange-handle-" + part.rawValue)
            Text(part.title)
                .mbText(.name, color: hidden ? look.soft : look.ink)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                toggle(part)
            } label: {
                MBIconView(hidden ? .plus : .minus, size: MB.Icon.m, color: look.ink)
                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel((hidden ? "Show " : "Hide ") + part.title)
            .accessibilityIdentifier("home-arrange-hide-" + part.rawValue)
        }
    }

    private func pull(_ part: HomePart) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { (value: DragGesture.Value) in
                var held: HomeDrag = drag?.part == part ? (drag ?? HomeDrag(part: part)) : HomeDrag(part: part)
                var next: HomeLayout = store.layout
                held.move(to: value.translation.height, in: &next, heights: heights, spacing: Self.spacing)
                drag = held
                if next != store.layout {
                    MBHaptics.play(.tick)
                    withAnimation(MBMotion.enter) { store.save(next) }
                }
            }
            .onEnded { (_: DragGesture.Value) in
                withAnimation(MBMotion.enter) { drag = nil }
            }
    }

    private func move(_ part: HomePart, _ step: Int) {
        var next: HomeLayout = store.layout
        next.move(part, by: step)
        MBHaptics.play(.select)
        withAnimation(MBMotion.enter) { store.save(next) }
    }

    private func toggle(_ part: HomePart) {
        var next: HomeLayout = store.layout
        next.toggle(part)
        MBHaptics.play(.select)
        withAnimation(MBMotion.enter) { store.save(next) }
    }
}
