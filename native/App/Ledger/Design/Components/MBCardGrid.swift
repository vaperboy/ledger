import SwiftUI
import Observation

struct MBGridItem: Identifiable, Equatable, Sendable {
    enum Span: Sendable { case full, half }
    enum Kind: Sendable { case hero, half, wide, strip, fit }

    let id: String
    var span: Span
    var kind: Kind
    var priority: Int
}

extension MBGridItem.Kind {
    var skeleton: MBSkeletonKind {
        switch self {
        case .hero: return .hero
        case .half: return .half
        case .wide: return .wide
        case .strip: return .strip
        case .fit: return .row
        }
    }
}

private struct MBGridItemKey: LayoutValueKey {
    static let defaultValue: MBGridItem? = nil
}

struct MBGridLayout: Layout {
    var oneColumn: Bool = false

    static func frames(for items: [MBGridItem], width: CGFloat, oneColumn: Bool, fitHeights: [CGFloat] = []) -> [CGRect] {
        let gutter = MB.Space.gutter
        let column = (width - gutter) / 2
        var frames: [CGRect] = []
        var y: CGFloat = 0
        var index = 0

        func fit(_ i: Int) -> CGFloat { i < fitHeights.count ? fitHeights[i] : 0 }

        while index < items.count {
            let item = items[index]
            if oneColumn {
                frames.append(CGRect(x: 0, y: y, width: width, height: fit(index)))
                y += fit(index) + gutter
                index += 1
                continue
            }
            switch item.kind {
            case .half:
                if index + 1 < items.count, items[index + 1].kind == .half {
                    frames.append(CGRect(x: 0, y: y, width: column, height: 124))
                    frames.append(CGRect(x: column + gutter, y: y, width: column, height: 124))
                    index += 2
                } else {
                    frames.append(CGRect(x: 0, y: y, width: width, height: 124))
                    index += 1
                }
                y += 124 + gutter
            case .hero:
                frames.append(CGRect(x: 0, y: y, width: width, height: 189))
                y += 189 + gutter
                index += 1
            case .wide:
                frames.append(CGRect(x: 0, y: y, width: width, height: 148))
                y += 148 + gutter
                index += 1
            case .strip:
                frames.append(CGRect(x: 0, y: y, width: width, height: 56))
                y += 56 + gutter
                index += 1
            case .fit:
                frames.append(CGRect(x: 0, y: y, width: width, height: fit(index)))
                y += fit(index) + gutter
                index += 1
            }
        }
        return frames
    }

    private func resolved(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        let items = subviews.map { $0[MBGridItemKey.self] ?? MBGridItem(id: "", span: .full, kind: .fit, priority: 0) }
        let fits = zip(items, subviews).map { item, view -> CGFloat in
            (oneColumn || item.kind == .fit)
                ? view.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
                : 0
        }
        return Self.frames(for: items, width: width, oneColumn: oneColumn, fitHeights: fits)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 360
        let frames = resolved(subviews, width: width)
        return CGSize(width: width, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = resolved(subviews, width: bounds.width)
        for (view, frame) in zip(subviews, frames) {
            view.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: frame.width, height: frame.height)
            )
        }
    }
}

@MainActor @Observable
final class MBGridPacer {
    private(set) var shown: [MBGridItem]
    private(set) var version = 0
    private(set) var isTouching = false
    @ObservationIgnored private var pending: [MBGridItem]?
    @ObservationIgnored private var lastPublish: ContinuousClock.Instant?
    @ObservationIgnored private var holdUntil: ContinuousClock.Instant?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored var animation: @MainActor () -> Animation = { MBMotion.enter }

    init(initial: [MBGridItem] = []) {
        shown = initial
    }

    func propose(_ items: [MBGridItem]) {
        pending = items == shown ? nil : items
        schedule()
    }

    func touchBegan() {
        isTouching = true
        task?.cancel()
        task = nil
    }

    func touchEnded() {
        guard isTouching else { return }
        isTouching = false
        holdUntil = ContinuousClock.now + .milliseconds(300)
        schedule()
    }

    private func schedule() {
        guard pending != nil, !isTouching, task == nil else { return }
        var due = ContinuousClock.now
        if let lastPublish { due = max(due, lastPublish + .milliseconds(600)) }
        if let holdUntil { due = max(due, holdUntil) }
        task = Task { @MainActor [weak self] in
            if due > ContinuousClock.now {
                try? await Task.sleep(until: due, clock: .continuous)
            }
            guard !Task.isCancelled, let self else { return }
            self.task = nil
            self.flush()
        }
    }

    private func flush() {
        guard let items = pending, !isTouching else { return }
        pending = nil
        lastPublish = ContinuousClock.now
        withAnimation(animation()) {
            version += 1
            shown = items
        }
    }
}

/// True while the launch line hands over: the grid's cards arrive one after another instead of all at once.
private struct MBArrivalKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var mbArrival: Bool {
        get { self[MBArrivalKey.self] }
        set { self[MBArrivalKey.self] = newValue }
    }
}

private struct MBArrivalStep: ViewModifier {
    let index: Int
    let active: Bool
    let reduceMotion: Bool
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(!active || shown ? 1 : 0)
            .offset(y: !active || shown || reduceMotion ? 0 : 24)
            .scaleEffect(!active || shown || reduceMotion ? 1 : 0.96)
            .task {
                guard active else { return }
                await MBMotion.sleep(reduceMotion ? 0 : 0.06 * Double(min(index, 7)))
                withAnimation(reduceMotion ? .easeOut(duration: 0.15).speed(MBMotion.speed) : MBMotion.enter) { shown = true }
            }
    }
}

struct MBCardGrid<Cell: View>: View {
    let items: [MBGridItem]
    let cell: (MBGridItem) -> Cell

    @State private var pacer: MBGridPacer
    @Namespace private var namespace
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.mbMotion) private var motion
    @Environment(MBEventCenter.self) private var center
    @Environment(\.mbArrival) private var arriving
    @State private var arrived = false

    init(items: [MBGridItem], @ViewBuilder cell: @escaping (MBGridItem) -> Cell) {
        #if DEBUG
        precondition(items.count <= 14)
        #endif
        self.items = items
        self.cell = cell
        _pacer = State(initialValue: MBGridPacer(initial: items))
    }

    private var oneColumn: Bool { typeSize >= .accessibility1 }

    var body: some View {
        let shown = pacer.shown
        MBGridLayout(oneColumn: oneColumn) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { offset, item in
                cell(item)
                    .layoutValue(key: MBGridItemKey.self, value: item)
                    .matchedGeometryEffect(id: item.id, in: namespace)
                    .transition(.mbCard)
                    .modifier(MBArrivalStep(index: offset, active: arriving && !arrived, reduceMotion: motion.reduceMotion))
                    .modifier(MBGridEffectModifier(
                        itemID: item.id,
                        rank: shown.count - 1 - offset,
                        effect: center.gridEffect,
                        reduceMotion: motion.reduceMotion
                    ))
            }
        }
        .id(motion.reduceMotion ? pacer.version : 0)
        .transition(.opacity)
        .accessibilityElement(children: .contain)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in pacer.touchBegan() }
                .onEnded { _ in pacer.touchEnded() }
        )
        .onScrollPhaseChange { _, phase in
            if phase == .idle { pacer.touchEnded() } else { pacer.touchBegan() }
        }
        .onChange(of: items) { _, next in
            pacer.propose(next)
        }
        .task { if arriving { await MBMotion.sleep(1.2); arrived = true } }
    }
}

private struct MBGridEffectModifier: ViewModifier {
    let itemID: String
    let rank: Int
    let effect: MBGridEffect?
    let reduceMotion: Bool

    private var strikeStart: Date? {
        if case .alarmStrike(_, let started)? = effect { return started }
        return nil
    }

    private var strikeTargetID: String? {
        if case .alarmStrike(let companyID, _)? = effect { return companyID.map { "company.\($0)" } }
        return nil
    }

    private var isStrikeTarget: Bool { strikeStart != nil && strikeTargetID == itemID }
    private var greyed: Bool { strikeStart != nil && !isStrikeTarget }
    private var powered: Bool {
        if case .powerDown? = effect { return true }
        return false
    }
    private var hidden: Bool { powered && itemID == "networth" }

    private var greyAnimation: Animation {
        .easeInOut(duration: reduceMotion ? 0.15 : 0.3).speed(MBMotion.speed)
    }

    private var powerAnimation: Animation {
        if reduceMotion { return .easeInOut(duration: 0.3).speed(MBMotion.speed) }
        return .easeInOut(duration: 0.25).delay(Double(min(rank, 7)) * 0.09).speed(MBMotion.speed)
    }

    func body(content: Content) -> some View {
        content
            .saturation(greyed ? 0 : 1)
            .animation(greyAnimation, value: greyed)
            .saturation(powered ? 0 : 1)
            .brightness(powered ? -0.5 : 0)
            .animation(powerAnimation, value: powered)
            .opacity(hidden ? 0 : 1)
            .animation(MBMotion.fade.delay(0.9), value: hidden)
            .keyframeAnimator(initialValue: 0.0, trigger: strikeStart) { view, value in
                view.overlay {
                    RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
                        .strokeBorder(MB.alarm, lineWidth: 2)
                        .opacity(isStrikeTarget ? (reduceMotion ? 1 : value) : 0)
                }
            } keyframes: { _ in
                KeyframeTrack {
                    LinearKeyframe(0, duration: 0.1)
                    LinearKeyframe(1, duration: 0.125)
                    LinearKeyframe(0, duration: 0.125)
                    LinearKeyframe(1, duration: 0.125)
                    LinearKeyframe(0, duration: 0.125)
                }
            }
    }
}
