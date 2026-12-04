import SwiftUI

private struct MBCardModifier: ViewModifier {
    let radius: CGFloat
    let lift: MBLift
    let tint: Color?
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(MB.Space.l)
            .clipShape(shape)
            .background {
                ZStack {
                    shape.fill(reduceTransparency ? MB.cardBottom : MB.cardFill)
                    if let tint { shape.fill(tint.opacity(0.08)) }
                }
                .mbLift(lift)
            }
            .overlay(shape.strokeBorder(MB.cardHair, lineWidth: MB.Stroke.hair))
            .overlay {
                if contrast == .increased { shape.strokeBorder(MB.edgeHi, lineWidth: MB.Stroke.hair) }
            }
    }
}

private struct MBWellModifier: ViewModifier {
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(.vertical, MB.Space.m)
            .padding(.horizontal, 14)
            .background(shape.fill(MB.well))
            .overlay(shape.strokeBorder(MB.hairFaint, lineWidth: 1))
    }
}

extension View {
    func mbCard(radius: CGFloat = MB.Radius.card, lift: MBLift = .card, tint: Color? = nil) -> some View {
        modifier(MBCardModifier(radius: radius, lift: lift, tint: tint))
    }

    func mbWell(radius: CGFloat = MB.Radius.well) -> some View {
        modifier(MBWellModifier(radius: radius))
    }
}
