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
                withAnimation(MBMotion.breathe(2.6).delay(delay)) { raised = true }
            }
    }

    private func sweep(at time: Double) -> some View {
        let period: Double = 5
        let phase: Double = time.truncatingRemainder(dividingBy: period) / period
        let travel: Double = min(1, phase / 0.3)
        return GeometryReader { (geo: GeometryProxy) in
            LinearGradient(colors: [.clear, MB.glint.opacity(0.28), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: geo.size.width * 0.35)
                .rotationEffect(.degrees(12))
                .offset(x: -geo.size.width * 0.4 + geo.size.width * 1.5 * travel)
                .opacity(phase < 0.3 ? 1 : 0)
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
