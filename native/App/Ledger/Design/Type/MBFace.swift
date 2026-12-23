import SwiftUI

enum MBFaceRole { case title, body, figure }

private struct MBFaceModifier: ViewModifier {
    let size: CGFloat
    let weight: CGFloat
    let color: Color
    let role: MBFaceRole
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    private var family: MBFontFamily {
        switch role {
        case .title: return palette.fonts.title
        case .body: return palette.fonts.body
        case .figure: return palette.fonts.figure
        }
    }

    func body(content: Content) -> some View {
        content
            .font(MBFont.custom(size: size, weight: weight, figure: role == .figure, relativeTo: size >= 22 ? .title1 : .subheadline, type: type, family: family))
            .foregroundStyle(palette.ink(color, accent))
    }
}

extension View {
    func mbFace(_ size: CGFloat, _ weight: CGFloat, _ color: Color = MB.ink, _ role: MBFaceRole = .body) -> some View {
        modifier(MBFaceModifier(size: size, weight: weight, color: color, role: role))
    }
}
