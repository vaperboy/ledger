import SwiftUI

private struct MBCardModifier: ViewModifier {
    let radius: CGFloat
    let lift: MBLift
    let tint: Color?
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.mbPaper) private var paper
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: palette.isPhone && radius == MB.Radius.card ? palette.look.radii.card : radius, style: .continuous)
        content
            .padding(palette.isPhone ? MB.Space.page : MB.Space.l)
            .clipShape(shape)
            .background {
                ZStack {
                    MBCardFill(shape: shape)
                    if let tint { shape.fill(palette.ink(tint, accent).opacity(paper ? 0.08 : MBCardGlass.tint)) }
                }
                .modifier(MBCardShadow(lift: lift))
            }
            .overlay { border(shape) }
            .overlay {
                if contrast == .increased { shape.strokeBorder(MB.edgeHi, lineWidth: MB.Stroke.hair) }
            }
    }

    @ViewBuilder private func border(_ shape: RoundedRectangle) -> some View {
        if palette.isPhone {
            shape.strokeBorder(palette.look.bordered ? palette.look.edge : Color.clear, lineWidth: MB.Stroke.hair)
        } else if paper || palette.player != nil {
            shape.strokeBorder(MBInk(MB.cardHair), lineWidth: MB.Stroke.hair)
        } else {
            shape.strokeBorder(MBCardGlass.rim, lineWidth: MB.Stroke.hair)
        }
    }
}

private struct MBCardShadow: ViewModifier {
    let lift: MBLift
    @Environment(\.mbPalette) private var palette

    @ViewBuilder func body(content: Content) -> some View {
        if palette.isPhone {
            content.mbDrop(lift == .flat ? 0 : palette.look.shadow, radius: MBPhoneGlass.shadowRadius, y: MBPhoneGlass.shadowDrop)
        } else {
            content.mbLift(lift)
        }
    }
}

private struct MBWellModifier: ViewModifier {
    let radius: CGFloat
    var insets = EdgeInsets()
    @Environment(\.mbPaper) private var paper
    @Environment(\.mbPalette) private var palette

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(insets)
            .background(shape.fill(palette.isPhone || palette.player != nil ? palette.well : (paper ? MB.well : Color.white.opacity(MBCardGlass.insetWellFill))))
            .overlay(shape.strokeBorder(palette.isPhone || palette.player != nil ? palette.hair : MB.hairFaint, lineWidth: 1))
    }
}

extension View {
    func mbCard(radius: CGFloat = MB.Radius.card, lift: MBLift = .card, tint: Color? = nil) -> some View {
        modifier(MBCardModifier(radius: radius, lift: lift, tint: tint))
    }

    func mbSlotWell(radius: CGFloat) -> some View {
        frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(MB.well))
    }

    func mbWell(radius: CGFloat = MB.Radius.well) -> some View {
        modifier(MBWellModifier(radius: radius, insets: EdgeInsets(top: MB.Space.m, leading: MB.Space.l, bottom: MB.Space.m, trailing: MB.Space.l)))
    }

    func mbFixedWell(radius: CGFloat = MB.Radius.well) -> some View {
        modifier(MBWellModifier(radius: radius))
    }
}
