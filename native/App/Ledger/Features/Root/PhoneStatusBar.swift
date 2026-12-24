import SwiftUI

struct PhoneStatusBar: ViewModifier {
    @Environment(GameStore.self) private var store
    @ObservedObject private var season = SeasonModel.shared

    private var darkText: Bool {
        guard !LaunchState.shared.menuOpen, LaunchState.shared.phase == .done else { return false }
        let tab: AppTab = store.tab
        return PageChrome.darkStatusText(tab: tab, path: store.path(for: tab), ownLight: !PlayerLook.current(store).isDark)
    }

    func body(content: Content) -> some View {
        content
            .environment(\.colorScheme, ColorScheme.dark)
            .preferredColorScheme(darkText ? ColorScheme.light : ColorScheme.dark)
    }
}
