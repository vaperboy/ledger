import SwiftUI

private struct InboxArrive: ViewModifier {
    let index: Int
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .offset(y: shown || reduceMotion ? 0 : -MB.Space.page)
            .opacity(shown ? 1 : 0)
            .onAppear {
                let wait: Double = reduceMotion ? 0 : Double(min(index, 6)) * MBMotion.quick / 3
                withAnimation(reduceMotion ? MBMotion.fade : MBMotion.enter.delay(wait)) { shown = true }
            }
    }
}

extension View {
    func inboxArrive(_ index: Int) -> some View { modifier(InboxArrive(index: index)) }
}
