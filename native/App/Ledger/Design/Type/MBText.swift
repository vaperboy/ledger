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
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    private static let installCheck: Void = MBFont.checkInstalled()

    func body(content: Content) -> some View {
        _ = Self.installCheck
        let scaled = MBFont.scaledSize(role, type)
        let spacing = max(0, role.lineHeight * scaled / role.size - scaled * 1.26)
        return content
            .font(MBFont.font(role, type, family: palette.fonts.family(for: role)))
            .tracking(type.isAccessibilitySize ? 0 : role.tracking * scaled)
            .lineSpacing(spacing)
            .textCase(role == .overline ? .uppercase : nil)
            .foregroundStyle(palette.ink(color ?? role.defaultColor, accent))
            .modifier(MBTextFit(shrinks: role.isFigure, accessibilitySize: type.isAccessibilitySize, oneFigure: role == .dashFigure || role == .pageFigure))
    }
}

private struct MBTextFit: ViewModifier {
    let shrinks: Bool
    let accessibilitySize: Bool
    let oneFigure: Bool

    func body(content: Content) -> some View {
        if oneFigure {
            content.minimumScaleFactor(0.3).lineLimit(1)
        } else if accessibilitySize {
            content.minimumScaleFactor(1).lineLimit(nil)
        } else {
            content.minimumScaleFactor(shrinks ? 0.7 : 1)
        }
    }
}

extension View {
    func mbOneLine(shrinkTo scale: CGFloat = 0.8) -> some View {
        modifier(MBOneLine(scale: scale))
    }
}

private struct MBOneLine: ViewModifier {
    let scale: CGFloat
    @Environment(\.dynamicTypeSize) private var type

    @ViewBuilder
    func body(content: Content) -> some View {
        if type.isAccessibilitySize {
            content.lineLimit(nil).minimumScaleFactor(1).fixedSize(horizontal: false, vertical: true)
        } else {
            content.lineLimit(1).minimumScaleFactor(scale)
        }
    }
}
