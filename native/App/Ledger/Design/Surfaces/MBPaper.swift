import SwiftUI

private struct MBPaperKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var mbPaper: Bool {
        get { self[MBPaperKey.self] }
        set { self[MBPaperKey.self] = newValue }
    }
}

private struct MBPaperInkModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .environment(\.colorScheme, .light)
            .environment(\.mbPaper, true)
    }
}

extension View {
    func mbPaperInk() -> some View { modifier(MBPaperInkModifier()) }
}
