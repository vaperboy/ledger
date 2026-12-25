import SwiftUI
import UIKit

struct PhoneStatusBar: ViewModifier {
    @Environment(GameStore.self) private var store

    private var darkText: Bool {
        guard !LaunchState.shared.menuOpen, LaunchState.shared.phase == .done else { return false }
        let tab: AppTab = store.tab
        return PageChrome.darkStatusText(tab: tab, path: store.path(for: tab), mapShown: store.mapShown)
    }

    func body(content: Content) -> some View {
        content
            .environment(\.colorScheme, ColorScheme.dark)
            .background { WindowStyle(style: darkText ? .light : .dark).allowsHitTesting(false).accessibilityHidden(true) }
    }
}

private struct WindowStyle: UIViewRepresentable {
    var style: UIUserInterfaceStyle

    func makeUIView(context: Context) -> WindowStyleView { WindowStyleView() }

    func updateUIView(_ view: WindowStyleView, context: Context) { view.style = style }
}

final class WindowStyleView: UIView {
    var style: UIUserInterfaceStyle = .dark { didSet { apply() } }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        apply()
    }

    private func apply() {
        guard let window, window.overrideUserInterfaceStyle != style else { return }
        window.overrideUserInterfaceStyle = style
        window.rootViewController?.setNeedsStatusBarAppearanceUpdate()
    }
}
