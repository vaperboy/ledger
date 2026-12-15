import SwiftUI

enum MBSlideDirection: Equatable {
    case forward, backward, none

    static func between(from: Int, to: Int) -> MBSlideDirection {
        if to > from { return .forward }
        if to < from { return .backward }
        return .none
    }

    static func between<T: Equatable>(_ items: [T], from: T, to: T) -> MBSlideDirection {
        guard let a = items.firstIndex(of: from), let b = items.firstIndex(of: to) else { return .none }
        return between(from: a, to: b)
    }

    var sign: CGFloat {
        switch self {
        case .forward: return 1
        case .backward: return -1
        case .none: return 0
        }
    }

    static func step<T: Equatable>(_ items: [T], from: T, forward: Bool) -> T? {
        guard let index = items.firstIndex(of: from) else { return nil }
        let next: Int = forward ? index + 1 : index - 1
        return items.indices.contains(next) ? items[next] : nil
    }
}

struct MBSlideStage<T: Hashable, Content: View>: View {
    var selection: T
    var fills: Bool = true
    var rank: (T) -> Int
    var content: (T) -> Content

    @Environment(\.mbMotion) private var motion
    @State private var settled: T?
    @State private var landed = false
    @State private var generation = 0
    @State private var measured: CGFloat = 0

    init(selection: T, fills: Bool = true, rank: @escaping (T) -> Int, @ViewBuilder content: @escaping (T) -> Content) {
        self.selection = selection
        self.fills = fills
        self.rank = rank
        self.content = content
    }

    init(selection: T, items: [T], fills: Bool = true, @ViewBuilder content: @escaping (T) -> Content) {
        self.init(selection: selection, fills: fills, rank: { (t: T) -> Int in items.firstIndex(of: t) ?? 0 }, content: content)
    }

    private var leaving: T? {
        guard let from = settled, from != selection else { return nil }
        return from
    }

    private var direction: MBSlideDirection {
        guard let from = leaving else { return .none }
        return MBSlideDirection.between(from: rank(from), to: rank(selection))
    }

    var body: some View {
        Group {
            if fills {
                GeometryReader { (geo: GeometryProxy) in
                    fillingLayers(width: geo.size.width, height: geo.size.height)
                }
            } else {
                inlineLayers
            }
        }
        .onAppear { settled = selection }
        .onChange(of: selection) { old, _ in
            begin(from: old)
        }
    }

    private func fillingLayers(width: CGFloat, height: CGFloat) -> some View {
        let from: T? = leaving
        let layers: [T] = from.map { [$0, selection] } ?? [selection]
        return ZStack {
            ForEach(layers, id: \.self) { (item: T) in
                let incoming: Bool = item == selection
                content(item)
                    .frame(width: width, height: height, alignment: .top)
                    .offset(x: offset(incoming: incoming, width: width))
                    .opacity(from == nil || landed == incoming ? 1 : 0)
                    .allowsHitTesting(incoming)
                    .accessibilityHidden(!incoming)
            }
        }
        .frame(width: width, height: height)
    }

    private var inlineLayers: some View {
        let from: T? = leaving
        return content(selection)
            .id(selection)
            .offset(x: offset(incoming: true, width: measured))
            .opacity(from == nil || landed ? 1 : 0)
            .overlay(alignment: .top) {
                if let from {
                    content(from)
                        .id(from)
                        .offset(x: offset(incoming: false, width: measured))
                        .opacity(landed ? 0 : 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .onGeometryChange(for: CGFloat.self) { (proxy: GeometryProxy) -> CGFloat in proxy.size.width } action: { (width: CGFloat) in
                measured = width
            }
    }

    private func offset(incoming: Bool, width: CGFloat) -> CGFloat {
        if motion.reduceMotion || TestHooks.shared.calm { return 0 }
        let sign: CGFloat = direction.sign
        if incoming { return landed ? 0 : sign * width }
        return landed ? -sign * width : 0
    }

    private func begin(from old: T) {
        if TestHooks.shared.calm {
            settled = selection
            return
        }
        generation += 1
        let ticket: Int = generation
        let target: T = selection
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            settled = old
            landed = false
        }
        withAnimation(MBMotion.tabContent) {
            landed = true
        } completion: {
            guard ticket == generation else { return }
            var done = Transaction()
            done.disablesAnimations = true
            withTransaction(done) {
                settled = target
                landed = false
            }
        }
    }
}
