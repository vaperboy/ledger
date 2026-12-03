import SwiftUI

struct MBPager<T: Hashable, Content: View>: View {
    var items: [T]
    @Binding var selection: T
    var content: (T) -> Content

    @State private var position: T?
    @State private var gate = MBPagerGate()

    init(items: [T], selection: Binding<T>, @ViewBuilder content: @escaping (T) -> Content) {
        self.items = items
        self._selection = selection
        self.content = content
    }

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            pages(bottom: geo.safeAreaInsets.bottom)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea(edges: .bottom)
    }

    private func pages(bottom: CGFloat) -> some View {
        let cur: Int = items.firstIndex(of: selection) ?? 0
        return ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element) { (pair: (offset: Int, element: T)) in
                    let near: Bool = abs(pair.offset - cur) <= 1
                    Group {
                        if near {
                            content(pair.element)
                                .safeAreaPadding(.bottom, bottom)
                                .accessibilityElement(children: .contain)
                                .accessibilityIdentifier("segment-page-\(pair.offset)")
                        } else {
                            Color.clear
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                    .containerRelativeFrame(.horizontal)
                    .accessibilityHidden(pair.element != selection)
                    .id(pair.element)
                }
            }
            .scrollTargetLayout()
            .background { MBDirectionLock().frame(width: 0, height: 0) }
        }
        .scrollDisabled(gate.held)
        .environment(\.mbPagerGate, gate)
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $position)
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .onAppear { position = selection }
        .onChange(of: position) { _, new in
            if let new, new != selection { selection = new }
        }
        .onChange(of: selection) { _, new in
            MBHaptics.play(.select)
            if position != new { withAnimation(MBMotion.fade) { position = new } }
        }
        .ignoresSafeArea(edges: .bottom)
    }
}
