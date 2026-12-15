import SwiftUI

@MainActor
final class MBSwipeClaim {
    var childActive = false
}

private struct MBSwipeParentKey: EnvironmentKey {
    static let defaultValue: MBSwipeClaim? = nil
}

extension EnvironmentValues {
    var mbSwipeParent: MBSwipeClaim? {
        get { self[MBSwipeParentKey.self] }
        set { self[MBSwipeParentKey.self] = newValue }
    }
}

enum MBSwipeRule {
    static let minimumDistance: CGFloat = 20
    static let commitDistance: CGFloat = 60
    static let dominance: CGFloat = 2

    static func forward(width: CGFloat, height: CGFloat) -> Bool? {
        guard abs(width) > commitDistance, abs(width) > abs(height) * dominance else { return nil }
        return width < 0
    }
}

@MainActor
private struct MBSectionSwipeModifier: ViewModifier {
    let canStep: (Bool) -> Bool
    let onStep: (Bool) -> Void

    @Environment(\.mbSwipeParent) private var parent
    @Environment(\.mbPagerGate) private var gate
    @State private var claim = MBSwipeClaim()
    @State private var blocked = false

    func body(content: Content) -> some View {
        content
            .environment(\.mbSwipeParent, claim)
            .simultaneousGesture(
                DragGesture(minimumDistance: MBSwipeRule.minimumDistance)
                    .onChanged { (drag: DragGesture.Value) in
                        if gate?.held == true { blocked = true }
                        if abs(drag.translation.width) > abs(drag.translation.height), canStep(drag.translation.width < 0) {
                            parent?.childActive = true
                        }
                    }
                    .onEnded { (drag: DragGesture.Value) in
                        let swallowed: Bool = blocked || claim.childActive
                        blocked = false
                        claim.childActive = false
                        guard !swallowed, let forward = MBSwipeRule.forward(width: drag.translation.width, height: drag.translation.height) else { return }
                        onStep(forward)
                    }
            )
    }
}

extension View {
    func mbSectionSwipe(canStep: @escaping (Bool) -> Bool = { (_: Bool) -> Bool in true }, onStep: @escaping (Bool) -> Void) -> some View {
        modifier(MBSectionSwipeModifier(canStep: canStep, onStep: onStep))
    }
}
