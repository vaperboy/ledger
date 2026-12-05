import SwiftUI

private struct MBTabActiveKey: EnvironmentKey {
    static let defaultValue = true
}

private struct MBDockKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    var mbTabActive: Bool {
        get { self[MBTabActiveKey.self] }
        set { self[MBTabActiveKey.self] = newValue }
    }

    var mbDock: CGFloat {
        get { self[MBDockKey.self] }
        set { self[MBDockKey.self] = newValue }
    }
}

struct MBDockRoom: ViewModifier {
    @Environment(\.mbDock) private var dock

    func body(content: Content) -> some View {
        content.padding(.bottom, dock)
    }
}

struct MBTabLiveModifier: ViewModifier {
    @Environment(\.mbTabActive) private var active

    func body(content: Content) -> some View {
        content
            .allowsHitTesting(active)
            .accessibilityHidden(!active)
    }
}

extension View {
    func mbTabLive() -> some View { modifier(MBTabLiveModifier()) }
    func mbDockRoom() -> some View { modifier(MBDockRoom()) }
    func mbUndocked() -> some View { environment(\.mbDock, 0) }
}

struct MBTabHost<Content: View>: View {
    @Environment(GameStore.self) var store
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
                let parked = !active && tab != outgoing
                content(tab)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .opacity(active ? 1 : 0)
                    .animation(MBMotion.tabContent, value: active)
                    .scaleEffect(scale(tab))
                    .visualEffect { (view, proxy) in view.offset(x: parked ? -proxy.size.width * 2 : 0) }
                    .environment(\.mbTabActive, active)
                    .mbTabLive()
                    .transformPreference(CoachAnchorKey.self) { (value: inout [CoachStop: Anchor<CGRect>]) in
                        if !active { value = [:] }
                    }
                    .zIndex(active ? 1 : 0)
            }
        }
        .background(MB.ground.ignoresSafeArea())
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
