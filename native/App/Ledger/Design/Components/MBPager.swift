import SwiftUI
import Observation

@MainActor @Observable
final class MBPageProgress {
    var fraction: CGFloat?

    private static var channels: [ObjectIdentifier: MBPageProgress] = [:]

    static func channel(_ type: Any.Type) -> MBPageProgress {
        let key: ObjectIdentifier = ObjectIdentifier(type)
        if let found = channels[key] { return found }
        let made = MBPageProgress()
        channels[key] = made
        return made
    }

    func report(_ value: CGFloat?) {
        if let value, let current = fraction, abs(value - current) < 0.0005 { return }
        if value == nil && fraction == nil { return }
        fraction = value
    }
}

@MainActor
final class MBPagerLanding {
    var page: CGFloat?
}

struct MBPager<T: Hashable, Content: View>: View {
    var items: [T]
    @Binding var selection: T
    var swipes: Bool = true
    var content: (T) -> Content

    @State private var position: T?
    @State private var gate = MBPagerGate()
    @State private var landing = MBPagerLanding()
    @State private var warm: Set<T> = []

    init(items: [T], selection: Binding<T>, swipes: Bool = true, @ViewBuilder content: @escaping (T) -> Content) {
        self.items = items
        self._selection = selection
        self._position = State(initialValue: selection.wrappedValue)
        self.swipes = swipes
        self.content = content
    }

    private var progress: MBPageProgress { MBPageProgress.channel(T.self) }

    private func neighbours(_ item: T) -> Set<T> {
        guard let at = items.firstIndex(of: item) else { return [] }
        return Set(items[max(0, at - 1)...min(items.count - 1, at + 1)])
    }

    private func warmNeighbours() async {
        warm.insert(selection)
        await MBMotion.sleep(MBMotion.slideSeconds + 0.1)
        guard !Task.isCancelled else { return }
        warm = neighbours(selection)
    }

    private func land() async {
        let opened: T = selection
        for _ in 0..<12 {
            await MBMotion.sleep(0.03)
            guard !Task.isCancelled, !gate.held, selection == opened, let want = items.firstIndex(of: selection) else { return }
            if let page = landing.page, abs(page - CGFloat(want)) < 0.01 { return }
            guard want > 0 else { continue }
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { position = nil }
            await MBMotion.sleep(0.02)
            withTransaction(still) { position = selection }
        }
    }

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            pages(bottom: geo.safeAreaInsets.bottom)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func pages(bottom: CGFloat) -> some View {
        let cur: Int = items.firstIndex(of: selection) ?? 0
        return ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element) { (pair: (offset: Int, element: T)) in
                    let near: Bool = abs(pair.offset - cur) <= 1
                    Group {
                        if near && (pair.element == selection || warm.contains(pair.element)) {
                            content(pair.element)
                                .safeAreaPadding(.bottom, bottom)
                                .geometryGroup()
                                .accessibilityElement(children: .contain)
                                .accessibilityIdentifier("segment-page-\(pair.offset)")
                        } else {
                            Color.clear
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                    .containerRelativeFrame(.horizontal)
                    .accessibilityHidden(true, isEnabled: pair.element != selection)
                    .id(pair.element)
                }
            }
            .scrollTargetLayout()
            .background { MBDirectionLock().frame(width: 0, height: 0) }
        }
        .scrollDisabled(gate.held || !swipes)
        .environment(\.mbPagerGate, gate)
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $position)
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .onScrollGeometryChange(for: CGFloat.self) { (g: ScrollGeometry) -> CGFloat in
            g.containerSize.width > 0 ? g.contentOffset.x / g.containerSize.width : 0
        } action: { (_: CGFloat, new: CGFloat) in
            landing.page = new
            progress.report(new)
        }
        .task { await land() }
        .task(id: selection) { await warmNeighbours() }
        .onScrollPhaseChange { (_: ScrollPhase, phase: ScrollPhase) in
            if phase == .tracking || phase == .interacting { warm.formUnion(neighbours(selection)) }
            guard phase == .idle, position != selection else { return }
            position = selection
        }
        .onAppear { position = selection }
        .onDisappear {
            position = selection
            progress.report(nil)
        }
        .onChange(of: position) { _, new in
            if let new, new != selection { selection = new }
        }
        .onChange(of: selection) { _, new in
            MBHaptics.play(.select)
            NavMeter.begin("section")
            guard position != new else { return }
            if TestHooks.shared.calm {
                position = new
            } else {
                withAnimation(MBMotion.tabContent) { position = new }
            }
        }
        .ignoresSafeArea(edges: .bottom)
    }
}

struct MBSectionSlide<Key: Hashable>: ViewModifier {
    let selection: Key
    let items: [Key]
    var spacing: CGFloat

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var last: Key?

    static func edge(from: Key?, to: Key, items: [Key]) -> Edge {
        guard let from, let old = items.firstIndex(of: from), let new = items.firstIndex(of: to) else { return .trailing }
        return new < old ? .leading : .trailing
    }

    private var arriving: AnyTransition {
        guard !reduceMotion, !TestHooks.shared.calm else { return .opacity }
        return .asymmetric(insertion: .move(edge: Self.edge(from: last, to: selection, items: items)).combined(with: .opacity), removal: .opacity)
    }

    func body(content: Content) -> some View {
        ZStack(alignment: .top) {
            VStack(alignment: .leading, spacing: spacing) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(selection)
                .transition(arriving)
        }
        .animation(MBMotion.tabContent, value: selection)
        .onChange(of: selection, initial: true) { (_: Key, now: Key) in last = now }
    }
}

extension View {
    func mbSectionSlide<Key: Hashable>(_ selection: Key, in items: [Key], spacing: CGFloat = MB.Space.l) -> some View {
        modifier(MBSectionSlide(selection: selection, items: items, spacing: spacing))
    }
}
