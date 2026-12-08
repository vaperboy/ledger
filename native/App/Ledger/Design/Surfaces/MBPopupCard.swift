import SwiftUI

private struct MBPopupCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous)
        content
            .padding(.vertical, MB.Space.l)
            .clipShape(shape)
            .background {
                shape.fill(MB.cardBottom).mbLift(.card)
            }
            .overlay(shape.strokeBorder(MB.cardHair, lineWidth: MB.Stroke.hair))
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.xl)
    }
}

extension View {
    func mbPopupCard() -> some View { modifier(MBPopupCardModifier()) }
}
