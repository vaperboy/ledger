import SwiftUI
import UIKit

private struct LedgerReduceMotionKey: EnvironmentKey {
    static let defaultValue: Bool = UIAccessibility.isReduceMotionEnabled
}

extension EnvironmentValues {
    var ledgerReduceMotion: Bool {
        get { self[LedgerReduceMotionKey.self] }
        set { self[LedgerReduceMotionKey.self] = newValue }
    }
}

/// The Reduce Motion value every view reads: the system setting, unless a test or the gallery forces it.
struct ReduceMotionSource: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var system

    func body(content: Content) -> some View {
        content
            .environment(\.ledgerReduceMotion, TestHooks.shared.reduceMotion ?? system)
            .environment(\.mbMotion, MBMotionContext.shared)
            .environment(\.mbAmbient, MBAmbient.shared)
            .onChange(of: TestHooks.shared.reduceMotion ?? system, initial: true) { _, v in
                MBMotionContext.shared.reduceMotion = v
            }
    }
}
