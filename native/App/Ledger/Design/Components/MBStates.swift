import SwiftUI

/// Which line drawing an empty state shows; the three shared ones, or any icon.
enum MBEmptyDrawing: Equatable {
    case nothingYet, nothingFound, error
    case glyph(MBIcon)

    fileprivate var icon: MBIcon {
        switch self {
        case .nothingYet: return .emptyTray
        case .nothingFound: return .emptySearch
        case .error: return .brokenLink
        case .glyph(let icon): return icon
        }
    }

    fileprivate var size: CGFloat {
        if case .glyph = self { return 48 }
        return 80
    }
}

/// Remembers which screens have already drawn their empty state on, so the draw-on plays once per device.
enum MBEmptySeen {
    private static let key = "mb.emptySeen"

    static func contains(_ id: String) -> Bool {
        (UserDefaults.standard.stringArray(forKey: key) ?? []).contains(id)
    }

    static func mark(_ id: String) {
        var seen = UserDefaults.standard.stringArray(forKey: key) ?? []
        guard !seen.contains(id) else { return }
        seen.append(id)
        UserDefaults.standard.set(seen, forKey: key)
    }
}

/// A gold line drawing, one line of text and an optional action, for a screen with nothing to show.
struct MBEmptyState: View {
    enum Kind { case normal, error }

    let drawing: MBEmptyDrawing
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    var kind: Kind = .normal
    /// A screen id; when set, the drawing draws on only the first time that screen shows it.
    var seenKey: String? = nil

    @State private var drawn: CGFloat = 0
    @Environment(\.mbMotion) private var motion

    init(drawing: MBEmptyDrawing, title: String, actionTitle: String? = nil, action: (() -> Void)? = nil,
         kind: Kind = .normal, seenKey: String? = nil) {
        self.drawing = drawing
        self.title = title
        self.actionTitle = actionTitle
        self.action = action
        self.kind = kind
        self.seenKey = seenKey
    }

    static func nothingYet(title: String, actionTitle: String? = nil, action: (() -> Void)? = nil) -> MBEmptyState {
        MBEmptyState(drawing: .nothingYet, title: title, actionTitle: actionTitle, action: action)
    }

    static func nothingFound(title: String, actionTitle: String? = nil, action: (() -> Void)? = nil) -> MBEmptyState {
        MBEmptyState(drawing: .nothingFound, title: title, actionTitle: actionTitle, action: action)
    }

    static func error(title: String = "Something went wrong.", retry: @escaping () -> Void) -> MBEmptyState {
        MBEmptyState(drawing: .error, title: title, actionTitle: "Try again", action: retry, kind: .error)
    }

    private var tone: Color { kind == .error ? MB.loss.opacity(0.7) : MB.brass.opacity(0.7) }

    var body: some View {
        VStack(spacing: MB.Space.l) {
            drawingView
                .opacity(motion.reduceMotion ? drawn : 1)
                .frame(width: drawing.size, height: drawing.size)
                .frame(width: 120, height: 80)
                .accessibilityHidden(true)
            Text(title)
                .mbText(.body, color: MB.inkSoft)
                .multilineTextAlignment(.center)
                .lineLimit(2)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            }
        }
        .padding(MB.Space.xl)
        .frame(maxWidth: .infinity)
        .onAppear(perform: drawOn)
        .accessibilityElement(children: .contain)
    }

    /// Drawn glyphs are stroked on with a trim; an icon that is a system symbol fades in instead.
    @ViewBuilder private var drawingView: some View {
        if let path = drawing.icon.glyph {
            LedgerIcon(svg: path)
                .trim(from: 0, to: motion.reduceMotion ? 1 : drawn)
                .stroke(tone, style: StrokeStyle(lineWidth: MB.Stroke.icon, lineCap: .round, lineJoin: .round))
        } else {
            MBIconView(drawing.icon, size: drawing.size, color: tone)
                .opacity(drawn)
        }
    }

    private func drawOn() {
        if let seenKey, MBEmptySeen.contains(seenKey) {
            drawn = 1
            return
        }
        withAnimation(MBMotion.draw) { drawn = 1 }
        if let seenKey { MBEmptySeen.mark(seenKey) }
    }
}

/// The five card outlines a loading screen can show.
enum MBSkeletonKind {
    case hero, half, wide, strip, row

    fileprivate var height: CGFloat {
        switch self {
        case .hero: return 238
        case .half: return 140
        case .wide: return 168
        case .strip: return 64
        case .row: return 52
        }
    }
}

/// A card outline with the real card's blocks drawn as wells; a band of light crosses it while loading.
struct MBSkeletonCard: View {
    let kind: MBSkeletonKind

    @State private var phase: CGFloat = 0
    @State private var pulse = false
    @Environment(\.mbMotion) private var motion

    private var calm: Bool { motion.reduceMotion || motion.lowPower }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        blocks
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: kind.height - 2 * MB.Space.l)
            .opacity(calm ? (pulse ? 1 : 0.6) : 1)
            .mbCard(lift: .flat)
            .overlay {
                if !calm {
                    GeometryReader { geo in
                        LinearGradient(colors: [.clear, Color(hex: 0xFFFFFF, opacity: 0.06), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.4)
                            .offset(x: geo.size.width * (phase * 1.4 - 0.4))
                    }
                    .clipShape(shape)
                    .allowsHitTesting(false)
                }
            }
            .onAppear {
                if calm {
                    withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { pulse = true }
                } else {
                    withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) { phase = 1 }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading")
    }

    private func block(_ width: CGFloat? = nil, _ height: CGFloat, radius: CGFloat = MB.Radius.thumb) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(MB.well)
            .frame(width: width, height: height)
    }

    @ViewBuilder private var blocks: some View {
        switch kind {
        case .hero:
            VStack(alignment: .leading, spacing: MB.Space.m) {
                block(110, 14)
                block(190, 56, radius: MB.Radius.control)
                block(nil, 60, radius: MB.Radius.control)
                block(150, 12)
            }
        case .half:
            VStack(alignment: .leading, spacing: MB.Space.m) {
                block(90, 12)
                block(120, 32, radius: MB.Radius.control)
                Spacer(minLength: 0)
                block(nil, 10)
            }
        case .wide:
            VStack(alignment: .leading, spacing: MB.Space.m) {
                block(130, 14)
                block(nil, 70, radius: MB.Radius.control)
                block(180, 12)
            }
        case .strip:
            HStack(spacing: MB.Space.s) {
                ForEach(0..<3, id: \.self) { _ in block(nil, 32, radius: MB.Radius.control) }
            }
        case .row:
            HStack(spacing: MB.Space.m) {
                Circle().fill(MB.well).frame(width: 20, height: 20)
                VStack(alignment: .leading, spacing: 6) {
                    block(140, 8)
                    block(90, 8)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// A feature the player has not unlocked: the real card faded under a frost, with what it needs and how close they are.
struct MBLockedCard<Preview: View>: View {
    let title: String
    let requirement: String
    var progress: Double? = nil
    var progressText: String? = nil
    var onTap: () -> Void = {}
    let preview: Preview

    @State private var shakes = 0
    @Environment(\.mbMotion) private var motion

    private struct Frame {
        var x: CGFloat = 0
        var opacity = 1.0
    }

    init(title: String, requirement: String, progress: Double? = nil, progressText: String? = nil,
         onTap: @escaping () -> Void = {}, @ViewBuilder preview: () -> Preview) {
        self.title = title
        self.requirement = requirement
        self.progress = progress
        self.progressText = progressText
        self.onTap = onTap
        self.preview = preview()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        let reduce = motion.reduceMotion
        Button {
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
            shakes += 1
            onTap()
        } label: {
            ZStack {
                preview
                    .saturation(0)
                    .opacity(0.3)
                    .frame(maxWidth: .infinity)
                shape.fill(MB.cardBottom.opacity(0.72))
                VStack(spacing: MB.Space.s) {
                    MBIconView(.lock, size: 22, color: MB.brass)
                    Text(title).mbText(.name)
                    Text(requirement).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
                    if let progress {
                        MBRingGauge(value: progress, label: title, tone: .brass, size: .s28)
                    }
                    if let progressText {
                        Text(progressText).mbText(.micro, color: MB.inkFaint)
                    }
                }
                .padding(MB.Space.l)
            }
            .frame(maxWidth: .infinity, minHeight: 140)
            .mbCard(lift: .flat)
            .keyframeAnimator(initialValue: Frame(), trigger: shakes) { view, f in
                view.offset(x: f.x).opacity(f.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.x) {
                    LinearKeyframe(reduce ? 0 : 6, duration: 0.075)
                    LinearKeyframe(reduce ? 0 : -6, duration: 0.075)
                    LinearKeyframe(reduce ? 0 : 4, duration: 0.075)
                    LinearKeyframe(0, duration: 0.075)
                }
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(reduce ? 0.5 : 1, duration: 0.15)
                    LinearKeyframe(1, duration: 0.15)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
    }

    private var spoken: String {
        var parts = ["\(title), locked.", requirement]
        if let progressText { parts.append(progressText) }
        return parts.joined(separator: " ")
    }
}

extension MBLockedCard where Preview == EmptyView {
    init(title: String, requirement: String, progress: Double? = nil, progressText: String? = nil, onTap: @escaping () -> Void = {}) {
        self.init(title: title, requirement: requirement, progress: progress, progressText: progressText, onTap: onTap) { EmptyView() }
    }
}
