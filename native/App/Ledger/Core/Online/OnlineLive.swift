import Foundation
import Observation
import OnlineLogic
import SwiftUI

struct LiveTicket: Hashable, Sendable {
    let id: Int
}

struct LiveEvent: Equatable, Sendable {
    var topic: LiveTopic
    var kind: String
    var ref: String

    static let resetKind = "reset"
    static let safetyKind = "safety"
    static var reset: LiveEvent { LiveEvent(topic: .world, kind: resetKind, ref: "") }
    static var safety: LiveEvent { LiveEvent(topic: .world, kind: safetyKind, ref: "") }
    var isReset: Bool { kind == Self.resetKind }
    var isSafety: Bool { kind == Self.safetyKind }
}

struct LiveDependencies {
    var makeSocket: @MainActor () -> any LiveSocketing
    var fetch: @MainActor (Int?, [String]) async throws -> LiveBatch
    var token: @MainActor () async -> String?
    var accountID: @MainActor () -> String?
    var quality: @MainActor () -> LinkQuality
    var constrained: @MainActor () -> Bool
    var lowPower: @MainActor () -> Bool
    var now: @MainActor () -> Double
    var sleep: @Sendable (Double) async -> Void
    var random: @MainActor () -> Double

    @MainActor static var live: LiveDependencies {
        LiveDependencies(
            makeSocket: { RealtimeSocket() },
            fetch: { _, _ in throw URLError(.notConnectedToInternet) },
            token: { nil },
            accountID: { nil },
            quality: { OnlineLink.shared.quality },
            constrained: { OnlineLink.shared.constrained },
            lowPower: { MBMotionContext.shared.lowPower },
            now: { ProcessInfo.processInfo.systemUptime },
            sleep: { try? await Task.sleep(nanoseconds: UInt64(max(0, $0) * 1_000_000_000)) },
            random: { Double.random(in: 0...1) }
        )
    }
}

@MainActor
@Observable
final class OnlineLive {
    static let shared = OnlineLive()

    private(set) var socketUp = false
    private(set) var cursor = 0
    private(set) var typingNow: [String: Set<String>] = [:]
    private(set) var updated: [String: Date] = [:]

    @ObservationIgnored private var deps: LiveDependencies
    @ObservationIgnored private var entries: [Int: Entry] = [:]
    @ObservationIgnored private var nextTicket = 0
    @ObservationIgnored private var socket: (any LiveSocketing)?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private var connecting: Task<Void, Never>?
    @ObservationIgnored private var rejoin: Task<Void, Never>?
    @ObservationIgnored private var reconnect: Task<Void, Never>?
    @ObservationIgnored private var retry: Task<Void, Never>?
    @ObservationIgnored private var grace: Task<Void, Never>?
    @ObservationIgnored private var poller: Task<Void, Never>?
    @ObservationIgnored private var safety: Task<Void, Never>?
    @ObservationIgnored private var pollRunning: Double?
    @ObservationIgnored private var safetyRunning: Double?
    @ObservationIgnored private var joinedTopics: Set<LiveTopic> = []
    @ObservationIgnored private var watchedThreads: Set<String> = []
    @ObservationIgnored private var typingExpiry: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var lastAnnounce: [String: Double] = [:]
    @ObservationIgnored private var phase: ScenePhase = .active
    @ObservationIgnored private var graceExpired = false
    @ObservationIgnored private var failures = 0
    @ObservationIgnored private var attempt = 0
    @ObservationIgnored private(set) var socketDown = false

    private static let topicLimit = 12
    private static let rejoinDebounce = 0.3
    private static let graceSeconds = 20.0
    private static let fallbackSeconds = 600.0
    private static let failureLimit = 3
    private static let typingLife = 4.0
    private static let typingGap = 2.5
    private static let coalesceWindow = 1.5

    private final class Entry {
        let topics: Set<LiveTopic>
        let screen: LiveScreenKind
        let owner: String
        let handler: @MainActor (LiveEvent) -> Void
        var lastFire = -1_000_000_000.0
        var pending: LiveEvent?
        var trailing: Task<Void, Never>?

        init(topics: Set<LiveTopic>, screen: LiveScreenKind, owner: String, handler: @escaping @MainActor (LiveEvent) -> Void) {
            self.topics = topics
            self.screen = screen
            self.owner = owner
            self.handler = handler
        }
    }

    init() {
        deps = .live
    }

    init(dependencies: LiveDependencies) {
        deps = dependencies
    }

    func configure(accountID: @escaping @MainActor () -> String?, token: @escaping @MainActor () async -> String?,
                   fetch: @escaping @MainActor (Int?, [String]) async throws -> LiveBatch) {
        deps.accountID = accountID
        deps.token = token
        deps.fetch = fetch
        reevaluate()
    }

    var environment: LiveEnvironment {
        LiveEnvironment(socketUp: socketUp, foreground: phase == .active, lowPower: deps.lowPower(),
                        constrained: deps.constrained(), screen: topScreen)
    }

    var pollInterval: Double? { LiveCadence.pollInterval(environment) }

    func subscribe(_ topics: Set<LiveTopic>, screen: LiveScreenKind, owner: String,
                   handler: @escaping @MainActor (LiveEvent) -> Void) -> LiveTicket {
        nextTicket += 1
        entries[nextTicket] = Entry(topics: topics, screen: screen, owner: owner, handler: handler)
        reevaluate()
        return LiveTicket(id: nextTicket)
    }

    func unsubscribe(_ ticket: LiveTicket) {
        guard let entry = entries.removeValue(forKey: ticket.id) else { return }
        entry.trailing?.cancel()
        reevaluate()
    }

    func typing(thread: String) -> Set<String> {
        typingNow[thread] ?? []
    }

    func watch(thread: String) {
        watchedThreads.insert(thread)
        if socketUp { socket?.joinThread(thread) }
    }

    func unwatch(thread: String) {
        watchedThreads.remove(thread)
        if socketUp { socket?.leaveThread(thread) }
    }

    func announceTyping(thread: String) {
        guard socketUp, phase == .active, let account = deps.accountID() else { return }
        let now = deps.now()
        if let last = lastAnnounce[thread], now - last < Self.typingGap { return }
        lastAnnounce[thread] = now
        if !watchedThreads.contains(thread) { watch(thread: thread) }
        socket?.sendTyping(thread: thread, from: account)
    }

    func setScene(_ newPhase: ScenePhase) {
        phase = newPhase
        grace?.cancel()
        grace = nil
        if newPhase == .active {
            graceExpired = false
        } else {
            grace = Task { [weak self] in
                guard let self else { return }
                await self.deps.sleep(Self.graceSeconds)
                guard !Task.isCancelled else { return }
                self.grace = nil
                self.graceExpired = true
                self.reevaluate()
            }
        }
        reevaluate()
    }

    func linkChanged() {
        reevaluate()
    }

    func markUpdated(_ owner: String) {
        updated[owner] = Date()
    }

    func handle(_ event: RealtimeEvent) {
        switch event {
        case .joined:
            failures = 0
            attempt = 0
            socketUp = true
            for thread in watchedThreads { socket?.joinThread(thread) }
            recomputeTimers()
            Task { await catchUp() }
        case .row(let row):
            cursor = max(cursor, row.id)
            dispatch(LiveEvent(topic: Self.topic(wire: row.topic), kind: row.kind, ref: row.ref))
        case .typing(let thread, let from):
            noteTyping(thread: thread, from: from)
        case .closed:
            socketLost()
        }
    }

    func pollOnce() async {
        let after: Int? = cursor > 0 ? cursor : nil
        guard let batch = try? await deps.fetch(after, fetchTopics()) else { return }
        apply(batch, hadCursor: after != nil)
    }

    func catchUp() async {
        await pollOnce()
    }

    private var topScreen: LiveScreenKind {
        guard let key = entries.keys.max(), let entry = entries[key] else { return .none }
        return entry.screen
    }

    private var shouldRun: Bool {
        deps.accountID() != nil && !graceExpired && deps.quality() != .offline && !entries.isEmpty
    }

    private func reevaluate() {
        if shouldRun {
            if socket == nil, !socketDown, connecting == nil, reconnect == nil {
                startConnect()
            } else if socket != nil {
                scheduleRejoin()
            }
        } else {
            closeSocket()
        }
        recomputeTimers()
    }

    private func joinFilter() -> [LiveTopic] {
        var set = Set(entries.values.flatMap(\.topics))
        if let account = deps.accountID() { set.insert(.user(account)) }
        let ordered = set.sorted { $0.wire < $1.wire }
        let user = ordered.filter { if case .user = $0 { return true } else { return false } }
        let rest = ordered.filter { if case .user = $0 { return false } else { return true } }
        return Array((user + rest).prefix(Self.topicLimit))
    }

    private func fetchTopics() -> [String] {
        Set(entries.values.flatMap(\.topics)).map(\.wire).sorted()
    }

    private func startConnect() {
        connecting = Task { [weak self] in
            guard let self else { return }
            let token = await self.deps.token()
            self.connecting = nil
            guard !Task.isCancelled, self.shouldRun, self.socket == nil else { return }
            guard let token else {
                self.socketLost()
                return
            }
            let fresh = self.deps.makeSocket()
            self.socket = fresh
            self.generation += 1
            let mine = self.generation
            fresh.connect(token: token)
            let filter = self.joinFilter()
            fresh.join(topics: filter)
            self.joinedTopics = Set(filter)
            self.listener = Task { [weak self] in
                for await event in fresh.events {
                    guard let self, self.generation == mine else { return }
                    self.handle(event)
                }
            }
        }
    }

    private func scheduleRejoin() {
        guard socket != nil, Set(joinFilter()) != joinedTopics else { return }
        rejoin?.cancel()
        rejoin = Task { [weak self] in
            guard let self else { return }
            await self.deps.sleep(Self.rejoinDebounce)
            guard !Task.isCancelled, let socket = self.socket else { return }
            let filter = self.joinFilter()
            self.joinedTopics = Set(filter)
            socket.join(topics: filter)
        }
    }

    private func closeSocket() {
        connecting?.cancel()
        connecting = nil
        rejoin?.cancel()
        rejoin = nil
        reconnect?.cancel()
        reconnect = nil
        dropSocket()
    }

    private func dropSocket() {
        generation += 1
        listener?.cancel()
        listener = nil
        socket?.close()
        socket = nil
        joinedTopics = []
        if socketUp { socketUp = false }
    }

    private func socketLost() {
        let wasUp = socketUp
        dropSocket()
        if wasUp {
            failures = 0
        } else {
            failures += 1
        }
        if failures >= Self.failureLimit {
            failures = 0
            attempt = 0
            socketDown = true
            retry?.cancel()
            retry = Task { [weak self] in
                guard let self else { return }
                await self.deps.sleep(Self.fallbackSeconds)
                guard !Task.isCancelled else { return }
                self.retry = nil
                self.socketDown = false
                self.reevaluate()
            }
        } else if shouldRun {
            let delay = Backoff.probe.delay(attempt: attempt, random: deps.random())
            attempt += 1
            reconnect?.cancel()
            reconnect = Task { [weak self] in
                guard let self else { return }
                await self.deps.sleep(delay)
                guard !Task.isCancelled else { return }
                self.reconnect = nil
                self.reevaluate()
            }
        }
        recomputeTimers()
    }

    private func apply(_ batch: LiveBatch, hadCursor: Bool) {
        if batch.reset, hadCursor {
            for entry in entries.values { deliver(entry, .reset) }
        }
        cursor = max(cursor, batch.cursor)
        guard hadCursor else { return }
        for row in batch.events {
            dispatch(LiveEvent(topic: Self.topic(wire: row.topic), kind: row.kind, ref: row.ref))
        }
    }

    private func dispatch(_ event: LiveEvent) {
        for entry in entries.values where entry.topics.contains(event.topic) {
            deliver(entry, event)
        }
    }

    private func deliver(_ entry: Entry, _ event: LiveEvent) {
        let now = deps.now()
        if LiveCadence.coalesce(lastRefetch: entry.lastFire, now: now) {
            entry.pending = nil
            fire(entry, event, at: now)
            return
        }
        entry.pending = event
        guard entry.trailing == nil else { return }
        let wait = max(0, Self.coalesceWindow - (now - entry.lastFire))
        entry.trailing = Task { [weak self, weak entry] in
            guard let self else { return }
            await self.deps.sleep(wait)
            guard !Task.isCancelled, let entry else { return }
            entry.trailing = nil
            guard let held = entry.pending else { return }
            entry.pending = nil
            self.fire(entry, held, at: self.deps.now())
        }
    }

    private func fire(_ entry: Entry, _ event: LiveEvent, at now: Double) {
        entry.lastFire = now
        entry.handler(event)
    }

    private func recomputeTimers() {
        let env = environment
        let wantPoll = entries.isEmpty || deps.accountID() == nil ? nil : LiveCadence.pollInterval(env)
        let wantSafety = entries.isEmpty ? nil : LiveCadence.safetyRefetch(env)
        if wantPoll != pollRunning {
            poller?.cancel()
            poller = nil
            pollRunning = wantPoll
            if let interval = wantPoll {
                poller = Task { [weak self] in
                    guard let self else { return }
                    if self.cursor == 0 { await self.pollOnce() }
                    while !Task.isCancelled {
                        let jitter = 1 + (self.deps.random() * 0.2 - 0.1)
                        await self.deps.sleep(interval * jitter)
                        guard !Task.isCancelled else { return }
                        await self.pollOnce()
                    }
                }
            }
        }
        if wantSafety != safetyRunning {
            safety?.cancel()
            safety = nil
            safetyRunning = wantSafety
            if let interval = wantSafety {
                safety = Task { [weak self] in
                    while !Task.isCancelled {
                        guard let self else { return }
                        await self.deps.sleep(interval)
                        guard !Task.isCancelled else { return }
                        for entry in self.entries.values { self.deliver(entry, .safety) }
                    }
                }
            }
        }
    }

    private func noteTyping(thread: String, from: String) {
        var set = typingNow[thread] ?? []
        set.insert(from)
        typingNow[thread] = set
        let key = thread + "|" + from
        typingExpiry[key]?.cancel()
        typingExpiry[key] = Task { [weak self] in
            guard let self else { return }
            await self.deps.sleep(Self.typingLife)
            guard !Task.isCancelled else { return }
            self.typingExpiry[key] = nil
            var current = self.typingNow[thread] ?? []
            current.remove(from)
            self.typingNow[thread] = current.isEmpty ? nil : current
        }
    }

    private static func topic(wire: String) -> LiveTopic {
        if wire.hasPrefix("u:") { return .user(String(wire.dropFirst(2))) }
        if wire.hasPrefix("exchange:") { return .exchangeBook(String(wire.dropFirst(9))) }
        switch wire {
        case "auctions": return .auctions
        case "market": return .market
        case "exchange": return .exchange
        case "startups": return .startups
        case "news": return .news
        default: return .world
        }
    }
}

private struct LiveModifier: ViewModifier {
    let topics: Set<LiveTopic>
    let screen: LiveScreenKind
    let refresh: @MainActor () async -> Void
    @State private var owner = UUID().uuidString

    func body(content: Content) -> some View {
        content
            .task {
                let live = OnlineLive.shared
                let id = owner
                let refresh = refresh
                let ticket = live.subscribe(topics, screen: screen, owner: id) { _ in
                    Task {
                        await refresh()
                        live.markUpdated(id)
                    }
                }
                await withTaskCancellationHandler {
                    try? await Task.sleep(nanoseconds: UInt64.max)
                } onCancel: {
                    Task { @MainActor in live.unsubscribe(ticket) }
                }
            }
            .onChange(of: OnlineLink.shared.quality) { _, quality in
                OnlineLive.shared.linkChanged()
                guard quality == .online else { return }
                let id = owner
                Task {
                    await refresh()
                    OnlineLive.shared.markUpdated(id)
                }
            }
    }
}

extension View {
    func mbLive(topics: Set<LiveTopic>, screen: LiveScreenKind, refresh: @escaping @MainActor () async -> Void) -> some View {
        modifier(LiveModifier(topics: topics, screen: screen, refresh: refresh))
    }
}
