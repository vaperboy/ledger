import SwiftUI

/// The player's cash figure: amber when a bill had to wait, red below zero.
struct MBCashTint: ViewModifier {
    @Environment(MBEventCenter.self) private var center
    @Environment(\.mbMotion) private var motion
    let rest: Color

    private var color: Color {
        switch center.cashStage {
        case .ok: return rest
        case .low: return MB.caution
        case .critical: return MB.loss
        }
    }

    func body(content: Content) -> some View {
        content
            .foregroundStyle(color)
            .animation(MBMotion.resolved(MBMotion.Curve.flashIn, motion), value: center.cashStage)
    }
}

extension View {
    func mbCashTint(rest: Color) -> some View {
        modifier(MBCashTint(rest: rest))
    }
}
