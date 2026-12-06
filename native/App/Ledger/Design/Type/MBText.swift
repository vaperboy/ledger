import SwiftUI

extension View {
    func mbText(_ role: MBTextRole, color: Color? = nil) -> some View {
        modifier(MBTextModifier(role: role, color: color))
    }
}

private struct MBTextModifier: ViewModifier {
    let role: MBTextRole
    let color: Color?
    @Environment(\.dynamicTypeSize) private var type

    private static let installCheck: Void = MBFont.checkInstalled()

    func body(content: Content) -> some View {
        _ = Self.installCheck
        let scaled = MBFont.scaledSize(role, type)
        let spacing = max(0, role.lineHeight * scaled / role.size - scaled * 1.26)
        return content
            .font(MBFont.font(role, type))
            .tracking(type.isAccessibilitySize ? 0 : role.tracking * scaled)
            .lineSpacing(spacing)
            .textCase(role == .overline ? .uppercase : nil)
            .foregroundStyle(color ?? role.defaultColor)
            .modifier(MBTextFit(shrinks: role.isFigure, accessibilitySize: type.isAccessibilitySize))
    }
}

private struct MBTextFit: ViewModifier {
    let shrinks: Bool
    let accessibilitySize: Bool

    func body(content: Content) -> some View {
        if accessibilitySize {
            content.minimumScaleFactor(1).lineLimit(nil)
        } else {
            content.minimumScaleFactor(shrinks ? 0.7 : 1)
        }
    }
}
