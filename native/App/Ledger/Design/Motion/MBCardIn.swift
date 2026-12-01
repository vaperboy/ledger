import SwiftUI

private struct MBCardIn: ViewModifier {
    let shown: Bool
    let delay: Double
    @Environment(\.mbMotion) private var motion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || motion.reduceMotion ? 0 : 24)
            .scaleEffect(shown || motion.reduceMotion ? 1 : 0.96)
            .animation(motion.reduceMotion ? MBMotion.fade : MBMotion.enter.delay(delay), value: shown)
    }
}

extension View {
    func cardIn(shown: Bool, delay: Double = 0) -> some View {
        modifier(MBCardIn(shown: shown, delay: delay))
    }
}
