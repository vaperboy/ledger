import SwiftUI
import UIKit

/// Slow light rays behind a moment card, drawn once and only rotated.
struct MBRays: View {
    var turning: Bool = true

    @Environment(\.mbMotion) private var motion

    init(turning: Bool = true) { self.turning = turning }

    /// 40 seeded wedges in a 700 pt circle, faded by a radial mask, rendered once.
    @MainActor static let picture: Image = {
        var rng = SeededRandom(seed: 9)
        let wedges: [(start: Double, width: Double, opacity: Double)] = (0..<40).map { _ in
            (Double.random(in: 0..<360, using: &rng), Double.random(in: 0.6...2.4, using: &rng), Double.random(in: 0.07...0.28, using: &rng))
        }
        let canvas = Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            for w in wedges {
                var p = Path()
                p.move(to: c)
                p.addArc(center: c, radius: 350, startAngle: .degrees(w.start), endAngle: .degrees(w.start + w.width), clockwise: false)
                p.closeSubpath()
                context.fill(p, with: .color(MB.brassHi.opacity(w.opacity)))
            }
        }
        .frame(width: 700, height: 700)
        .mask(RadialGradient(stops: [
            .init(color: .clear, location: 70 / 350),
            .init(color: .black, location: 190 / 350),
            .init(color: .black.opacity(0.35), location: 270 / 350),
            .init(color: .clear, location: 1),
        ], center: .center, startRadius: 0, endRadius: 350))
        let renderer = ImageRenderer(content: canvas)
        renderer.scale = UIScreen.main.scale
        return renderer.uiImage.map { Image(uiImage: $0) } ?? Image(uiImage: UIImage())
    }()

    var body: some View {
        let still = motion.reduceMotion || motion.lowPower
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !turning || still)) { timeline in
            let t = still ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Self.picture
                .resizable()
                .frame(width: 700, height: 700)
                .rotationEffect(.degrees(t / 140 * 360))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
