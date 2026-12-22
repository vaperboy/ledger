import SwiftUI

struct MBGoldDust: View {
    enum Layer { case far, front }

    let layer: Layer
    var running: Bool = true


    init(layer: Layer, running: Bool = true) {
        self.layer = layer
        self.running = running
    }

    private static let reach: CGFloat = 12

    var body: some View {
        let still = !MBAmbient.shared.loops
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !running || still)) { timeline in
            let t = still ? 0 : timeline.date.timeIntervalSinceReferenceDate
            MBGoldDustField(layer: layer, reach: Self.reach)
                .padding(.horizontal, -Self.reach)
                .offset(x: drift(t))
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func drift(_ t: Double) -> CGFloat {
        let period = layer == .far ? 14.0 : 9.0
        let sign = layer == .far ? 1.0 : -1.0
        return CGFloat(sign * sin(2 * .pi * t / period)) * Self.reach
    }
}

private struct MBGoldDustField: View {
    let layer: MBGoldDust.Layer
    let reach: CGFloat

    private struct Speck { let x: Double, y: Double, r: Double, o: Double }

    private struct Model {
        let specks: [Speck]
        let discs: [Speck]
        let glints: [Speck]

        init(seed: UInt64) {
            var rng = SeededRandom(seed: seed)
            func make(_ n: Int, _ radius: ClosedRange<Double>, _ opacity: ClosedRange<Double>) -> [Speck] {
                (0..<n).map { _ in
                    Speck(x: Double.random(in: 0...1, using: &rng), y: Double.random(in: 0...1, using: &rng),
                          r: Double.random(in: radius, using: &rng), o: Double.random(in: opacity, using: &rng))
                }
            }
            specks = make(120, 0.7...1.7, 0.48...0.94)
            discs = make(11, 3.3...6.6, 0.06...0.16)
            glints = make(7, 3...7, 0.5...0.9)
        }
    }

    private static let far = Model(seed: 21)
    private static let front = Model(seed: 22)

    var body: some View {
        Canvas { context, size in
            var inner = context
            inner.translateBy(x: reach, y: 0)
            draw(inner, CGSize(width: size.width - reach * 2, height: size.height))
        } symbols: {
            Circle().fill(MB.brassHi).frame(width: 13, height: 13).blur(radius: 3).tag(0)
        }
    }

    private func draw(_ context: GraphicsContext, _ size: CGSize) {
        let model = layer == .far ? Self.far : Self.front
        for s in model.specks {
            let r = s.r
            let rect = CGRect(x: s.x * size.width - r, y: s.y * size.height - r, width: r * 2, height: r * 2)
            context.fill(Path(ellipseIn: rect), with: .color(MB.brassSpark.opacity(s.o)))
        }
        if let disc = context.resolveSymbol(id: 0) {
            for d in model.discs {
                var c = context
                c.opacity = d.o
                let side = d.r * 3
                c.draw(disc, in: CGRect(x: d.x * size.width - side / 2, y: d.y * size.height - side / 2, width: side, height: side))
            }
        }
        for g in model.glints {
            let cx = g.x * size.width
            let cy = g.y * size.height
            let a = g.r
            let b = g.r * 0.18
            var star = Path()
            star.move(to: CGPoint(x: cx, y: cy - a))
            star.addLine(to: CGPoint(x: cx + b, y: cy - b))
            star.addLine(to: CGPoint(x: cx + a, y: cy))
            star.addLine(to: CGPoint(x: cx + b, y: cy + b))
            star.addLine(to: CGPoint(x: cx, y: cy + a))
            star.addLine(to: CGPoint(x: cx - b, y: cy + b))
            star.addLine(to: CGPoint(x: cx - a, y: cy))
            star.addLine(to: CGPoint(x: cx - b, y: cy - b))
            star.closeSubpath()
            context.fill(star, with: .color(MB.brassSpark.opacity(g.o)))
        }
    }
}
