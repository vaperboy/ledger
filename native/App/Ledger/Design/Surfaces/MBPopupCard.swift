import SwiftUI

private struct MBPopupCardModifier: ViewModifier {
    @Environment(\.mbPalette) private var palette
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous)
        content
            .padding(.vertical, MB.Space.l)
            .clipShape(shape)
            .background {
                shape.fill(palette.isPhone ? palette.look.raised : (palette.player?.solid ?? MB.cardBottom)).mbLift(.card)
            }
            .overlay(shape.strokeBorder(MBInk(MB.cardHair), lineWidth: MB.Stroke.hair))
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.xl)
    }
}

extension View {
    func mbPopupCard() -> some View { modifier(MBPopupCardModifier()) }
}
