import SwiftUI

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
    func mbLift(_ lift: MBLift) -> some View {
        let s = lift.shadow
        return shadow(color: Color.black.opacity(s.opacity), radius: s.radius, x: 0, y: s.y)
    }
}
