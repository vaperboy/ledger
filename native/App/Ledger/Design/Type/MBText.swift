import SwiftUI

extension View {
    /// The one way text gets its font, tracking, line spacing, case and colour.
    func mbText(_ role: MBTextRole, color: Color? = nil) -> some View {
        modifier(MBTextModifier(role: role, color: color))
    }
}

private struct MBTextModifier: ViewModifier {
    let role: MBTextRole
    let color: Color?
    @Environment(\.dynamicTypeSize) private var type

    /// Runs the font-registration check once, on first use.
    private static let installCheck: Void = MBFont.checkInstalled()

    func body(content: Content) -> some View {
        _ = Self.installCheck
        let scaled = MBFont.scaledSize(role, type)
        let spacing = max(0, role.lineHeight * scaled / role.size - scaled * 1.26)
        return content
            .font(MBFont.font(role, type))
            .tracking(role.tracking * scaled)
            .lineSpacing(spacing)
            .textCase(role == .overline ? .uppercase : nil)
            .foregroundStyle(color ?? role.defaultColor)
            .minimumScaleFactor(0.7)
    }
}
