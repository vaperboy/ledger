import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct OutsideScreen: ViewModifier {
    var palette: OutsidePalette

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(true)
            .swipeBackEnabled()
            .toolbar(.hidden, for: .navigationBar)
            .ledgerBackground()
            .environment(\.outsidePalette, palette)
            .environment(\.colorScheme, palette.isLight ? .light : .dark)
    }
}

extension View {
    func outsideScreen(_ palette: OutsidePalette) -> some View { modifier(OutsideScreen(palette: palette)) }
}

struct OutsideBack: View {
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var body: some View {
        RoundBackButton { dismiss() }
    }
}
