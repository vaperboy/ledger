import SwiftUI

struct MBPrintGround: View {
    static let pitch: CGFloat = 26

    var body: some View {
        Canvas { (context: inout GraphicsContext, size: CGSize) in
            var lines = Path()
            var x: CGFloat = 0
            while x <= size.width {
                lines.move(to: CGPoint(x: x, y: 0))
                lines.addLine(to: CGPoint(x: x, y: size.height))
                x += Self.pitch
            }
            var y: CGFloat = 0
            while y <= size.height {
                lines.move(to: CGPoint(x: 0, y: y))
                lines.addLine(to: CGPoint(x: size.width, y: y))
                y += Self.pitch
            }
            context.stroke(lines, with: .color(MBPrintTone.grid), lineWidth: MB.Stroke.hair)
        }
        .background(MBAppLook.blueprint.ground)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    func mbMapShadow() -> some View {
        shadow(color: MBAppLook.land.ink.opacity(0.2), radius: MB.Space.snug, y: MB.Space.xxs)
    }

    func mbSheetShadow() -> some View {
        shadow(color: MBAppLook.land.ink.opacity(0.14), radius: MB.Space.m, y: -MB.Space.xs)
    }

    func mbPaperShadow() -> some View {
        shadow(color: MB.shadowInk.opacity(0.4), radius: MB.Space.xl, y: MB.Space.m)
    }
}
