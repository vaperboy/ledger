import SwiftUI

private struct MBCardModifier: ViewModifier {
    let radius: CGFloat
    let lift: MBLift
    let tint: Color?
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.mbTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(MB.Space.l)
            .clipShape(shape)
            .background {
                ZStack {
                    shape.fill(reduceTransparency ? MB.cardBottom : theme.cardFill)
                    if theme.cardStyle == .tinted { shape.fill(theme.accent.color.opacity(0.08)) }
                    if let tint { shape.fill(tint.opacity(0.08)) }
                }
                .mbLift(lift)
            }
            .overlay(shape.strokeBorder(theme.cardEdge, lineWidth: theme.cardStyle == .outlined ? MB.Stroke.rim : MB.Stroke.hair))
            .overlay {
                if contrast == .increased { shape.strokeBorder(MB.edgeHi, lineWidth: MB.Stroke.hair) }
            }
    }
}

private struct MBWellModifier: ViewModifier {
    let radius: CGFloat
    @Environment(\.mbTheme) private var theme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(.vertical, MB.Space.m)
            .padding(.horizontal, 14)
            .background(shape.fill(theme.wellFill))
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
