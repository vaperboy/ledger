import SwiftUI

struct MBSpotlightStep {
    var title: String
    var action: () -> Void
}

@MainActor @Observable
final class MBSpotlightReserve {
    static let shared = MBSpotlightReserve()
    var height: CGFloat = 0
}

private struct MBSpotlightReserveModifier: ViewModifier {
    private let reserve = MBSpotlightReserve.shared

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: reserve.height).allowsHitTesting(false)
        }
        .animation(MBMotion.fade, value: reserve.height)
    }
}

extension View {
    func spotlightReserve() -> some View { modifier(MBSpotlightReserveModifier()) }
}

struct MBSpotlight: View {
    var hole: CGRect
    var advice: String
    var primary: MBSpotlightStep?
    var skip: MBSpotlightStep?
    var idle: Bool
    var docked: Bool

    @Environment(\.mbMotion) private var motion
    @State private var shown = false
    @State private var breathe = false

    private let grow: CGFloat = 6
    private let halo: CGFloat = 16
    private let gap: CGFloat = 10
    private let bubbleHeight: CGFloat = 72

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            let bounds: CGRect = CGRect(origin: .zero, size: geo.size).insetBy(dx: MB.Space.xs, dy: MB.Space.xs)
            let upper: Bool = hole.midY < geo.size.height / 2
            let lit: CGRect = scaled(hole.insetBy(dx: -grow, dy: -grow)).intersection(bounds)
            let dockInset: CGFloat = MBTabBarMetrics.height + MB.Space.s
            let atDock: Bool = docked && lit.maxY < geo.size.height - dockInset - bubbleHeight
            ZStack {
                SpotlightHalo(hole: lit, spread: halo, radius: MB.Radius.card)
                    .fill(MB.scrim.opacity(0.5), style: FillStyle(eoFill: true))
                    .blur(radius: halo / 2)
                    .opacity(shown ? 1 : 0)
                    .animation(MBMotion.timed(.easeOut, 0.2), value: shown)
                    .allowsHitTesting(false)
                RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
                    .strokeBorder(MB.brassHi, lineWidth: 1.5)
                    .shadow(color: MB.glowAction, radius: 10)
                    .brightness(breathe ? 0.15 : 0)
                    .frame(width: lit.width, height: lit.height)
                    .position(x: lit.midX, y: lit.midY)
                    .opacity(shown ? 1 : 0)
                    .allowsHitTesting(false)
                bubble
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: upper && !atDock ? .top : .bottom)
                    .padding(upper && !atDock ? .top : .bottom,
                             atDock ? dockInset : (upper ? lit.maxY + gap : geo.size.height - lit.minY + gap))
                    .opacity(shown ? 1 : 0)
            }
            .animation(MBMotion.enter, value: hole)
        }
        .onAppear {
            withAnimation(MBMotion.enter) { shown = true }
            MBSpotlightReserve.shared.height = docked ? MBTabBarMetrics.height + MB.Space.s + bubbleHeight + gap : 0
        }
        .onDisappear {
            shown = false
            MBSpotlightReserve.shared.height = 0
        }
        .onChange(of: idle) { _, _ in restartBreathing() }
        .onChange(of: advice) { _, new in AccessibilityNotification.Announcement(new).post() }
    }

    private func scaled(_ r: CGRect) -> CGRect {
        let k: CGFloat = shown || motion.reduceMotion ? 1 : 1.3
        return CGRect(x: r.midX - r.width * k / 2, y: r.midY - r.height * k / 2, width: r.width * k, height: r.height * k)
    }

    private func restartBreathing() {
        guard idle, MBAmbient.shared.loops else {
            withAnimation(MBMotion.fade) { breathe = false }
            return
        }
        withAnimation(MBMotion.breathe(1.6)) { breathe = true }
    }

    private var bubble: some View {
        HStack(spacing: MB.Space.m) {
            Text(advice)
                .mbText(.bodyStrong, color: MB.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(advice)
                .transition(.opacity)
                .animation(MBMotion.fade, value: advice)
            if let skip {
                Button(skip.title) { MBHaptics.play(.tick); skip.action() }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("coach-skip")
            }
            if let primary {
                Button(primary.title) { MBHaptics.play(.tick); primary.action() }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("coach-next")
            }
        }
        .padding(.horizontal, MB.Space.l)
        .padding(.vertical, MB.Space.s)
        .frame(minHeight: MB.Space.touch)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.ground))
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.chromeTop))
        .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.brassEdge, lineWidth: MB.Stroke.hair))
        .mbLift(.chrome)
        .padding(.horizontal, MB.Space.page)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(advice)
        .accessibilityIdentifier("coach-bubble")
    }
}

private struct SpotlightHalo: Shape {
    var hole: CGRect
    var spread: CGFloat
    var radius: CGFloat

    var animatableData: CGRect {
        get { hole }
        set { hole = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.addRoundedRect(in: hole.insetBy(dx: -spread, dy: -spread), cornerSize: CGSize(width: radius + spread, height: radius + spread), style: .continuous)
        p.addRoundedRect(in: hole, cornerSize: CGSize(width: radius, height: radius), style: .continuous)
        return p
    }
}
