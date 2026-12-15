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
    static let lockRatio: CGFloat = 1.5
    static let overscan: CGFloat = 2000
    static let minimumGap: CGFloat = 0.15
    static let velocityLimit: CGFloat = 24
    static let rubberStiffness: CGFloat = 0.55
    static let flingShare: CGFloat = 0.55
    static let flingFloor: CGFloat = 24

    static func commits(width: CGFloat, predicted: CGFloat, travel: CGFloat) -> Bool {
        guard travel > 0 else { return false }
        if abs(width) >= travel / 2 { return true }
        return abs(width) > flingFloor && abs(predicted) > travel * flingShare && (predicted < 0) == (width < 0)
    }

    static func band(_ drag: CGFloat, travel: CGFloat) -> CGFloat {
        guard travel > 0 else { return 0 }
        let stretch: CGFloat = travel * (1 - 1 / (abs(drag) / travel * rubberStiffness + 1))
        return drag < 0 ? -stretch : stretch
    }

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
