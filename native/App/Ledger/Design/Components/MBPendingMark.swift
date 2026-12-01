import SwiftUI

private struct MBPendingModifier: ViewModifier {
    let pending: Bool
    let label: String
    @Environment(\.mbMotion) private var motion
    @State private var lit = false

    private var calm: Bool { motion.reduceMotion || motion.lowPower }

    func body(content: Content) -> some View {
        content
            .opacity(pending ? 0.62 : 1)
            .allowsHitTesting(!pending)
            .overlay(alignment: .topTrailing) {
                if pending {
                    Circle()
                        .fill(MB.brassHi)
                        .frame(width: 6, height: 6)
                        .opacity(calm ? 1 : (lit ? 1 : 0.35))
                        .padding(MB.Space.xs)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .animation(MBMotion.fade, value: pending)
            .onChange(of: pending, initial: true) { _, now in
                guard now, !calm else { lit = false; return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { lit = true }
            }
            .accessibilityValue(pending ? label : "")
    }
}

extension View {
    func mbPending(_ pending: Bool, label: String = "Sending") -> some View {
        modifier(MBPendingModifier(pending: pending, label: label))
    }
}
