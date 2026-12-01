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

struct MBCardGrid<Cell: View>: View {
    let items: [MBGridItem]
    let cell: (MBGridItem) -> Cell

    @State private var pacer: MBGridPacer
    @Namespace private var namespace
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.mbMotion) private var motion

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
        MBGridLayout(oneColumn: oneColumn) {
            ForEach(pacer.shown) { item in
                cell(item)
                    .layoutValue(key: MBGridItemKey.self, value: item)
                    .matchedGeometryEffect(id: item.id, in: namespace)
                    .transition(.mbCard)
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
    }
}
