import SwiftUI

struct MBDockBackdrop: View {
    let height: CGFloat
    static let fade: CGFloat = 28

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.5), .init(color: .black, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
            LinearGradient(stops: [.init(color: MB.ground.opacity(0), location: 0), .init(color: MB.ground.opacity(0.88), location: 0.6),
                                   .init(color: MB.ground.opacity(0.94), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
        .frame(height: height + Self.fade)
        .frame(maxWidth: .infinity)
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    func mbBottomInset(_ amount: CGFloat = MB.Space.tabBarClearance) -> some View {
        contentMargins(.bottom, amount, for: .scrollContent)
    }
}
