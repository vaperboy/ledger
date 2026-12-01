import SwiftUI

/// Keeps every visited main tab alive and cross-zooms between them, so a tab returns exactly as it was left.
struct MBTabHost<Content: View>: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.mbMotion) private var motion
    @State private var visited: Set<AppTab> = []
    @State private var outgoing: AppTab?
    @State private var incomingScale: CGFloat = 1
    @State private var outgoingScale: CGFloat = 1

    let content: (AppTab) -> Content

    init(@ViewBuilder content: @escaping (AppTab) -> Content) {
        self.content = content
    }

    var body: some View {
        ZStack {
            ForEach(AppTab.allCases.filter { visited.contains($0) || $0 == store.tab }) { (tab: AppTab) in
                let active = tab == store.tab
                content(tab)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .environment(\.markerPageActive, active)
                    .opacity(active ? 1 : 0)
                    .animation(MBMotion.tabContent, value: active)
                    .scaleEffect(scale(tab))
                    .allowsHitTesting(active)
                    .accessibilityHidden(!active)
                    .transformPreference(CoachAnchorKey.self) { (value: inout [CoachStop: Anchor<CGRect>]) in
                        if !active { value = [:] }
                    }
                    .zIndex(active ? 1 : 0)
            }
        }
        .background(Theme.page.ignoresSafeArea())
        .onAppear {
            visited.insert(store.tab)
            TabSwitchTimer.end(store.tab)
        }
        .onChange(of: store.tab) { (old: AppTab, new: AppTab) in
            visited.insert(new)
            guard !motion.reduceMotion else {
                DispatchQueue.main.async { TabSwitchTimer.end(new) }
                return
            }
            outgoing = old
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                incomingScale = 1.04
                outgoingScale = 1
            }
            withAnimation(MBMotion.tabContent) {
                incomingScale = 1
                outgoingScale = 0.96
            } completion: {
                outgoing = nil
                outgoingScale = 1
            }
            DispatchQueue.main.async { TabSwitchTimer.end(new) }
        }
    }

    private func scale(_ tab: AppTab) -> CGFloat {
        if tab == store.tab { return incomingScale }
        if tab == outgoing { return outgoingScale }
        return 1
    }
}
