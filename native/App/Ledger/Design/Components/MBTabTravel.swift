import Observation
import QuartzCore
import SwiftUI

enum TabTrack {
    static func position(x: Double, centers: [Double]) -> Double {
        guard centers.count > 1 else { return 0 }
        var i: Int = 0
        while i < centers.count - 2 && x > centers[i + 1] { i += 1 }
        let span: Double = centers[i + 1] - centers[i]
        guard span > 0 else { return Double(i) }
        return Double(i) + (x - centers[i]) / span
    }

    static func x(position: Double, centers: [Double]) -> Double {
        guard centers.count > 1 else { return centers.first ?? 0 }
        let i: Int = min(max(Int(position.rounded(.down)), 0), centers.count - 2)
        return centers[i] + (centers[i + 1] - centers[i]) * (position - Double(i))
    }
}

enum TabSettle {
    static let carry: Double = 0.08
    static let maxCarry: Double = 0.45
    static let give: Double = 0.2
    static let maxGive: Double = 0.22

    static func resisted(_ raw: Double, reachable: [Int]) -> Double {
        guard let low = reachable.first, let high = reachable.last else { return raw }
        if raw < Double(low) { return Double(low) - min(maxGive, (Double(low) - raw) * give) }
        if raw > Double(high) { return Double(high) + min(maxGive, (raw - Double(high)) * give) }
        return raw
    }

    static func pick(position: Double, velocity: Double, reachable: [Int]) -> Int {
        let aim: Double = position + min(max(velocity * carry, -maxCarry), maxCarry)
        let near: Int? = reachable.min { (a: Int, b: Int) -> Bool in abs(Double(a) - aim) < abs(Double(b) - aim) }
        return near ?? Int(position.rounded())
    }

    static func aimed(at finger: Double, reachable: [Int], count: Int) -> Int? {
        let wanted: Int = min(max(Int(finger.rounded()), 0), max(count - 1, 0))
        return reachable.contains(wanted) ? nil : wanted
    }
}

struct TabLeg: Equatable {
    var fromPosition: Double
    var fromCamera: Double
    var toPosition: Double
    var toCamera: Double

    func camera(_ position: Double) -> Double {
        let span: Double = toPosition - fromPosition
        guard abs(span) > 0.0001 else { return toCamera }
        return fromCamera + (position - fromPosition) * (toCamera - fromCamera) / span
    }

    func holds(_ position: Double) -> Bool {
        position >= min(fromPosition, toPosition) && position <= max(fromPosition, toPosition)
    }

    var jumps: Bool { abs(toPosition - fromPosition) > 1.01 }
}

struct TabSlideRecord: Equatable, Sendable {
    private(set) var frames: Int = 0
    private(set) var largest: Double = 0

    mutating func add(_ step: Double) {
        frames += 1
        largest = max(largest, abs(step))
    }
}

struct TabBlend: Equatable {
    var from: AppTab
    var to: AppTab
    var t: Double
}

@MainActor
private final class TabTicker: NSObject {
    private let tick: @MainActor (CFTimeInterval, Double) -> Bool

    init(_ tick: @escaping @MainActor (CFTimeInterval, Double) -> Bool) { self.tick = tick }

    @objc func fire(_ link: CADisplayLink) {
        if !tick(link.timestamp, link.targetTimestamp - link.timestamp) { link.invalidate() }
    }
}

@MainActor @Observable
final class TabTravel {
    static let stiffness: Double = MBMotion.tabStiffness
    static let damping: Double = MBMotion.tabDamping
    static let longestStep: Double = 1.0 / 32
    static let restDistance: Double = 0.0026
    static let restSpeed: Double = 0.06
    static let catchRate: Double = 18
    static let commitDistance: Double = 0.04
    static let primeFrames: Int = 2

    private(set) var stops: [AppTab] = MBTabOrder.barOrder
    private(set) var position: Double
    private(set) var camera: Double
    private(set) var velocity: Double = 0
    private(set) var strip: [AppTab: Double]?
    private(set) var dragging: Bool = false
    private(set) var byFinger: Bool = false
    private(set) var moving: Bool = false
    private(set) var settled: AppTab
    private(set) var mounted: Set<AppTab>
    private(set) var shades: [AppTab: TabShades] = [:]
    private(set) var overrides: [AppTab: TabPalette] = [:]

    @ObservationIgnored var onArrive: (AppTab) -> Void = { (_: AppTab) in }
    @ObservationIgnored var onPass: () -> Void = {}
    @ObservationIgnored private let drives: Bool
    @ObservationIgnored private var locked: Set<AppTab> = []
    @ObservationIgnored private var target: Int?
    @ObservationIgnored private var leg: TabLeg?
    @ObservationIgnored private var slack: Double = 0
    @ObservationIgnored private var finger: Double = 0
    @ObservationIgnored private var gap: Double = 0
    @ObservationIgnored private var sample: (finger: Double, time: TimeInterval)?
    @ObservationIgnored private var passed: Int = 0
    @ObservationIgnored private var ticking: Bool = false
    @ObservationIgnored private var stamp: CFTimeInterval?
    @ObservationIgnored private var priming: Int = 0
    @ObservationIgnored private(set) var record = TabSlideRecord()

    init(settled: AppTab = AppTab.launch, drives: Bool = true) {
        self.drives = drives
        self.settled = settled
        self.mounted = [settled]
        let start: Double = Double(MBTabOrder.index(settled))
        self.position = start
        self.camera = start
    }

    var heading: AppTab {
        if let target, stops.indices.contains(target) { return stops[target] }
        return settled
    }

    private var reachable: [Int] { stops.indices.filter { !locked.contains(stops[$0]) } }

    func index(of tab: AppTab) -> Int? { stops.firstIndex(of: tab) }

    func offset(of tab: AppTab) -> Double? {
        if let strip { return strip[tab].map { (at: Double) -> Double in at - camera } }
        return index(of: tab).map { (i: Int) -> Double in Double(i) - camera }
    }

    var blend: TabBlend {
        if !dragging, let leg, leg.jumps {
            let a: AppTab = stop(Int(leg.fromPosition.rounded()))
            let b: AppTab = stop(Int(leg.toPosition.rounded()))
            let t: Double = (position - leg.fromPosition) / (leg.toPosition - leg.fromPosition)
            return TabBlend(from: a, to: b, t: min(max(t, 0), 1))
        }
        let at: Double = min(max(position, 0), Double(max(stops.count - 1, 0)))
        let low: Int = Int(at.rounded(.down))
        return TabBlend(from: stop(low), to: stop(low + 1), t: at - Double(low))
    }

    private func stop(_ i: Int) -> AppTab {
        stops.isEmpty ? settled : stops[min(max(i, 0), stops.count - 1)]
    }

    func configure(stops next: [AppTab], locked nextLocked: Set<AppTab>) {
        locked = nextLocked
        guard next != stops else { return }
        stops = next
        rest(at: settled)
    }

    func paint(_ next: [AppTab: TabShades]) {
        if next != shades { shades = next }
    }

    func setOverride(_ palette: TabPalette?, for tab: AppTab) {
        if overrides[tab] != palette { overrides[tab] = palette }
    }

    func mount(_ tab: AppTab) {
        if !mounted.contains(tab) { mounted.insert(tab) }
    }

    var nextToWarm: AppTab? {
        guard let here = index(of: settled) else { return nil }
        return stops.indices
            .filter { (i: Int) -> Bool in !mounted.contains(stops[i]) }
            .min { (a: Int, b: Int) -> Bool in abs(a - here) < abs(b - here) }
            .map { (i: Int) -> AppTab in stops[i] }
    }

    func rest(at tab: AppTab) {
        settled = tab
        mount(tab)
        let at: Double = Double(index(of: tab) ?? 0)
        position = at
        camera = at
        velocity = 0
        slack = 0
        leg = nil
        target = nil
        dragging = false
        byFinger = false
        priming = 0
        strip = index(of: tab) == nil ? [tab: at] : nil
        moving = false
    }

    func follow(_ tab: AppTab, animated: Bool) {
        settled = tab
        go(to: tab, animated: animated)
    }

    func go(to tab: AppTab, animated: Bool) {
        let unbuilt: Bool = !mounted.contains(tab)
        mount(tab)
        dragging = false
        if !moving { byFinger = false }
        guard animated, let i = index(of: tab) else {
            let changed: Bool = settled != tab
            rest(at: tab)
            if changed { onArrive(tab) }
            return
        }
        if !moving {
            record = TabSlideRecord()
            if unbuilt { priming = Self.primeFrames }
        }
        head(to: i)
    }

    func nudge(toward tab: AppTab) {
        guard !dragging, !moving, let i = index(of: tab), let here = index(of: settled), i != here else { return }
        leg = TabLeg(fromPosition: position, fromCamera: camera, toPosition: position + 1, toCamera: camera)
        target = here
        velocity = i > here ? 6 : -6
        start()
    }

    private func head(to i: Int) {
        let tab: AppTab = stops[i]
        var next: [AppTab: Double] = [:]
        for other in stops {
            if let off = offset(of: other), abs(off) < 0.999 { next[other] = camera + off }
        }
        let goal: Double
        if let kept = next[tab] {
            goal = kept
        } else if Double(i) >= position {
            goal = (next.values.max() ?? camera) + 1
        } else {
            goal = (next.values.min() ?? camera) - 1
        }
        next[tab] = goal
        strip = next
        if abs(Double(i) - position) < 0.05 {
            leg = TabLeg(fromPosition: position, fromCamera: goal + position - Double(i), toPosition: Double(i), toCamera: goal)
            slack = camera - (leg?.camera(position) ?? camera)
        } else {
            leg = TabLeg(fromPosition: position, fromCamera: camera, toPosition: Double(i), toCamera: goal)
            slack = 0
        }
        target = i
        start()
    }

    func beginDrag(finger at: Double) {
        if !moving { record = TabSlideRecord() }
        priming = 0
        mount(stop(Int(position.rounded()) - 1))
        mount(stop(Int(position.rounded()) + 1))
        dragging = true
        byFinger = true
        target = nil
        finger = at
        gap = position - at
        sample = nil
        if let held = leg, held.fromCamera == held.toCamera {
            leg = nil
            strip = nil
            slack = camera - position
        }
        passed = Int(position.rounded())
        start()
    }

    func drag(finger at: Double, time: TimeInterval) {
        guard dragging else { return }
        if let sample {
            let speed: Double = (at - sample.finger) / max(time - sample.time, 0.004)
            velocity = velocity * 0.4 + speed * 0.6
        }
        sample = (at, time)
        finger = at
        chase()
    }

    @discardableResult
    func endDrag(animated: Bool = true) -> AppTab? {
        guard dragging else { return nil }
        dragging = false
        let refused: AppTab? = TabSettle.aimed(at: finger, reachable: reachable, count: stops.count).map { (i: Int) -> AppTab in stops[i] }
        var pool: [Int] = reachable
        if let leg, leg.jumps {
            let ends: [Int] = [Int(leg.fromPosition.rounded()), Int(leg.toPosition.rounded())].sorted()
            let allowed: [Int] = ends.filter { (i: Int) -> Bool in reachable.contains(i) }
            if !allowed.isEmpty { pool = allowed }
        }
        let i: Int = TabSettle.pick(position: position, velocity: velocity, reachable: pool)
        guard stops.indices.contains(i) else { return refused }
        go(to: stops[i], animated: animated)
        return refused
    }

    private func chase() {
        let next: Double = TabSettle.resisted(finger + gap, reachable: reachable)
        if let leg, !leg.holds(next) { drop(leg, leavingAt: next) }
        position = next
        let before: Double = camera
        camera = (leg?.camera(next) ?? next) + slack
        if camera != before { record.add(camera - before) }
        let near: Int = Int(next.rounded())
        if near != passed {
            passed = near
            onPass()
        }
        mount(stop(Int(next.rounded(.down))))
        mount(stop(Int(next.rounded(.up))))
    }

    private func drop(_ old: TabLeg, leavingAt next: Double) {
        let edge: Double = min(max(next, min(old.fromPosition, old.toPosition)), max(old.fromPosition, old.toPosition))
        let at: Double = old.camera(edge) + slack
        let nearest: (key: AppTab, value: Double)? = strip?.min { abs($0.value - at) < abs($1.value - at) }
        leg = nil
        strip = nil
        if let nearest, let i = index(of: nearest.key) {
            slack = Double(i) - (nearest.value - at) - edge
        } else {
            slack = 0
        }
    }

    @discardableResult
    func tick(at now: CFTimeInterval, frame: Double) -> Bool {
        let elapsed: Double = stamp.map { (then: CFTimeInterval) -> Double in now - then } ?? frame
        stamp = now
        return step(min(Self.longestStep, max(0, elapsed)) / TestHooks.shared.slow)
    }

    @discardableResult
    func step(_ seconds: Double) -> Bool {
        if priming > 0 {
            priming -= 1
            return true
        }
        if slack != 0 {
            slack *= exp(-seconds * Self.catchRate)
            if abs(slack) < Self.restDistance { slack = 0 }
        }
        if dragging {
            gap *= exp(-seconds * Self.catchRate)
            if abs(gap) < 0.0005 { gap = 0 }
            velocity *= exp(-seconds * 8)
            chase()
            return true
        }
        guard let target, stops.indices.contains(target) else { return false }
        let goal: Double = Double(target)
        let h: Double = seconds / 4
        var p: Double = position
        var v: Double = velocity
        for _ in 0..<4 {
            v += ((goal - p) * Self.stiffness - v * Self.damping) * h
            p += v * h
        }
        position = p
        velocity = v
        let before: Double = camera
        camera = (leg?.camera(p) ?? p) + slack
        record.add(camera - before)
        let tab: AppTab = stops[target]
        let reach: Double = max(1, leg.map { (l: TabLeg) -> Double in abs(l.toPosition - l.fromPosition) } ?? 1)
        if abs(p - goal) < Self.restDistance * reach && abs(v) < Self.restSpeed * reach && slack == 0 {
            let changed: Bool = settled != tab
            rest(at: tab)
            NavMeter.slid(to: tab, record)
            if changed { onArrive(tab) }
            return moving
        }
        if settled != tab && abs(p - goal) < Self.commitDistance {
            settled = tab
            onArrive(tab)
        }
        return true
    }

    private func start() {
        if !moving { moving = true }
        guard drives, !ticking else { return }
        ticking = true
        stamp = nil
        let ticker: TabTicker = TabTicker { [weak self] (now: CFTimeInterval, frame: Double) -> Bool in
            guard let self else { return false }
            let more: Bool = self.tick(at: now, frame: frame)
            if !more { self.ticking = false }
            return more
        }
        let link: CADisplayLink = CADisplayLink(target: ticker, selector: #selector(TabTicker.fire(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
    }
}
