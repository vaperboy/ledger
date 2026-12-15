import SwiftUI

struct MBPager<T: Hashable, Content: View>: View {
    var items: [T]
    @Binding var selection: T
    var swipes: Bool = true
    var content: (T) -> Content

    @State private var gate = MBPagerGate()

    init(items: [T], selection: Binding<T>, swipes: Bool = true, @ViewBuilder content: @escaping (T) -> Content) {
        self.items = items
        self._selection = selection
        self.swipes = swipes
        self.content = content
    }

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            stage(bottom: geo.safeAreaInsets.bottom)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func stage(bottom: CGFloat) -> some View {
        MBSlideStage(selection: selection, rank: { (t: T) -> Int in items.firstIndex(of: t) ?? 0 }) { (t: T) in
            content(t)
                .safeAreaPadding(.bottom, bottom)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("segment-page-\(items.firstIndex(of: t) ?? 0)")
        }
        .modifier(MBPagerSwipe(enabled: swipes,
                               canStep: { (forward: Bool) -> Bool in MBSlideDirection.step(items, from: selection, forward: forward) != nil },
                               onStep: { (forward: Bool) in
            guard let next = MBSlideDirection.step(items, from: selection, forward: forward) else { return }
            selection = next
        }))
        .environment(\.mbPagerGate, gate)
        .onChange(of: selection) { _, _ in MBHaptics.play(.select) }
        .ignoresSafeArea(edges: .bottom)
    }
}

private struct MBPagerSwipe: ViewModifier {
    let enabled: Bool
    let canStep: (Bool) -> Bool
    let onStep: (Bool) -> Void

    @ViewBuilder func body(content: Content) -> some View {
        if enabled {
            content.mbSectionSwipe(canStep: canStep, onStep: onStep)
        } else {
            content
        }
    }
}
