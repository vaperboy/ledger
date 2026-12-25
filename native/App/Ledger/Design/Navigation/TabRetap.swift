import SwiftUI

private struct ClosesOnRetap: ViewModifier {
    let tab: AppTab
    let close: () -> Void
    @Environment(GameStore.self) private var store

    func body(content: Content) -> some View {
        content.onChange(of: store.retap(tab)) { _, _ in close() }
    }
}

extension View {
    func closesOnRetap(of tab: AppTab, _ close: @escaping () -> Void) -> some View {
        modifier(ClosesOnRetap(tab: tab, close: close))
    }
}
