import SwiftUI

struct StoreShine: ViewModifier {
    var delay: Double = 0
    @Environment(\.mbMotion) private var motion
    @Environment(\.mbScrolling) private var scrolling
    @State private var raised = false

    func body(content: Content) -> some View {
        let live: Bool = motion.decorates && !scrolling
        content
            .overlay {
                if live {
                    TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { (tl: TimelineViewDefaultContext) in
                        sweep(at: tl.date.timeIntervalSinceReferenceDate + delay)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .offset(y: live && raised ? -MB.Space.xxs : 0)
            .onAppear {
                guard motion.decorates else { return }
                withAnimation(MBMotion.breathe(MBMotion.pulseSlow).delay(delay)) { raised = true }
            }
    }

    private func sweep(at time: Double) -> some View {
        let period: Double = 5
        let phase: Double = time.truncatingRemainder(dividingBy: period) / period
        let travel: Double = min(1, phase / 0.3)
        return Canvas { (ctx: inout GraphicsContext, size: CGSize) in
            guard phase < 0.3 else { return }
            let band: CGFloat = size.width * 0.3
            let lean: CGFloat = size.height * 0.2
            let x: CGFloat = -band + (size.width + band * 2) * CGFloat(travel)
            var path = Path()
            path.move(to: CGPoint(x: x + lean, y: 0))
            path.addLine(to: CGPoint(x: x + band + lean, y: 0))
            path.addLine(to: CGPoint(x: x + band, y: size.height))
            path.addLine(to: CGPoint(x: x, y: size.height))
            path.closeSubpath()
            ctx.fill(path, with: .linearGradient(Gradient(colors: [.clear, MB.glint.opacity(0.28), .clear]),
                                                 startPoint: CGPoint(x: x, y: 0), endPoint: CGPoint(x: x + band, y: 0)))
        }
    }
}

extension View {
    func storeShine(delay: Double = 0) -> some View { modifier(StoreShine(delay: delay)) }
}

struct StoreGoldCounter: View {
    private let session = StoreSession.shared
    @Environment(\.mbMotion) private var motion
    @State private var shown = StoreSession.shared.gold

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            MBIconView(.coin, size: 20, color: MB.brassHi)
            Text(shown, format: .number)
                .mbText(.bigFigure)
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(shown)))
            Text("gold").mbText(.caption, color: MB.inkSoft)
        }
        .onChange(of: session.gold) { _, new in withAnimation(motion.reduceMotion ? MBMotion.fade : MBMotion.roll) { shown = new } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StoreText.gold(session.gold))
        .accessibilityIdentifier("store-gold-counter")
    }
}
