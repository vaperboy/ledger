import SwiftUI

struct MBSpotlight: View {
    var hole: CGRect?
    var advice: String
    var actionTitle: String?
    var idle: Bool
    var onAction: () -> Void = {}
    var onSkip: () -> Void

    @Environment(\.mbMotion) private var motion
    @State private var shown = false
    @State private var breathe = false

    private let grow: CGFloat = 6

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            if let hole {
                let upper: Bool = hole.midY < geo.size.height / 2
                let lit: CGRect = scaled(hole.insetBy(dx: -grow, dy: -grow))
                ZStack {
                    SpotlightScrim(hole: lit, radius: MB.Radius.card)
                        .fill(MB.scrim.opacity(0.7), style: FillStyle(eoFill: true))
                        .opacity(shown ? 1 : 0)
                        .animation(.easeOut(duration: 0.2), value: shown)
                        .allowsHitTesting(false)
                    RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
                        .strokeBorder(MB.brassHi, lineWidth: 1.5)
                        .shadow(color: MB.glowAction, radius: 10)
                        .brightness(breathe ? 0.15 : 0)
                        .frame(width: lit.width, height: lit.height)
                        .position(x: lit.midX, y: lit.midY)
                        .opacity(shown ? 1 : 0)
                        .allowsHitTesting(false)
                    capsule
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: upper ? .top : .bottom)
                        .padding(upper ? .top : .bottom, upper ? hole.maxY + grow + 12 : geo.size.height - hole.minY + grow + 12)
                        .opacity(shown ? 1 : 0)
                }
                .animation(MBMotion.enter, value: hole)
            }
        }
        .onAppear { withAnimation(MBMotion.enter) { shown = true } }
        .onDisappear { shown = false }
        .onChange(of: idle) { _, _ in restartBreathing() }
        .onChange(of: advice) { _, new in AccessibilityNotification.Announcement(new).post() }
    }

    private func scaled(_ r: CGRect) -> CGRect {
        let k: CGFloat = shown || motion.reduceMotion ? 1 : 1.3
        return CGRect(x: r.midX - r.width * k / 2, y: r.midY - r.height * k / 2, width: r.width * k, height: r.height * k)
    }

    private func restartBreathing() {
        guard idle, motion.decorates else {
            withAnimation(MBMotion.fade) { breathe = false }
            return
        }
        withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { breathe = true }
    }

    private var capsule: some View {
        HStack(spacing: MB.Space.gutter) {
            Text(advice)
                .mbText(.bodyStrong, color: MB.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .id(advice)
                .transition(.opacity)
                .animation(MBMotion.fade, value: advice)
            if let actionTitle, !actionTitle.isEmpty {
                Button(actionTitle) { MBHaptics.play(.tick); onAction() }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("coach-next")
            }
            Button("Skip") { MBHaptics.play(.tick); onSkip() }
                .buttonStyle(MBQuietButtonStyle(role: .cancel))
                .accessibilityIdentifier("coach-skip")
        }
        .padding(.horizontal, MB.Space.l)
        .padding(.vertical, MB.Space.s)
        .frame(minHeight: 44)
        .background(Capsule().fill(MB.chromeTop))
        .overlay(Capsule().strokeBorder(MB.brassEdge, lineWidth: MB.Stroke.hair))
        .mbLift(.chrome)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(advice)
    }
}

private struct SpotlightScrim: Shape {
    var hole: CGRect
    var radius: CGFloat

    var animatableData: CGRect {
        get { hole }
        set { hole = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path(rect)
        p.addRoundedRect(in: hole, cornerSize: CGSize(width: radius, height: radius), style: .continuous)
        return p
    }
}
