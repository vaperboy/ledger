import SwiftUI

enum MBFaceRole { case title, body, figure }

enum MBFaceRamp {
    static func fitted(_ size: CGFloat) -> CGFloat {
        switch size {
        case ..<16: return min(size, MBTextRole.screenTitle.size)
        case ..<19: return MBTextRole.screenTitle.size
        case ..<22: return MBTextRole.momentTitle.size
        case ..<26: return MBTextRole.heroFigure.size
        case ..<32: return MBTextRole.displayFigure.size
        case ..<44: return MBTextRole.dashFigure.size
        default: return MBTextRole.pageFigure.size
        }
    }
}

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
        let drawn: CGFloat = MBFaceRamp.fitted(size)
        return content
            .font(MBFont.custom(size: drawn, weight: weight, figure: role == .figure, relativeTo: drawn >= 20 ? .title1 : .subheadline, type: type, family: family))
            .foregroundStyle(palette.ink(color, accent))
    }
}

extension View {
    func mbFace(_ size: CGFloat, _ weight: CGFloat, _ color: Color = MB.ink, _ role: MBFaceRole = .body) -> some View {
        modifier(MBFaceModifier(size: size, weight: weight, color: color, role: role))
    }
}
