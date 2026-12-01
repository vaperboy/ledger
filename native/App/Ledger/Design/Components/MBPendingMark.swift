import SwiftUI

private struct MBPendingMark: ViewModifier {
    let pending: Bool
    let label: String
    @State private var beat: Bool = false

    func body(content: Content) -> some View {
        content
            .opacity(pending ? 0.62 : 1)
            .allowsHitTesting(!pending)
            .overlay(alignment: .topTrailing) {
                if pending {
                    Circle().fill(MB.brassHi).frame(width: 6, height: 6)
                        .opacity(beat ? 1 : 0.45)
                        .padding(4)
                        .transition(.opacity)
                        .task {
                            guard MBMotionContext.shared.decorates else { return }
                            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { beat = true }
                        }
                }
            }
            .animation(MBMotion.resolved(.fade), value: pending)
            .accessibilityValue(pending ? label : "")
    }
}

private struct MBLivePulse<T: Equatable>: ViewModifier {
    let trigger: T
    @State private var lit: Bool = false

    func body(content: Content) -> some View {
        content
            .overlay {
                RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(MB.brass, lineWidth: 1)
                    .opacity(lit ? 0.9 : 0)
                    .allowsHitTesting(false)
            }
            .onChange(of: trigger) { _, _ in
                lit = true
                withAnimation(MBMotion.resolved(.flashOut)) { lit = false }
            }
    }
}

extension View {
    func mbPending(_ pending: Bool, label: String = "Sending") -> some View {
        modifier(MBPendingMark(pending: pending, label: label))
    }

    func mbLivePulse<T: Equatable>(_ trigger: T) -> some View {
        modifier(MBLivePulse(trigger: trigger))
    }
}
