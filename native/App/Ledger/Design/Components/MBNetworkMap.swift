import SwiftUI

struct MBNetworkMapSummary: Equatable {
    enum Kind: Equatable { case head, location, unit, supplier }
    enum Flow: Equatable { case toNode, toHead }

    struct Node: Equatable, Identifiable {
        let id: String
        var kind: Kind
        var label: String
        var detail: String
        var profit: Double
        var radius: CGFloat
        var losing: Bool
        var settingUp: Bool
        var caution: Bool
        var companyID: Int?
        var crest: MBArtKey?
    }

    struct Link: Equatable, Identifiable {
        let id: String
        var from: String
        var to: String
        var flow: Flow
        var held: Bool
    }

    var nodes: [Node]
    var links: [Link]
    var positions: [String: CGPoint]
    var spoken: String

    static let empty = MBNetworkMapSummary(nodes: [], links: [], positions: [:], spoken: "")

    static func radius(rank: Int, of count: Int) -> CGFloat {
        18 - 12 * CGFloat(rank) / CGFloat(max(1, count - 1))
    }
}

enum MBNetworkLayout {
    nonisolated static func solve(nodes: [MBNetworkMapSummary.Node], links: [MBNetworkMapSummary.Link], seed: Int) -> [String: CGPoint] {
        let core = nodes.filter { $0.kind != .supplier }.sorted { $0.id < $1.id }
        let suppliers = nodes.filter { $0.kind == .supplier }.sorted { $0.id < $1.id }
        var ids: [String] = []
        var pos: [String: CGPoint] = [:]
        var fixed: Set<String> = []
        let offset = Double(((seed % 360) + 360) % 360)
        var spiral = 0
        for n in core {
            ids.append(n.id)
            if n.kind == .head {
                pos[n.id] = .zero
                fixed.insert(n.id)
            } else {
                let angle = (Double(spiral) * 137.508 + offset) * .pi / 180
                let dist = 30 * Double(spiral + 1).squareRoot()
                pos[n.id] = CGPoint(x: dist * cos(angle), y: dist * sin(angle))
                spiral += 1
            }
        }
        let idSet = Set(ids)
        let inner = links.filter { idSet.contains($0.from) && idSet.contains($0.to) }
        for _ in 0..<120 {
            var move: [String: CGPoint] = [:]
            for i in 0..<ids.count {
                for j in (i + 1)..<max(i + 1, ids.count) {
                    let a = pos[ids[i]] ?? .zero
                    let b = pos[ids[j]] ?? .zero
                    var dx = a.x - b.x
                    var dy = a.y - b.y
                    var d2 = dx * dx + dy * dy
                    if d2 < 0.0001 {
                        dx = 0.5
                        dy = 0.5
                        d2 = 0.5
                    }
                    let d = d2.squareRoot()
                    let f = 900 / max(64, d2)
                    let fx = dx / d * f
                    let fy = dy / d * f
                    move[ids[i], default: .zero].x += fx
                    move[ids[i], default: .zero].y += fy
                    move[ids[j], default: .zero].x -= fx
                    move[ids[j], default: .zero].y -= fy
                }
            }
            for l in inner {
                guard let a = pos[l.from], let b = pos[l.to] else { continue }
                let dx = b.x - a.x
                let dy = b.y - a.y
                let d = max(0.0001, (dx * dx + dy * dy).squareRoot())
                let f = 0.05 * (d - 70)
                move[l.from, default: .zero].x += dx / d * f
                move[l.from, default: .zero].y += dy / d * f
                move[l.to, default: .zero].x -= dx / d * f
                move[l.to, default: .zero].y -= dy / d * f
            }
            for id in ids where !fixed.contains(id) {
                guard let p = pos[id] else { continue }
                var m = move[id] ?? .zero
                m.x -= 0.01 * p.x
                m.y -= 0.01 * p.y
                let len = (m.x * m.x + m.y * m.y).squareRoot()
                if len > 6 {
                    m.x *= 6 / len
                    m.y *= 6 / len
                }
                pos[id] = CGPoint(x: p.x + m.x, y: p.y + m.y)
            }
        }
        var out: [String: CGPoint] = [:]
        if !ids.isEmpty {
            let xs = ids.compactMap { pos[$0]?.x }
            let ys = ids.compactMap { pos[$0]?.y }
            let minX = xs.min() ?? 0, maxX = xs.max() ?? 0
            let minY = ys.min() ?? 0, maxY = ys.max() ?? 0
            let w = maxX - minX, h = maxY - minY
            let sx = w > 0.0001 ? 0.84 / w : .infinity
            let sy = h > 0.0001 ? 0.80 / h : .infinity
            let scale = min(sx, sy).isFinite ? min(sx, sy) : 1
            let cx = (minX + maxX) / 2, cy = (minY + maxY) / 2
            for id in ids {
                let p = pos[id] ?? .zero
                out[id] = CGPoint(x: 0.5 + (p.x - cx) * scale, y: 0.5 + (p.y - cy) * scale)
            }
        }
        for (j, n) in suppliers.enumerated() {
            let angle = (-90 + Double(j) * 360 / Double(suppliers.count)) * .pi / 180
            out[n.id] = CGPoint(x: 0.5 + 0.46 * cos(angle), y: 0.5 + 0.44 * sin(angle))
        }
        return out
    }
}

private enum MBNetworkGeometry {
    static func control(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
        CGPoint(x: (a.x + b.x) / 2 - (b.y - a.y) * 0.12, y: (a.y + b.y) / 2 + (b.x - a.x) * 0.12)
    }

    static func point(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        let c = control(a, b)
        let u = 1 - t
        return CGPoint(x: u * u * a.x + 2 * u * t * c.x + t * t * b.x, y: u * u * a.y + 2 * u * t * c.y + t * t * b.y)
    }

    static func curve(_ a: CGPoint, _ b: CGPoint) -> Path {
        var p = Path()
        p.move(to: a)
        p.addQuadCurve(to: b, control: control(a, b))
        return p
    }

    static func circle(_ c: CGPoint, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    }
}

private struct MBNetworkStaticLayer: View, Animatable {
    var summary: MBNetworkMapSummary
    var from: [String: CGPoint]
    var fresh: Set<String>
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    private func place(_ id: String, _ size: CGSize) -> CGPoint? {
        guard let t = summary.positions[id] else { return nil }
        let f = from[id] ?? t
        return CGPoint(x: (f.x + (t.x - f.x) * progress) * size.width, y: (f.y + (t.y - f.y) * progress) * size.height)
    }

    var body: some View {
        Canvas { context, size in
            var at: [String: CGPoint] = [:]
            for n in summary.nodes {
                if let p = place(n.id, size) { at[n.id] = p }
            }
            for l in summary.links {
                guard let a = at[l.from], let b = at[l.to], !fresh.contains(l.from), !fresh.contains(l.to) else { continue }
                let supply = l.flow == .toNode && summary.nodes.first { $0.id == l.from }?.kind == .supplier
                context.stroke(MBNetworkGeometry.curve(a, b), with: .color(supply ? MB.info.opacity(0.45) : MB.brass.opacity(0.35)), lineWidth: 1)
            }
            let drawn = summary.nodes.filter { !fresh.contains($0.id) && at[$0.id] != nil }
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: 6))
                for n in drawn where n.kind != .supplier {
                    layer.fill(MBNetworkGeometry.circle(at[n.id] ?? .zero, n.radius), with: .color(MB.brassHi.opacity(0.4)))
                }
            }
            for n in drawn where n.kind != .head {
                let c = at[n.id] ?? .zero
                let disc = MBNetworkGeometry.circle(c, n.radius)
                if n.kind == .supplier {
                    context.fill(disc, with: .color(MB.info.opacity(0.7)))
                    continue
                }
                var layer = context
                layer.opacity = n.settingUp ? 0.45 : 1
                layer.fill(disc, with: .radialGradient(Gradient(colors: [MB.brassSpark, MB.brass]), center: c, startRadius: 0, endRadius: n.radius))
                if n.settingUp {
                    layer.stroke(MBNetworkGeometry.circle(c, n.radius + 3), with: .color(MB.brassHi), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                if n.losing {
                    layer.stroke(MBNetworkGeometry.circle(c, n.radius + 2), with: .color(MB.loss), lineWidth: 1.5)
                }
                if n.caution {
                    layer.stroke(MBNetworkGeometry.circle(c, n.radius + 4), with: .color(MB.caution), lineWidth: 1.5)
                }
            }
        }
    }
}

private struct MBNetworkLiveLayer: View {
    let summary: MBNetworkMapSummary
    let fresh: Set<String>
    let rippleStart: Date?
    let running: Bool
    let showDots: Bool
    let reduceMotion: Bool

    private static let speed: Double = 300
    private static let flash: Double = 0.4

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !running)) { timeline in
            Canvas { context, size in
                var at: [String: CGPoint] = [:]
                for n in summary.nodes {
                    if let p = summary.positions[n.id] { at[n.id] = CGPoint(x: p.x * size.width, y: p.y * size.height) }
                }
                if showDots {
                    drawDots(&context, at, timeline.date)
                }
                if let rippleStart {
                    drawRipple(&context, at, timeline.date.timeIntervalSince(rippleStart))
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func drawDots(_ context: inout GraphicsContext, _ at: [String: CGPoint], _ date: Date) {
        for l in summary.links {
            guard let a = at[l.from], let b = at[l.to], !fresh.contains(l.from), !fresh.contains(l.to) else { continue }
            if l.held {
                let p = MBNetworkGeometry.point(a, b, 0.6)
                context.fill(MBNetworkGeometry.circle(p, 1.5), with: .color(MB.caution))
                continue
            }
            let phase = Double(abs(l.id.hashValue % 4000)) / 1000
            let cycle = (date.timeIntervalSinceReferenceDate + phase).truncatingRemainder(dividingBy: 4)
            guard cycle < 1.6 else { continue }
            let p = MBNetworkGeometry.point(a, b, CGFloat(cycle / 1.6))
            context.fill(MBNetworkGeometry.circle(p, 1.5), with: .color(MB.brassSpark))
        }
    }

    private func drawRipple(_ context: inout GraphicsContext, _ at: [String: CGPoint], _ elapsed: Double) {
        guard elapsed >= 0, let head = summary.nodes.first(where: { $0.kind == .head }), let origin = at[head.id] else { return }
        let reach = (at.values.map { hypot($0.x - origin.x, $0.y - origin.y) }.max() ?? 0) + 20
        if !reduceMotion {
            let radius = Self.speed * elapsed
            if radius <= reach {
                let ring = Path(ellipseIn: CGRect(x: origin.x - radius, y: origin.y - radius, width: 2 * radius, height: 2 * radius))
                context.stroke(ring, with: .color(MB.brassHi.opacity(max(0, 1 - radius / reach))), lineWidth: 1.5)
            }
        }
        for n in summary.nodes where !fresh.contains(n.id) {
            guard let p = at[n.id] else { continue }
            let hit = reduceMotion ? 0 : hypot(p.x - origin.x, p.y - origin.y) / Self.speed
            let age = elapsed - hit
            guard age >= 0, age < Self.flash else { continue }
            let tint = n.caution ? MB.caution : MB.brassHi
            context.fill(MBNetworkGeometry.circle(p, n.radius * 2), with: .color(tint.opacity(0.5 * (1 - age / Self.flash))))
        }
    }

    static func duration(_ summary: MBNetworkMapSummary, reduceMotion: Bool) -> Double {
        if reduceMotion { return flash }
        let head = summary.positions[summary.nodes.first { $0.kind == .head }?.id ?? ""] ?? CGPoint(x: 0.5, y: 0.5)
        let far = summary.positions.values.map { hypot($0.x - head.x, $0.y - head.y) }.max() ?? 0
        return (Double(far) * 400 + 20) / speed + flash
    }
}

private struct MBNetworkFreshNode: View {
    let node: MBNetworkMapSummary.Node
    let point: CGPoint
    @State private var dropped = false
    @State private var pulsed = false

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [MB.brassSpark, MB.brass], center: .center, startRadius: 0, endRadius: node.radius))
                .overlay { Circle().stroke(MB.brassHi, style: StrokeStyle(lineWidth: 1, dash: [3, 3])).padding(-3).opacity(node.settingUp ? 1 : 0) }
                .frame(width: node.radius * 2, height: node.radius * 2)
                .offset(y: dropped ? 0 : -12)
                .opacity(dropped ? (node.settingUp ? 0.45 : 1) : 0)
            Circle()
                .stroke(MB.brassHi, lineWidth: 1.5)
                .frame(width: (node.radius + (pulsed ? 14 : 0)) * 2, height: (node.radius + (pulsed ? 14 : 0)) * 2)
                .opacity(pulsed ? 0 : 0.6)
                .opacity(dropped ? 1 : 0)
        }
        .position(point)
        .task {
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(MBMotion.enter) { dropped = true }
            try? await Task.sleep(for: .milliseconds(300))
            MBHaptics.play(.cardLand)
            MBSound.play(.toast)
            withAnimation(MBMotion.timed(.easeOut, MBMotion.medium)) { pulsed = true }
        }
    }
}

struct MBNetworkMap: View, Equatable {
    var summary: MBNetworkMapSummary
    var fresh: Set<String> = []
    var ripple: Int = 0
    var heightRatio: CGFloat = 0.7
    var onNode: (MBNetworkMapSummary.Node) -> Void

    @Environment(\.mbAmbient) private var ambient
    @Environment(\.mbMotion) private var motion
    @State private var visible = false
    @State private var from: [String: CGPoint] = [:]
    @State private var progress: CGFloat = 1
    @State private var rippleStart: Date?
    @State private var rippleActive = false
    @State private var rippleTask: Task<Void, Never>?

    nonisolated static func == (a: MBNetworkMap, b: MBNetworkMap) -> Bool {
        a.summary == b.summary && a.fresh == b.fresh && a.ripple == b.ripple && a.heightRatio == b.heightRatio
    }

    private var ambientOn: Bool { ambient.isRunning && visible }

    var body: some View {
        Color.clear
            .aspectRatio(1 / heightRatio, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    ZStack {
                        MBNetworkStaticLayer(summary: summary, from: from, fresh: fresh, progress: progress)
                        MBNetworkLiveLayer(summary: summary, fresh: fresh, rippleStart: rippleStart, running: ambientOn || rippleActive, showDots: ambientOn, reduceMotion: motion.reduceMotion)
                        headLayer(geo.size)
                        ForEach(summary.nodes.filter { fresh.contains($0.id) }) { n in
                            if let p = summary.positions[n.id] {
                                MBNetworkFreshNode(node: n, point: CGPoint(x: p.x * geo.size.width, y: p.y * geo.size.height))
                            }
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        SpatialTapGesture().onEnded { tap in
                            if let n = nearest(tap.location, geo.size) {
                                MBHaptics.play(.tick)
                                onNode(n)
                            }
                        }
                    )
                }
            }
            .onScrollVisibilityChange(threshold: 0.2) { visible = $0 }
            .onAppear { visible = true }
            .onDisappear { visible = false }
            .onChange(of: summary.positions) { old, _ in glide(from: old) }
            .onChange(of: ripple) { _, _ in startRipple() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(summary.spoken)
            .accessibilityHint("The list below has every location.")
    }

    @ViewBuilder
    private func headLayer(_ size: CGSize) -> some View {
        if let head = summary.nodes.first(where: { $0.kind == .head && !fresh.contains($0.id) }), let p = summary.positions[head.id] {
            ZStack {
                Circle().fill(MB.portraitWell)
                if let crest = head.crest {
                    MBArt(crest, contentMode: .fit).frame(width: 16, height: 16)
                } else {
                    MBIconView(.crest, size: 12, color: MB.brass)
                }
                Circle().strokeBorder(MB.brass, lineWidth: MB.Stroke.rim)
            }
            .frame(width: 22, height: 22)
            .position(x: p.x * size.width, y: p.y * size.height)
            .animation(MBMotion.enter, value: summary.positions)
            .allowsHitTesting(false)
        }
    }

    private func nearest(_ point: CGPoint, _ size: CGSize) -> MBNetworkMapSummary.Node? {
        var best: (MBNetworkMapSummary.Node, CGFloat)?
        for n in summary.nodes where !fresh.contains(n.id) {
            guard let p = summary.positions[n.id] else { continue }
            let d = hypot(p.x * size.width - point.x, p.y * size.height - point.y)
            if d <= 22, d < (best?.1 ?? .infinity) { best = (n, d) }
        }
        return best?.0
    }

    private func glide(from old: [String: CGPoint]) {
        if motion.reduceMotion {
            from = [:]
            progress = 1
            return
        }
        from = old
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) { progress = 0 }
        Task { @MainActor in
            withAnimation(MBMotion.enter) { progress = 1 }
        }
    }

    private func startRipple() {
        rippleTask?.cancel()
        let span = MBNetworkLiveLayer.duration(summary, reduceMotion: motion.reduceMotion)
        rippleActive = true
        rippleStart = Date().addingTimeInterval(motion.reduceMotion ? 0 : 0.08)
        rippleTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(span + 0.1))
            guard !Task.isCancelled else { return }
            rippleActive = false
            rippleStart = nil
        }
    }
}
