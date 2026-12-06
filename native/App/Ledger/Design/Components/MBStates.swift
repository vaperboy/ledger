import SwiftUI

@MainActor
enum MBEmptySeen {
    static let key = "mb.emptySeen"

    private static var seen: [String] {
        (UserDefaults.standard.string(forKey: key) ?? "").split(separator: ",").map(String.init)
    }

    static func isFirst(_ icon: MBIcon) -> Bool {
        MBIcon.emptyDrawings.contains(icon) && !seen.contains(icon.rawValue)
    }

    static func mark(_ icon: MBIcon) {
        var list = seen
        guard !list.contains(icon.rawValue) else { return }
        list.append(icon.rawValue)
        UserDefaults.standard.set(list.joined(separator: ","), forKey: key)
    }

    static func reset() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

struct MBEmptyState: View {
    enum Kind { case normal, error }

    let drawing: MBIcon
    let title: String
    let actionTitle: String?
    let action: (() -> Void)?
    let actionID: String?
    let kind: Kind

    @State private var drawn: CGFloat = 1
    @State private var textShown = true
    @State private var actionShown = true
    @State private var faded = false
    @Environment(\.mbMotion) private var motion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(drawing: MBIcon, title: String, actionTitle: String? = nil, action: (() -> Void)? = nil, actionID: String? = nil, kind: Kind = .normal) {
        self.drawing = drawing
        self.title = title
        self.actionTitle = actionTitle
        self.action = action
        self.actionID = actionID
        self.kind = kind
    }

    static func nothingYet(title: String, actionTitle: String? = nil, action: (() -> Void)? = nil) -> MBEmptyState {
        MBEmptyState(drawing: .emptyTray, title: title, actionTitle: actionTitle, action: action)
    }

    static func nothingFound(title: String, actionTitle: String? = nil, action: (() -> Void)? = nil) -> MBEmptyState {
        MBEmptyState(drawing: .emptySearch, title: title, actionTitle: actionTitle, action: action)
    }

    static func error(title: String = "Something went wrong.", retry: (() -> Void)?) -> MBEmptyState {
        MBEmptyState(drawing: .brokenLink, title: title, actionTitle: retry == nil ? nil : "Try again", action: retry, kind: .error)
    }

    private var tint: Color { kind == .error ? MB.loss.opacity(0.7) : MB.brass.opacity(0.7) }

    var body: some View {
        VStack(spacing: MB.Space.m) {
            MBGlyphShape(icon: drawing)
                .trim(from: 0, to: drawn)
                .stroke(tint, style: StrokeStyle(lineWidth: MB.Stroke.icon, lineCap: .round, lineJoin: .round))
                .frame(width: 120, height: 80)
                .opacity(faded ? 0 : 1)
                .accessibilityHidden(true)
            Text(title)
                .mbText(.body, color: MB.inkSoft)
                .multilineTextAlignment(.center)
                .lineLimit(dynamicTypeSize >= .accessibility1 ? 5 : 2)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(textShown ? 1 : 0)
                .offset(y: textShown || motion.reduceMotion ? 0 : 8)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .opacity(actionShown ? 1 : 0)
                    .offset(y: actionShown || motion.reduceMotion ? 0 : 8)
                    .accessibilityIdentifier(actionID ?? "")
            }
        }
        .padding(.vertical, MB.Space.xl)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .onAppear(perform: firstTime)
    }

    private func firstTime() {
        guard MBEmptySeen.isFirst(drawing) else { return }
        let icon = drawing
        var instant = Transaction()
        instant.disablesAnimations = true
        if motion.reduceMotion {
            withTransaction(instant) {
                faded = true
                textShown = false
                actionShown = false
            }
            withAnimation(MBMotion.fade) {
                faded = false
                textShown = true
                actionShown = true
            }
            MBEmptySeen.mark(icon)
            return
        }
        withTransaction(instant) {
            drawn = 0
            textShown = false
            actionShown = false
        }
        withAnimation(MBMotion.draw) { drawn = 1 }
        withAnimation(MBMotion.enter.delay(0.15)) { textShown = true }
        withAnimation(MBMotion.enter.delay(0.3)) { actionShown = true }
        MBEmptySeen.mark(icon)
    }
}

private extension MBGridItem.Kind {
    var skeletonHeight: CGFloat {
        switch self {
        case .hero: return 238
        case .half: return 140
        case .wide: return 168
        case .strip: return 64
        case .fit: return 52
        }
    }
}

struct MBSkeletonCard: View {
    let kind: MBGridItem.Kind
    let height: CGFloat

    init(kind: MBGridItem.Kind, height: CGFloat? = nil) {
        self.kind = kind
        self.height = height ?? kind.skeletonHeight
    }

    @State private var phase: CGFloat = 0
    @State private var pulse = false
    @Environment(\.mbMotion) private var motion

    private var calm: Bool { motion.reduceMotion || motion.lowPower }
    private var still: Bool { TestHooks.shared.calm }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        blocks
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: max(0, height - 2 * MB.Space.l))
            .opacity(calm ? (pulse ? 1 : 0.6) : 1)
            .mbCard(lift: .flat)
            .overlay {
                if !calm && !still {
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
                if still {
                    pulse = true
                } else if calm {
                    withAnimation(MBMotion.breathe(0.7)) { pulse = true }
                } else {
                    withAnimation(MBMotion.cycle(1.4)) { phase = 1 }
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
        case .fit:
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
