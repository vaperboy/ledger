import SwiftUI

struct MBTextScrim: View {
    static let strong: Double = 0.80
    static let mid: Double = 0.55
    static let fade: CGFloat = 48

    var edge: Edge = .top
    var fade: CGFloat = MBTextScrim.fade

    private var start: UnitPoint {
        switch edge {
        case .top: return .top
        case .bottom: return .bottom
        case .leading: return .leading
        case .trailing: return .trailing
        }
    }

    private var end: UnitPoint { UnitPoint(x: 1 - start.x, y: 1 - start.y) }

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            let length: CGFloat = max(1, edge == .top || edge == .bottom ? g.size.height : g.size.width)
            let solid: CGFloat = max(0, length - fade) / length
            LinearGradient(stops: [.init(color: MB.ground.opacity(Self.strong), location: 0),
                                   .init(color: MB.ground.opacity(Self.strong), location: solid),
                                   .init(color: MB.ground.opacity(Self.mid), location: solid + (1 - solid) * 0.6),
                                   .init(color: MB.ground.opacity(0), location: 1)],
                           startPoint: start, endPoint: end)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    func mbPictureText() -> some View {
        shadow(color: MB.shadowInk.opacity(0.6), radius: 1.5, x: 0, y: 1)
    }
}
