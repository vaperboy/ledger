import SwiftUI

private struct MBPaperKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var mbPaper: Bool {
        get { self[MBPaperKey.self] }
        set { self[MBPaperKey.self] = newValue }
    }
}

private struct MBPaperInkModifier: ViewModifier {
    @Environment(\.mbPalette) private var palette

    func body(content: Content) -> some View {
        content
            .foregroundStyle(palette.isPhone ? AnyShapeStyle(MB.ink) : AnyShapeStyle(.foreground))
            .environment(\.mbPalette, .game)
            .environment(\.colorScheme, .light)
            .environment(\.mbPaper, true)
    }
}

extension View {
    func mbPaperInk() -> some View { modifier(MBPaperInkModifier()) }
}
