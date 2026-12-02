import SwiftUI

struct ConfettiPiece: Equatable {
    var angle: Double
    var speed: Double
    var width: Double
    var height: Double
    var spin: Double
    var palette: Int

    static func unit(_ i: Int, _ salt: Int) -> Double {
        let x: Double = sin(Double(i) * 12.9898 + Double(salt) * 78.233) * 43758.5453
        return x - x.rounded(.down)
    }

    static func make(count: Int) -> [ConfettiPiece] {
        var out: [ConfettiPiece] = []
        for i in 0..<max(0, count) {
            let angle: Double = (-160 + 140 * unit(i, 1)) * Double.pi / 180
            let piece = ConfettiPiece(angle: angle, speed: 150 + 190 * unit(i, 2), width: 5 + 4 * unit(i, 3), height: 3 + 4 * unit(i, 4),
                                      spin: (unit(i, 5) - 0.5) * 14, palette: i % 4)
            out.append(piece)
        }
        return out
    }

    func position(at t: Double) -> CGPoint {
        let drag: Double = 1 - exp(-3 * t)
        let x: Double = cos(angle) * speed * drag / 1.6
        let y: Double = sin(angle) * speed * drag / 1.6 + 260 * t * t
        return CGPoint(x: x, y: y)
    }

    static let duration: Double = 1.9

    static func opacity(at t: Double) -> Double {
        if t <= 1.1 { return 1 }
        return max(0, 1 - (t - 1.1) / (duration - 1.1))
    }
}

struct ConfettiBurst: View {
    var count: Int = 46
    var goldOnly: Bool = false
    var originFraction: CGFloat? = nil
    @State private var start: Date = Date()
    @State private var finished = false
    private let pieces: [ConfettiPiece]

    init(count: Int = 46, goldOnly: Bool = false, originFraction: CGFloat? = nil) {
        self.count = count
        self.goldOnly = goldOnly
        self.originFraction = originFraction
        self.pieces = ConfettiPiece.make(count: count)
    }

    var body: some View {
        Group {
            if !finished && !MBMotionContext.shared.lowPower {
                TimelineView(.animation) { timeline in
                    canvas(elapsed: MBMotion.elapsed(timeline.date, since: start))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            start = Date()
            await MBMotion.sleep(ConfettiPiece.duration + 0.1)
            finished = true
        }
    }

    private func canvas(elapsed: Double) -> some View {
        let list: [ConfettiPiece] = pieces
        let colors: [Color] = goldOnly ? [Theme.gold, Theme.goldDeep, Theme.gold, Theme.goldDeep] : [Theme.gold, Theme.goldDeep, Color.white, Theme.gain]
        let fraction: CGFloat? = originFraction
        return Canvas { (ctx: inout GraphicsContext, size: CGSize) in
            let origin = CGPoint(x: size.width / 2, y: fraction.map { $0 * size.height } ?? 24)
            for piece in list {
                ConfettiBurst.draw(piece, in: &ctx, origin: origin, t: elapsed, color: colors[piece.palette % colors.count])
            }
        }
    }

    private static func draw(_ piece: ConfettiPiece, in ctx: inout GraphicsContext, origin: CGPoint, t: Double, color: Color) {
        let alpha: Double = ConfettiPiece.opacity(at: t)
        if alpha <= 0 { return }
        let offset: CGPoint = piece.position(at: t)
        var c: GraphicsContext = ctx
        c.translateBy(x: origin.x + offset.x, y: origin.y + offset.y)
        c.rotate(by: Angle.radians(piece.spin * t))
        c.opacity = alpha
        let rect = CGRect(x: -piece.width / 2, y: -piece.height / 2, width: piece.width, height: piece.height)
        c.fill(Path(rect), with: GraphicsContext.Shading.color(color))
    }
}

extension View {
    func confettiBurst() -> some View { modifier(ConfettiBurstModifier()) }
}

private struct ConfettiBurstModifier: ViewModifier {
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlay {
            if !reduceMotion {
                ConfettiBurst().frame(width: 340, height: 300).offset(y: 126)
            }
        }
    }
}
