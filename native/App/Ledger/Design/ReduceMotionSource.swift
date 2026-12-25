import SwiftUI
import UIKit

private struct LedgerReduceMotionKey: EnvironmentKey {
    static let defaultValue: Bool = UIAccessibility.isReduceMotionEnabled
}

private struct LedgerSystemReduceMotionKey: EnvironmentKey {
    static let defaultValue: Bool = UIAccessibility.isReduceMotionEnabled
}

extension EnvironmentValues {
    var ledgerSystemReduceMotion: Bool {
        get { self[LedgerSystemReduceMotionKey.self] }
        set { self[LedgerSystemReduceMotionKey.self] = newValue }
    }

    var ledgerReduceMotion: Bool {
        get { self[LedgerReduceMotionKey.self] }
        set { self[LedgerReduceMotionKey.self] = newValue }
    }
}

struct ReduceMotionSource: ViewModifier {
    static let chosenKey = "ledger.reduceMotion"

    static func reduces(forced: Bool?, system: Bool, chosen: Bool) -> Bool { forced ?? (system || chosen) }

    @Environment(\.accessibilityReduceMotion) private var system
    @AppStorage(ReduceMotionSource.chosenKey) private var chosen = false

    private var reduces: Bool { Self.reduces(forced: TestHooks.shared.reduceMotion, system: system, chosen: chosen) }

    func body(content: Content) -> some View {
        content
            .environment(\.ledgerReduceMotion, reduces)
            .environment(\.ledgerSystemReduceMotion, system)
            .environment(\.mbMotion, MBMotionContext.shared)
            .environment(\.mbAmbient, MBAmbient.shared)
            .onChange(of: reduces, initial: true) { _, v in
                MBMotionContext.shared.reduceMotion = v
            }
    }
}
