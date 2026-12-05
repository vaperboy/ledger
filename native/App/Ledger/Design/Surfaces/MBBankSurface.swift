import SwiftUI

private struct MBGuilloche: View {
    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width * 0.7, y: size.height * 0.4)
            for i in 1...18 {
                let k = CGFloat(i) / 18
                let rect = CGRect(x: center.x - size.width * 0.9 * k, y: center.y - size.height * 0.75 * k,
                                  width: size.width * 1.8 * k, height: size.height * 1.5 * k)
                context.stroke(Path(ellipseIn: rect), with: .color(MB.brassHi.opacity(0.05)), lineWidth: 0.6)
            }
        }
        .drawingGroup()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct MBBankSurfaceModifier: ViewModifier {
    let radius: CGFloat
    let gradient: LinearGradient
    let picture: MBArtKey?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                ZStack {
                    if let picture {
                        MBArt(picture)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .clipShape(shape)
                    } else {
                        shape.fill(gradient)
                    }
                    shape.fill(MB.groundDeep.opacity(0.35))
                    MBGuilloche().clipShape(shape)
                    shape.fill(LinearGradient(colors: [.clear, MB.groundDeep.opacity(0.5)], startPoint: UnitPoint(x: 0.5, y: 0.55), endPoint: .bottom))
                }
                .mbLift(.card)
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(stops: [
                        .init(color: MB.brassSpark.opacity(0.5), location: 0),
                        .init(color: MB.brassSpark.opacity(0.08), location: 0.5),
                        .init(color: MB.brassSpark.opacity(0.24), location: 1)
                    ], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1
                )
                .allowsHitTesting(false)
            }
    }
}

extension View {
    func mbBankSurface(radius: CGFloat, gradient: LinearGradient = MB.bankGold, picture: MBArtKey? = nil) -> some View {
        modifier(MBBankSurfaceModifier(radius: radius, gradient: gradient, picture: picture))
    }
}
