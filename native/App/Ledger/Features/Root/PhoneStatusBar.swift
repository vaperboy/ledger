import SwiftUI

struct PhoneStatusBar: ViewModifier {
    @Environment(GameStore.self) private var store

    private var darkText: Bool { store.tab == .phone && store.phonePath.look.isLight }

    func body(content: Content) -> some View {
        content
            .environment(\.colorScheme, ColorScheme.dark)
            .preferredColorScheme(darkText ? ColorScheme.light : ColorScheme.dark)
    }
}
