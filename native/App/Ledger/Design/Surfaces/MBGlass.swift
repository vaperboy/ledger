import SwiftUI

private struct MBGlassModifier<S: Shape>: ViewModifier {
    let shape: S
    let tint: Color?
    let strong: Bool
    @Environment(\.mbPaper) private var paper
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    private var base: Color {
        if palette.isPhone { return strong ? palette.surface : palette.well }
        if paper { return strong ? MB.glassFillStrong : MB.glassFill }
        return strong ? MB.ground.opacity(MBCardGlass.insetStrongShade) : Color.white.opacity(MBCardGlass.insetGlassFill)
    }

    func body(content: Content) -> some View {
        content.background {
            ZStack {
                shape.fill(base)
                if let tint { shape.fill(palette.ink(tint, accent)) }
            }
        }
    }
}

extension View {
    func mbGlass<S: Shape>(_ shape: S, tint: Color? = nil, strong: Bool = false) -> some View {
        modifier(MBGlassModifier(shape: shape, tint: tint, strong: strong))
    }
}
