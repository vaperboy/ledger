import SwiftUI
import UIKit

enum MBGlassEdge: String { case gold, alarm }

/// Renders each card size's blurred edge glow once and keeps it, so no blur is drawn per frame.
@MainActor
final class MBGlassCache {
    static let shared = MBGlassCache()
    static let margin: CGFloat = 24

    private var images: [String: Image] = [:]

    func image(size: CGSize, edge: MBGlassEdge) -> Image? {
        guard size.width > 1, size.height > 1 else { return nil }
        let key = "\(Int(size.width))x\(Int(size.height))|\(edge.rawValue)"
        if let hit = images[key] { return hit }
        let m = Self.margin
        let shape = RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous)
        let glow: Color = edge == .gold ? MB.glowEdge : MB.alarmGlow
        let picture = shape.strokeBorder(glow, lineWidth: 1.5)
            .frame(width: size.width, height: size.height)
            .blur(radius: 8)
            .frame(width: size.width + 2 * m, height: size.height + 2 * m)
        let renderer = ImageRenderer(content: picture)
        renderer.scale = UIScreen.main.scale
        guard let ui = renderer.uiImage else { return nil }
        let image = Image(uiImage: ui)
        images[key] = image
        return image
    }
}

private struct MBGlassCardModifier: ViewModifier {
    let edge: MBGlassEdge
    let glow: Bool
    @State private var glowImage: Image?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous)
        content
            .clipShape(shape)
            .background { Color.clear.mbGlass(shape, tint: MB.glassTop, strong: true).mbLift(.stage) }
            .overlay { stroke(shape) }
            .overlay {
                if glow, let glowImage {
                    glowImage
                        .resizable()
                        .padding(-MBGlassCache.margin)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { size in
                guard glow else { return }
                glowImage = MBGlassCache.shared.image(size: size, edge: edge)
            }
    }

    @ViewBuilder private func stroke(_ shape: RoundedRectangle) -> some View {
        switch edge {
        case .alarm:
            shape.strokeBorder(MB.alarmEdge, lineWidth: 1.5)
        case .gold:
            if glow { shape.strokeBorder(MB.brass, lineWidth: 1.5) } else { shape.strokeBorder(MB.cardEdge, lineWidth: 1.5) }
        }
    }
}

extension View {
    /// The black glass card of a moment, alarm, morning card or receipt; its edge carries the screen's one glow.
    func mbGlassCard(edge: MBGlassEdge = .gold, glow: Bool = true) -> some View {
        modifier(MBGlassCardModifier(edge: edge, glow: glow))
    }
}
