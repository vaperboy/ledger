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

private struct MBPaperCardModifier: ViewModifier {
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(MB.Space.l)
            .background(shape.fill(MB.paper))
            .overlay(shape.strokeBorder(MB.paperEdge, lineWidth: MB.Stroke.hair))
            .clipShape(shape)
            .mbPaperInk()
    }
}

extension View {
    func mbPaperInk() -> some View { modifier(MBPaperInkModifier()) }

    func mbPaperCard(radius: CGFloat = MB.Radius.card) -> some View { modifier(MBPaperCardModifier(radius: radius)) }
}
