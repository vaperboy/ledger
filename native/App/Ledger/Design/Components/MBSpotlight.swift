import SwiftUI

struct MBSpotlightStep {
    var title: String
    var action: () -> Void
}

enum MBSpotlightArrow: Equatable {
    case up, down

    var degrees: Double { self == .down ? 90 : -90 }
    var reach: CGFloat { self == .down ? 1 : -1 }
}

struct MBSpotlight: View {
    var hole: CGRect?
    var visible: Bool
    var advice: String
    var primary: MBSpotlightStep?
    var skip: MBSpotlightStep?
    var help: CoachHelp
    var arrow: MBSpotlightArrow?
    var back: CGRect? = nil
    var low: Bool = false
    var dock: CGFloat? = nil
    var measured: (CGFloat) -> Void = { _ in }

    @Environment(\.mbMotion) private var motion
    @Environment(\.dynamicTypeSize) private var type
    @State private var breathe = false
    @State private var bubbleHeight: CGFloat = 96

    private let grow: CGFloat = 6
    private let halo: CGFloat = 16
    private let pointer: CGFloat = 36

    static func bubbleTop(hole: CGRect?, atBottom: Bool, bubble: CGFloat, top: CGFloat, height: CGFloat, gap: CGFloat) -> CGFloat {
        guard let hole, !atBottom, hole.minY > height * 0.7 else { return top }
        return max(top, hole.minY - gap - bubble)
    }

    static func topClear(of back: CGRect?, top: CGFloat, bubble: CGFloat, width: CGFloat) -> CGFloat {
        guard let back, back.maxX > 0, back.minX < width, back.maxY > top, back.minY < top + bubble else { return top }
        return back.maxY + MB.Space.xs
    }

    static func clipped(_ hole: CGRect, grow: CGFloat, to bounds: CGRect) -> CGRect? {
        let edges: [CGFloat] = [hole.origin.x, hole.origin.y, hole.size.width, hole.size.height]
        guard edges.allSatisfy(\.isFinite) else { return nil }
        let shown: CGRect = hole.insetBy(dx: -grow, dy: -grow).intersection(bounds)
        guard !shown.isNull, shown.width > 0, shown.height > 0 else { return nil }
        return shown
    }

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            let bounds: CGRect = CGRect(origin: .zero, size: geo.size).insetBy(dx: MB.Space.xs, dy: MB.Space.xs)
            let top: CGFloat = geo.safeAreaInsets.top > 0 ? MB.Space.s : MB.Space.xs
            let bottom: CGFloat = geo.size.height - MBTabBarMetrics.height - MB.Space.s
            let wanted: CGRect? = hole.flatMap { (r: CGRect) -> CGRect? in Self.clipped(r, grow: grow, to: bounds) }
            let tallest: CGFloat = max(MB.Space.touch, (bottom - top) / 2)
            let shown: CGFloat = min(bubbleHeight, tallest)
            let head: CGFloat = Self.topClear(of: back, top: top, bubble: shown, width: geo.size.width)
            let gap: CGFloat = halo + (help == .arrow ? pointer : 0)
            let place: CoachPlacement = CoachPlacement.fit(hole: wanted, bubble: shown, top: head, bottom: bottom, gap: gap)
            let lit: CGRect? = place.hole
            let atBottom: Bool = low || place.atBottom
            let y: CGFloat = dock ?? (lit != nil && atBottom ? max(head, bottom - shown)
                : Self.bubbleTop(hole: lit, atBottom: false, bubble: shown, top: head, height: geo.size.height, gap: gap))
            ZStack {
                if let lit { ZStack { light(lit, atBottom: atBottom) }.accessibilityHidden(true) }
                bubble(maxHeight: tallest)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.top, y)
            }
            .opacity(visible ? 1 : 0)
            .offset(y: visible || motion.reduceMotion ? 0 : -MB.Space.s)
            .animation(MBMotion.fade, value: visible)
            .animation(motion.reduceMotion ? nil : MBMotion.enter, value: lit)
            .animation(motion.reduceMotion ? nil : MBMotion.enter, value: y)
        }
        .allowsHitTesting(visible)
        .accessibilityHidden(true, isEnabled: !visible)
        .onChange(of: help, initial: true) { _, _ in restartBreathing() }
    }

    @ViewBuilder private func light(_ lit: CGRect, atBottom: Bool) -> some View {
        SpotlightHalo(hole: lit, spread: halo, radius: MB.Radius.card)
            .fill(MB.scrim.opacity(0.5), style: FillStyle(eoFill: true))
            .blur(radius: halo / 2)
            .allowsHitTesting(false)
        RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
            .strokeBorder(MB.brassHi, lineWidth: help == .glow ? 1.5 : 3)
            .shadow(color: MB.glowAction, radius: help == .glow ? 10 : 18)
            .brightness(breathe ? 0.15 : 0)
            .frame(width: lit.width, height: lit.height)
            .position(x: lit.midX, y: lit.midY)
            .allowsHitTesting(false)
        if help != .glow {
            RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
                .strokeBorder(MB.brassHi, lineWidth: 2)
                .frame(width: lit.width, height: lit.height)
                .scaleEffect(breathe ? 1.08 : 1)
                .opacity(breathe ? 0 : 0.8)
                .position(x: lit.midX, y: lit.midY)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        if help == .arrow {
            let toward: MBSpotlightArrow = atBottom ? .up : .down
            chevron(toward)
                .position(x: lit.midX, y: atBottom ? lit.maxY + pointer / 2 + MB.Space.xs : lit.minY - pointer / 2 - MB.Space.xs)
                .allowsHitTesting(false)
        }
    }

    private func chevron(_ toward: MBSpotlightArrow) -> some View {
        MBIconView(.chevron, size: MB.Icon.l, color: MB.brassHi)
            .rotationEffect(.degrees(toward.degrees))
            .offset(y: breathe && !motion.reduceMotion ? toward.reach * MB.Space.s : 0)
            .accessibilityHidden(true)
    }

    private func restartBreathing() {
        guard (help != .glow || arrow != nil), !motion.reduceMotion, MBAmbient.shared.loops else {
            withAnimation(MBMotion.fade) { breathe = false }
            return
        }
        withAnimation(MBMotion.breathe(MBMotion.pulseCalm)) { breathe = true }
    }

    private func bubble(maxHeight: CGFloat) -> some View {
        Group {
            if bubbleHeight <= maxHeight {
                words
            } else {
                ScrollView { words }.frame(height: maxHeight)
            }
        }
        .background {
            words.hidden()
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.height } action: { (h: CGFloat) in
                    bubbleHeight = h
                    measured(h)
                }
                .accessibilityHidden(true)
        }
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.ground))
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.chromeTop))
        .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.brassEdge, lineWidth: MB.Stroke.hair))
        .mbLift(.chrome)
        .padding(.horizontal, MB.Space.page)
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(advice)
        .accessibilityValue(help == .glow ? "" : "Highlighted")
        .accessibilityIdentifier("coach-bubble")
    }

    @ViewBuilder private var words: some View {
        if type.isAccessibilitySize {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(spacing: MB.Space.s) { sentence }
                HStack(spacing: MB.Space.m) { buttons }
            }
            .padding(.horizontal, MB.Space.l)
            .padding(.vertical, MB.Space.s)
        } else {
            HStack(spacing: MB.Space.m) {
                sentence
                buttons
            }
            .padding(.horizontal, MB.Space.l)
            .padding(.vertical, MB.Space.s)
            .frame(minHeight: MB.Space.touch)
        }
    }

    @ViewBuilder private var sentence: some View {
        if let arrow { chevron(arrow) }
        Text(advice)
            .mbText(.bodyStrong, color: MB.ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .id(advice)
            .transition(motion.reduceMotion ? .opacity : .opacity.combined(with: .offset(y: MB.Space.s)))
            .animation(MBMotion.fade, value: advice)
    }

    @ViewBuilder private var buttons: some View {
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
