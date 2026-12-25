import Foundation
import UIKit
import GameCore

enum AnalyticsName: String, CaseIterable, Codable, Sendable {
    case sessionStart = "session_start"
    case sessionEnd = "session_end"
    case funnelStart = "funnel_start"
    case funnelFace = "funnel_face"
    case funnelName = "funnel_name"
    case funnelCountry = "funnel_country"
    case funnelCompany = "funnel_company"
    case funnelNextDay = "funnel_next_day"
    case funnelFirstSale = "funnel_first_sale"
    case tutorialStep = "tutorial_step"
    case tutorialDone = "tutorial_done"
    case weekSnapshot = "week_snapshot"
    case bankruptcy
    case decisionAnswered = "decision_answered"
    case decisionExpired = "decision_expired"
    case storeView = "store_view"
    case purchaseStart = "purchase_start"
    case purchaseDone = "purchase_done"
    case purchaseFail = "purchase_fail"
    case goldSpend = "gold_spend"
    case serverError = "server_error"
    case slowScreen = "slow_screen"
    case dayTiming = "day_timing"
    case pushOpen = "push_open"
    case pushLocal = "push_local"
}

enum AnalyticsValue: Codable, Equatable, Sendable {
    case int(Int)
    case number(Double)
    case text(String)

    static let textLimit = 200

    var wire: Any {
        switch self {
        case .int(let v): return v
        case .number(let v): return v.isFinite ? v : 0
        case .text(let v): return String(v.prefix(Self.textLimit))
        }
    }

    init(from decoder: any Decoder) throws {
        let box = try decoder.singleValueContainer()
        if let v = try? box.decode(Int.self) { self = .int(v) }
        else if let v = try? box.decode(Double.self) { self = .number(v) }
        else { self = .text(try box.decode(String.self)) }
    }

    func encode(to encoder: any Encoder) throws {
        var box = encoder.singleValueContainer()
        switch self {
        case .int(let v): try box.encode(v)
        case .number(let v): try box.encode(v.isFinite ? v : 0)
        case .text(let v): try box.encode(v)
        }
    }
}

struct AnalyticsEvent: Codable, Equatable, Sendable, Identifiable {
    var id = UUID()
    var name: AnalyticsName
    var session: UUID
    var at: Double
    var build: Int
    var props: [String: AnalyticsValue]

    var wire: [String: Any] {
        ["name": name.rawValue, "session": session.uuidString, "at": at, "build": build, "props": props.mapValues { (v: AnalyticsValue) -> Any in v.wire }]
    }
}

struct AnalyticsQueue: Equatable, Sendable {
    static let capacity = 500
    static let batchSize = 50
    static let sendSize = 20
    static let maxAge: Double = 7 * 86_400

    private(set) var events: [AnalyticsEvent] = []

    var batch: [AnalyticsEvent] { Array(events.prefix(Self.batchSize)) }
    var isFull: Bool { events.count >= Self.sendSize }

    init(events: [AnalyticsEvent] = []) {
        self.events = Array(events.suffix(Self.capacity))
    }

    mutating func add(_ event: AnalyticsEvent) {
        events.append(event)
        if events.count > Self.capacity { events.removeFirst(events.count - Self.capacity) }
    }

    mutating func prune(now: Double) {
        events.removeAll { (e: AnalyticsEvent) -> Bool in now - e.at > Self.maxAge }
    }

    mutating func remove(_ sent: [AnalyticsEvent]) {
        let ids = Set(sent.map(\.id))
        events.removeAll { (e: AnalyticsEvent) -> Bool in ids.contains(e.id) }
    }

    mutating func countAgain(call: String, kind: String, skipping busy: Set<UUID>) -> Bool {
        guard let i = events.lastIndex(where: { (e: AnalyticsEvent) -> Bool in
            e.name == .serverError && !busy.contains(e.id) && e.props["call"] == .text(call) && e.props["kind"] == .text(kind)
        }), case .some(.int(let n)) = events[i].props["count"] else { return false }
        events[i].props["count"] = .int(n + 1)
        return true
    }
}

@MainActor
final class Analytics {
    typealias Sender = @Sendable ([AnalyticsEvent]) async throws -> Void

    static let shared = Analytics(
        collecting: Analytics.collects(arguments: ProcessInfo.processInfo.arguments,
                                       underTest: NSClassFromString("XCTestCase") != nil, debugBuild: Analytics.isDebugBuild),
        file: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Ledger/analytics.json"),
        defaults: .standard)

    static let sessionGap: Double = 300
    static let interval: Double = 60
    static let slowScreenMs = 400
    static let slowLaunchMs = 3000
    private static let roundsPerFlush = 4
    private static let refusalLimit = 5
    private static let onceKey = "analytics.once"
    private static let lastStepKey = "analytics.lastStep"

    nonisolated static var isDebugBuild: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    nonisolated static func collects(arguments: [String], underTest: Bool, debugBuild: Bool) -> Bool {
        guard !underTest, !debugBuild else { return false }
        return !arguments.contains { (a: String) -> Bool in
            a.hasPrefix("-showcase") || a.hasPrefix("-ui-") || a == "-seedSave" || a == "-popupGallery"
        }
    }

    static let offKey = "analytics.off"

    var sharing: Bool {
        get { !defaults.bool(forKey: Self.offKey) }
        set {
            defaults.set(!newValue, forKey: Self.offKey)
            if !newValue { clear() }
        }
    }

    let collecting: Bool
    private(set) var queue: AnalyticsQueue
    private let file: URL?
    private let defaults: UserDefaults
    private let clock: () -> Double
    private let build: Int
    private let writer = DispatchQueue(label: "ledger.analytics", qos: .utility)
    private var sender: Sender?
    private var timer: Task<Void, Never>?
    private var saving: Task<Void, Never>?
    private var sending: Set<UUID> = []
    private var isSending = false
    private var refusals = 0
    private var session = UUID()
    private var activeSince: Double?
    private var activeSeconds: Double = 0
    private var leftAt: Double?

    init(collecting: Bool, file: URL?, defaults: UserDefaults, build: Int = Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0,
         clock: @escaping () -> Double = { Date().timeIntervalSince1970 }) {
        self.collecting = collecting
        self.file = file
        self.defaults = defaults
        self.build = build
        self.clock = clock
        let stored: [AnalyticsEvent] = collecting
            ? file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([AnalyticsEvent].self, from: $0) } ?? [] : []
        queue = AnalyticsQueue(events: stored)
    }

    func start(sender: @escaping Sender) {
        self.sender = sender
        guard collecting, timer == nil else { return }
        timer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(Analytics.interval * 1e9))
                guard let self else { return }
                if self.activeSince != nil { await self.flush() }
            }
        }
    }

    func track(_ name: AnalyticsName, _ props: [String: AnalyticsValue] = [:]) {
        guard collecting, sharing else { return }
        queue.add(AnalyticsEvent(name: name, session: session, at: clock(), build: build, props: props))
        scheduleSave()
        if queue.isFull, sender != nil, !isSending { Task { await flush() } }
    }

    func funnel(_ name: AnalyticsName) {
        once(name.rawValue, step: name.rawValue, name)
    }

    func tutorial(step: String?) {
        guard let step else { return }
        once("tutorial." + step, step: "tutorial_" + step, .tutorialStep, ["step": .text(step)])
    }

    func tutorialDone() {
        once(AnalyticsName.tutorialDone.rawValue, step: AnalyticsName.tutorialDone.rawValue, .tutorialDone)
    }

    private func once(_ key: String, step: String, _ name: AnalyticsName, _ props: [String: AnalyticsValue] = [:]) {
        guard collecting else { return }
        var done: [String] = defaults.stringArray(forKey: Self.onceKey) ?? []
        guard !done.contains(key) else { return }
        done.append(key)
        defaults.set(done, forKey: Self.onceKey)
        defaults.set(step, forKey: Self.lastStepKey)
        track(name, props)
    }

    func sessionBegan() {
        guard activeSince == nil else { return }
        let now: Double = clock()
        let resumed: Bool = leftAt.map { (t: Double) -> Bool in now - t <= Self.sessionGap } ?? false
        activeSince = now
        guard !resumed else { return }
        session = UUID()
        activeSeconds = 0
        track(.sessionStart)
    }

    func sessionEnded() {
        guard let since = activeSince else { return }
        let now: Double = clock()
        activeSeconds += max(0, now - since)
        activeSince = nil
        leftAt = now
        var props: [String: AnalyticsValue] = ["seconds": .int(Int(saturating: activeSeconds.rounded()))]
        if let step = defaults.string(forKey: Self.lastStepKey) { props["last_step"] = .text(step) }
        track(.sessionEnd, props)
        saveNow()
    }

    func background() {
        sessionEnded()
        guard collecting, !queue.events.isEmpty else { return }
        var task: UIBackgroundTaskIdentifier = .invalid
        task = UIApplication.shared.beginBackgroundTask(withName: "ledger.analytics") {
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
        Task {
            await flush()
            if task != .invalid { UIApplication.shared.endBackgroundTask(task); task = .invalid }
        }
    }

    func serverFailed(call: String, kind: String) {
        guard collecting else { return }
        if queue.countAgain(call: call, kind: kind, skipping: sending) { scheduleSave() }
        else { track(.serverError, ["call": .text(call), "kind": .text(kind), "count": .int(1)]) }
    }

    func screenTook(_ screen: String, seconds: Double, limitMs: Int = Analytics.slowScreenMs) {
        let ms: Int = Int(saturating: (seconds * 1000).rounded())
        guard ms >= limitMs else { return }
        track(.slowScreen, ["screen": .text(screen), "ms": .int(ms)])
    }

    func flush() async {
        guard collecting, !isSending, let sender else { return }
        isSending = true
        defer { isSending = false; sending = [] }
        queue.prune(now: clock())
        for _ in 0..<Self.roundsPerFlush {
            let batch: [AnalyticsEvent] = queue.batch
            guard !batch.isEmpty else { break }
            sending = Set(batch.map(\.id))
            do {
                try await sender(batch)
                queue.remove(batch)
                refusals = 0
            } catch {
                if Self.refused(error) {
                    refusals += 1
                    if refusals >= Self.refusalLimit { queue.remove(batch); refusals = 0 }
                }
                break
            }
        }
        saveNow()
    }

    nonisolated static func refused(_ error: any Error) -> Bool {
        if case OnlineError.rejected = error { return true }
        return false
    }

    func clear() {
        queue = AnalyticsQueue()
        saveNow()
    }

    private func scheduleSave() {
        guard saving == nil else { return }
        saving = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            self?.saveNow()
        }
    }

    func saveNow() {
        saving?.cancel()
        saving = nil
        guard collecting, let file else { return }
        let events: [AnalyticsEvent] = queue.events
        writer.async {
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? JSONEncoder().encode(events).write(to: file, options: .atomic)
        }
    }

    func waitForWrites() {
        writer.sync {}
    }

    nonisolated static func callName(path: String) -> String {
        let parts: [String] = path.split(separator: "/").map(String.init)
        guard let area = parts.first else { return "unknown" }
        if area == "storage" { return "storage" }
        if parts.count >= 4, parts[2] == "rpc" { return parts[3] }
        return parts.count >= 3 ? parts[2] : area
    }

    nonisolated static func failureKind(_ error: any Error) -> String? {
        if error is CancellationError { return nil }
        guard let online = error as? OnlineError else { return "transport" }
        switch online {
        case .notSignedIn, .cancelled: return nil
        default: return String(String(describing: online).prefix { (c: Character) -> Bool in c != "(" })
        }
    }

    nonisolated static func report(failure error: any Error, path: String) {
        let call: String = callName(path: path)
        guard call != "track_events", let kind = failureKind(error) else { return }
        Task { @MainActor in Analytics.shared.serverFailed(call: call, kind: kind) }
    }
}
