import SwiftUI
import UIKit
import MapKit

enum MBSectionSlide<Key: Hashable> {
    static func edge(from: Key?, to: Key, items: [Key]) -> Edge {
        guard let from, let old = items.firstIndex(of: from), let new = items.firstIndex(of: to) else { return .trailing }
        return new < old ? .leading : .trailing
    }
}

enum MBTabSwipe {
    static func target(at index: Int, count: Int, moved: CGFloat, speed: CGFloat, width: CGFloat) -> Int? {
        guard width > 0 else { return nil }
        let far: Bool = abs(moved) > width / 3
        let flung: Bool = abs(speed) > 500 && speed * moved > 0
        guard far || flung else { return nil }
        let next: Int = index + (moved < 0 ? 1 : -1)
        return (0..<count).contains(next) ? next : nil
    }

    static func starts(velocity: CGPoint, startX: CGFloat) -> Bool {
        abs(velocity.x) > abs(velocity.y) * 1.2 && !MBScreenEdge.belongsToBack(startX: startX)
    }
}

private struct MBSwipeAboveKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var mbSwipeAbove: Bool {
        get { self[MBSwipeAboveKey.self] }
        set { self[MBSwipeAboveKey.self] = newValue }
    }
}

struct MBTabPages<T: Hashable, Content: View>: View {
    let items: [T]
    @Binding var selection: T
    var spacing: CGFloat
    var lazy: Bool
    let content: (T) -> Content

    @State private var drag: CGFloat = 0
    @State private var other: T?
    @State private var last: T?
    @State private var width: CGFloat = 0
    @State private var gate = MBPagerGate()
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.mbSwipeAbove) private var above

    init(items: [T], selection: Binding<T>, spacing: CGFloat = MB.Space.l, lazy: Bool = false, @ViewBuilder content: @escaping (T) -> Content) {
        self.items = items
        _selection = selection
        self.spacing = spacing
        self.lazy = lazy
        self.content = content
    }

    private var progress: MBPageProgress { MBPageProgress.channel(T.self) }
    private var still: Bool { reduceMotion || TestHooks.shared.calm }
    private var stride: CGFloat { width + MB.Space.page * 2 }

    private var swipes: Bool { items.count > 1 && items.contains(selection) }
    private var waiting: Bool { last != nil && last != selection && !still }

    private func side(_ item: T, of chosen: T) -> CGFloat {
        MBSectionSlide<T>.edge(from: chosen, to: item, items: items) == .trailing ? 1 : -1
    }

    private var shift: CGFloat {
        guard waiting, let last, items.contains(last), items.contains(selection) else { return drag }
        return side(selection, of: last) * stride
    }

    private var shown: [T] {
        let beside: T? = waiting ? last : other
        guard let beside, beside != selection, items.contains(beside) else { return [selection] }
        return [selection, beside]
    }

    private func place(_ item: T) -> CGFloat {
        item == selection ? shift : shift + side(item, of: selection) * stride
    }

    var body: some View {
        ZStack(alignment: .top) {
            ForEach(shown, id: \.self) { (item: T) in
                page(item)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .offset(x: place(item))
                    .allowsHitTesting(item == selection)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("segment-page-\(items.firstIndex(of: item) ?? 0)")
                    .accessibilityHidden(item != selection)
                    .transition(.identity)
            }
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.width } action: { (w: CGFloat) in width = w }
        .environment(\.mbPagerGate, gate)
        .environment(\.mbSwipeAbove, above || swipes)
        .gesture(MBTabSwipeGesture(allowed: { !gate.held && !above && swipes },
                                   changed: { (moved: CGFloat) in follow(moved) },
                                   ended: { (moved: CGFloat, speed: CGFloat) in finish(moved, speed: speed) }))
        .accessibilityScrollAction { (edge: Edge) in
            guard let at = items.firstIndex(of: selection) else { return }
            let next: Int = edge == .trailing ? at + 1 : (edge == .leading ? at - 1 : at)
            guard next != at, items.indices.contains(next) else { return }
            selection = items[next]
        }
        .onChange(of: selection, initial: true) { (old: T, new: T) in arrive(from: old, to: new) }
    }

    @ViewBuilder private func page(_ item: T) -> some View {
        if lazy {
            LazyVStack(alignment: .leading, spacing: spacing) { content(item) }
        } else {
            VStack(alignment: .leading, spacing: spacing) { content(item) }
        }
    }

    private func follow(_ moved: CGFloat) {
        guard !gate.held, let at = items.firstIndex(of: selection) else { return settle() }
        let next: Int = at + (moved < 0 ? 1 : -1)
        let open: Bool = items.indices.contains(next)
        guard !still else { return }
        other = open ? items[next] : nil
        drag = open ? moved : moved * 0.2
        if stride > 0 { progress.report(CGFloat(at) - drag / stride) }
    }

    private func finish(_ moved: CGFloat, speed: CGFloat) {
        guard !gate.held, let at = items.firstIndex(of: selection),
              let next = MBTabSwipe.target(at: at, count: items.count, moved: moved, speed: speed, width: width) else { return settle() }
        let old: T = selection
        let new: T = items[next]
        let from: CGFloat = drag
        last = new
        selection = new
        progress.report(nil)
        MBHaptics.play(.select)
        guard selection == new, !still else { return settle() }
        other = old
        drag = from + side(new, of: old) * stride
        withAnimation(MBMotion.tabContent) { drag = 0 } completion: { if drag == 0 { other = nil } }
    }

    private func arrive(from old: T, to new: T) {
        guard last != new else { return }
        let before: T? = last
        last = new
        progress.report(nil)
        guard !still, let before, items.contains(before), items.contains(new) else {
            drag = 0
            other = nil
            return
        }
        other = before
        drag = side(new, of: before) * stride
        withAnimation(MBMotion.tabContent) { drag = 0 } completion: { if drag == 0 { other = nil } }
    }

    private func settle() {
        progress.report(nil)
        guard drag != 0 else {
            other = nil
            return
        }
        withAnimation(MBMotion.tabContent) { drag = 0 } completion: { if drag == 0 { other = nil } }
    }
}

struct MBTabSwipeGesture: UIGestureRecognizerRepresentable {
    var allowed: () -> Bool
    var changed: (CGFloat) -> Void
    var ended: (CGFloat, CGFloat) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var allowed: () -> Bool = { false }

        static func keepsOwnSwipe(_ view: UIView?) -> Bool {
            var node: UIView? = view
            while let current = node {
                if current is UISlider || current is UISwitch || current is MKMapView { return true }
                if let scroll = current as? UIScrollView, scroll.isScrollEnabled, scroll.contentSize.width > scroll.bounds.width + 1 { return true }
                node = current.superview
            }
            return false
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            !MBScreenEdge.belongsToBack(startX: touch.location(in: nil).x) && !Self.keepsOwnSwipe(touch.view)
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let start: CGFloat = pan.location(in: nil).x - pan.translation(in: nil).x
            return MBTabSwipe.starts(velocity: pan.velocity(in: nil), startX: start) && allowed()
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            otherGestureRecognizer is UIPanGestureRecognizer && otherGestureRecognizer.view is UIScrollView
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        context.coordinator.allowed = allowed
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.allowed = allowed
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let moved: CGFloat = recognizer.translation(in: nil).x
        switch recognizer.state {
        case .began, .changed: changed(moved)
        case .ended: ended(moved, recognizer.velocity(in: nil).x)
        case .cancelled, .failed: ended(0, 0)
        default: break
        }
    }
}

struct MBTabMarks<K: Hashable>: PreferenceKey {
    static var defaultValue: [K: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [K: Anchor<CGRect>], nextValue: () -> [K: Anchor<CGRect>]) {
        value.merge(nextValue()) { first, _ in first }
    }
}

enum MBTabHighlight {
    static func rect<K: Hashable>(pages: [K], selected: K, fraction: CGFloat?, frames: [K: CGRect]) -> CGRect? {
        guard let fraction, !pages.isEmpty else { return frames[selected] }
        let at: CGFloat = min(max(fraction, 0), CGFloat(pages.count - 1))
        let low: Int = Int(at.rounded(.down))
        let high: Int = min(low + 1, pages.count - 1)
        let share: CGFloat = at - CGFloat(low)
        guard let a = frames[pages[low]] ?? frames[pages[high]], let b = frames[pages[high]] ?? frames[pages[low]] else { return frames[selected] }
        return CGRect(x: a.minX + (b.minX - a.minX) * share, y: a.minY + (b.minY - a.minY) * share,
                      width: a.width + (b.width - a.width) * share, height: a.height + (b.height - a.height) * share)
    }
}

extension View {
    func mbTabMarked<K: Hashable>(_ key: K) -> some View {
        anchorPreference(key: MBTabMarks<K>.self, value: .bounds) { [key: $0] }
    }

    func mbTabHighlight<K: Hashable, Mark: View>(pages: [K], selected: K, progress: MBPageProgress, @ViewBuilder mark: @escaping () -> Mark) -> some View {
        backgroundPreferenceValue(MBTabMarks<K>.self) { (marks: [K: Anchor<CGRect>]) in
            MBTabMarkView(pages: pages, selected: selected, progress: progress, marks: marks, mark: mark)
        }
    }
}

private struct MBTabMarkView<K: Hashable, Mark: View>: View {
    let pages: [K]
    let selected: K
    let progress: MBPageProgress
    let marks: [K: Anchor<CGRect>]
    let mark: () -> Mark
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { (proxy: GeometryProxy) in
            if let rect = MBTabHighlight.rect(pages: pages, selected: selected, fraction: progress.fraction, frames: marks.mapValues { proxy[$0] }) {
                mark()
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
                    .animation(progress.fraction == nil && !reduceMotion ? MBMotion.pill : nil, value: rect)
            }
        }
        .accessibilityHidden(true)
    }
}
