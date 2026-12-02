import SwiftUI
import Simulation

struct ProMark: View {
    var feature: LockedFeature
    @Environment(Entitlements.self) private var ent
    @State private var sheenX: CGFloat = -1
    private static var shown = false

    var body: some View {
        if !ent.isUnlocked(feature) {
            HStack(spacing: MB.Space.xs) {
                MBIconView(.lock, size: 11, color: MB.brass)
                Text("Pro").mbText(.pill, color: MB.brass)
            }
            .padding(.horizontal, MB.Space.s)
            .frame(height: 22)
            .background(Capsule().fill(MB.brassWash))
            .overlay(Capsule().strokeBorder(MB.brassWashEdge, lineWidth: MB.Stroke.hair))
            .overlay {
                GeometryReader { geo in
                    LinearGradient(colors: [.clear, MB.sheen, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: geo.size.width * 0.5)
                        .offset(x: sheenX * geo.size.width)
                        .blendMode(.plusLighter)
                }
                .clipShape(Capsule())
                .allowsHitTesting(false)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Needs Ledger Pro")
            .task {
                guard !Self.shown, MBMotionContext.shared.decorates else { return }
                Self.shown = true
                withAnimation(MBMotion.timed(.easeInOut, 0.6)) { sheenX = 1.2 }
            }
        }
    }
}

extension Entitlements {
    func run(_ feature: LockedFeature, _ title: String? = nil, action: () -> Void) {
        if require(feature, title: title) { action() }
    }
}
