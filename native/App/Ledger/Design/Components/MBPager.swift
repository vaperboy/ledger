import SwiftUI

struct MBPager<T: Hashable, Content: View>: View {
    var items: [T]
    @Binding var selection: T
    var content: (T) -> Content

    init(items: [T], selection: Binding<T>, @ViewBuilder content: @escaping (T) -> Content) {
        self.items = items
        self._selection = selection
        self.content = content
    }

    var body: some View {
        let cur: Int = items.firstIndex(of: selection) ?? 0
        return TabView(selection: $selection) {
            ForEach(Array(items.enumerated()), id: \.element) { (pair: (offset: Int, element: T)) in
                let near: Bool = abs(pair.offset - cur) <= 1
                Group {
                    if near {
                        content(pair.element)
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("segment-page-\(pair.offset)")
                    } else {
                        Color.clear
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .accessibilityHidden(pair.element != selection)
                .tag(pair.element)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .animation(MBMotion.fade, value: selection)
        .onChange(of: selection) { _, _ in MBHaptics.play(.select) }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
