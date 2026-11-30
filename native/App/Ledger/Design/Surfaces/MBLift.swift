import SwiftUI

/// How far a surface floats above the ground; each case is one fixed shadow.
enum MBLift {
    case flat, card, chrome, action, stage

    fileprivate var shadow: (opacity: Double, radius: CGFloat, y: CGFloat) {
        switch self {
        case .flat: return (0, 0, 0)
        case .card: return (0.32, 32, 12)
        case .chrome: return (0.40, 24, 10)
        case .action: return (0.35, 26, 10)
        case .stage: return (0.70, 35, 34)
        }
    }
}

extension View {
    /// Draws the lift's shadow; apply it to a surface's background shape, never to its content.
    func mbLift(_ lift: MBLift) -> some View {
        let s = lift.shadow
        return shadow(color: Color.black.opacity(s.opacity), radius: s.radius, x: 0, y: s.y)
    }
}
