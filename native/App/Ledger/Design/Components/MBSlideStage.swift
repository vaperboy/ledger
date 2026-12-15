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
    var steps: ((Bool) -> T?)?
    var commit: ((T) -> Void)?
    var content: (T) -> Content

    @Environment(\.mbMotion) private var motion
    @Environment(\.mbPagerGate) private var gate
    @Environment(\.mbSwipeParent) private var parent
    @State private var claim = MBSwipeClaim()
    @State private var settled: T?
    @State private var progress: CGFloat = 0
    @State private var pulling: T?
    @State private var pullSign: CGFloat = 0
    @State private var rubber: CGFloat = 0
    @State private var releasing = false
    @State private var ticket = 0
    @State private var measured: CGFloat = 0
    @State private var origin: CGPoint?
    @State private var drive: Drive = .idle

    private enum Drive { case idle, horizontal, ignored }

    init(selection: T, fills: Bool = true, rank: @escaping (T) -> Int, steps: ((Bool) -> T?)? = nil, commit: ((T) -> Void)? = nil, @ViewBuilder content: @escaping (T) -> Content) {
        self.selection = selection
        self.fills = fills
        self.rank = rank
        self.steps = steps
        self.commit = commit
        self.content = content
    }

    init(selection: T, items: [T], fills: Bool = true, @ViewBuilder content: @escaping (T) -> Content) {
        self.init(selection: selection, fills: fills, rank: { (t: T) -> Int in items.firstIndex(of: t) ?? 0 }, content: content)
    }

    private var rest: T { settled ?? selection }
    private var arriving: T { pulling ?? selection }
    private var moving: Bool { rest != arriving }
    private var layers: [T] { moving ? [rest, arriving] : [selection] }

    private var sign: CGFloat {
        if pulling != nil { return pullSign }
        return MBSlideDirection.between(from: rank(rest), to: rank(selection)).sign
    }

    private var fades: Bool { pulling == nil && (motion.reduceMotion || sign == 0) }

    private func offset(_ item: T) -> CGFloat {
        guard moving else { return rubber }
        if fades { return 0 }
        if item == arriving { return sign * (1 - progress) * measured }
        return -sign * progress * measured
    }

    private func opacity(_ item: T) -> Double {
        guard moving, fades else { return 1 }
        return item == arriving ? Double(progress) : Double(1 - progress)
    }

    var body: some View {
        let own: MBSwipeClaim? = steps == nil ? parent : claim
        ZStack(alignment: .top) {
            ForEach(layers, id: \.self) { (item: T) in
                content(item)
                    .frame(maxWidth: .infinity, maxHeight: fills ? CGFloat.infinity : nil, alignment: .top)
                    .offset(x: offset(item))
                    .opacity(opacity(item))
                    .allowsHitTesting(!moving && rubber == 0)
                    .accessibilityHidden(item != selection)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: fills ? CGFloat.infinity : nil, alignment: .top)
        .mask {
            Rectangle()
                .padding(.vertical, -MBSwipeRule.overscan)
                .padding(.horizontal, moving || rubber != 0 ? 0 : -MBSwipeRule.overscan)
                .transaction { (t: inout Transaction) in t.animation = nil }
        }
        .onGeometryChange(for: CGFloat.self) { (proxy: GeometryProxy) -> CGFloat in proxy.size.width } action: { (width: CGFloat) in
            measured = width
        }
        .environment(\.mbSwipeParent, own)
        .simultaneousGesture(dragGesture, including: steps == nil ? GestureMask.none : GestureMask.all)
        .onAppear { settled = selection }
        .onChange(of: selection) { old, new in
            arrive(from: old, to: new)
        }
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: MBSwipeRule.minimumDistance)
            .onChanged { (drag: DragGesture.Value) in follow(drag) }
            .onEnded { (drag: DragGesture.Value) in finish(drag) }
    }

    private func instantly(_ change: () -> Void) {
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant, change)
    }

    private func arrive(from old: T, to new: T) {
        if TestHooks.shared.calm {
            instantly {
                settled = new
                pulling = nil
                progress = 0
                rubber = 0
                releasing = false
            }
            return
        }
        if pulling == new {
            instantly {
                settled = new
                pulling = nil
                progress = 0
                releasing = false
            }
            return
        }
        ticket += 1
        let mine: Int = ticket
        instantly {
            settled = old
            pulling = nil
            rubber = 0
            releasing = false
            progress = 0
        }
        withAnimation(MBMotion.tabContent) {
            progress = 1
        } completion: {
            guard mine == ticket else { return }
            instantly {
                settled = new
                progress = 0
            }
        }
    }

    private func follow(_ drag: DragGesture.Value) {
        if origin != drag.startLocation {
            origin = drag.startLocation
            drive = .idle
            claim.childActive = false
        }
        let across: CGFloat = drag.translation.width
        if drive == .idle {
            let horizontal: Bool = abs(across) > abs(drag.translation.height) * MBSwipeRule.lockRatio
            drive = horizontal && gate?.held != true && !releasing && !moving && !TestHooks.shared.calm ? .horizontal : .ignored
        }
        if abs(across) > abs(drag.translation.height), steps?(across < 0) != nil {
            parent?.childActive = true
        }
        guard drive == .horizontal, let steps, measured > 0 else { return }
        if claim.childActive || gate?.held == true {
            drive = .ignored
            settle(velocity: 0, toward: 0, committing: false)
            return
        }
        instantly {
            if across != 0, let next = steps(across < 0) {
                pulling = next
                pullSign = across < 0 ? 1 : -1
                progress = min(1, abs(across) / measured)
                rubber = 0
            } else {
                pulling = nil
                progress = 0
                rubber = MBSwipeRule.band(across, travel: measured)
            }
        }
    }

    private func finish(_ drag: DragGesture.Value) {
        let wasDriving: Bool = drive == .horizontal
        let swallowed: Bool = claim.childActive
        origin = nil
        drive = .idle
        claim.childActive = false
        if TestHooks.shared.calm {
            guard !swallowed, let forward = MBSwipeRule.forward(width: drag.translation.width, height: drag.translation.height), let next = steps?(forward) else { return }
            commit?(next)
            return
        }
        guard wasDriving, measured > 0 else { return }
        let across: CGFloat = drag.translation.width
        let wins: Bool = pulling != nil && MBSwipeRule.commits(width: across, predicted: drag.predictedEndTranslation.width, travel: measured)
        let rate: CGFloat = pulling == nil ? 0 : -drag.velocity.width * pullSign / measured
        settle(velocity: rate, toward: wins ? 1 : 0, committing: wins)
    }

    private func settle(velocity: CGFloat, toward target: CGFloat, committing: Bool) {
        ticket += 1
        let mine: Int = ticket
        let next: T? = pulling
        releasing = true
        let gap: CGFloat = max(MBSwipeRule.minimumGap, abs(target - progress))
        let eased: Double = Double(max(-MBSwipeRule.velocityLimit, min(MBSwipeRule.velocityLimit, (target > progress ? velocity : -velocity) / gap)))
        withAnimation(MBMotion.pageSettle(velocity: eased)) {
            progress = target
            rubber = 0
        } completion: {
            guard mine == ticket else { return }
            if committing, let next {
                commit?(next)
            } else {
                instantly {
                    pulling = nil
                    progress = 0
                    releasing = false
                }
            }
        }
    }
}
