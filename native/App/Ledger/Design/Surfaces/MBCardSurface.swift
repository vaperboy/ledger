import SwiftUI

private struct MBCardModifier: ViewModifier {
    let radius: CGFloat
    let lift: MBLift
    let tint: Color?
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.mbPaper) private var paper

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(MB.Space.l)
            .clipShape(shape)
            .background {
                ZStack {
                    MBCardFill(shape: shape)
                    if let tint { shape.fill(tint.opacity(paper ? 0.08 : MBCardGlass.tint)) }
                }
                .mbLift(lift)
            }
            .overlay { border(shape) }
            .overlay {
                if contrast == .increased { shape.strokeBorder(MB.edgeHi, lineWidth: MB.Stroke.hair) }
            }
    }

    @ViewBuilder private func border(_ shape: RoundedRectangle) -> some View {
        if paper {
            shape.strokeBorder(MB.cardHair, lineWidth: MB.Stroke.hair)
        } else {
            shape.strokeBorder(MBCardGlass.rim, lineWidth: MB.Stroke.hair)
        }
    }
}

private struct MBWellModifier: ViewModifier {
    let radius: CGFloat
    @Environment(\.mbPaper) private var paper

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(.vertical, MB.Space.m)
            .padding(.horizontal, 14)
            .background(shape.fill(paper ? MB.well : Color.white.opacity(MBCardGlass.insetWellFill)))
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
