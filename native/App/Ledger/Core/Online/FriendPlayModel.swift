import Foundation
import Observation
import SwiftUI
import UIKit
import GameCore
import OnlineLogic
import Businesses
import Simulation

enum ChatThreadKey: Hashable {
    case friend(String, String)
    case deal(String)
    case venture(String)

    var key: String {
        switch self {
        case .friend(let a, let b): return a < b ? "friend:\(a):\(b)" : "friend:\(b):\(a)"
        case .deal(let id): return "deal:\(id)"
        case .venture(let id): return "venture:\(id)"
        }
    }

    var allowsTyping: Bool {
        if case .friend = self { return true }
        return false
    }

    var channel: String { "thread:\(key)" }

    static func == (l: ChatThreadKey, r: ChatThreadKey) -> Bool { l.key == r.key }
    func hash(into h: inout Hasher) { h.combine(key) }
}

@MainActor protocol ChatThreadSource: AnyObject {
    var thread: ChatThreadKey { get }
    var messages: [MBChatMessage] { get }
    var deliveryLine: String? { get }
    var otherTyping: Bool { get }
    func send(_ text: String) async
    func retry(_ id: String) async
    func discard(_ id: String)
    func composerChanged(_ text: String)
    func open()
    func close()
}

@MainActor @Observable
final class ServerChatThread: ChatThreadSource {
    let thread: ChatThreadKey
    let me: String
    let other: String
    private(set) var messages: [MBChatMessage] = []
    private(set) var delivered = 0
    private(set) var read = 0
    private(set) var lastServerID = 0
    @ObservationIgnored private var ticket: LiveTicket?
    @ObservationIgnored private var serverIDs: [String: Int] = [:]
    @ObservationIgnored private var readTask: Task<Void, Never>?

    init(thread: ChatThreadKey, me: String, other: String) {
        self.thread = thread
        self.me = me
        self.other = other
    }

    private var client: SupabaseOnlineService? { OnlineBackend.shared as? SupabaseOnlineService }

    var otherTyping: Bool {
        thread.allowsTyping && OnlineLive.shared.typing(thread: thread.channel).contains(other)
    }

    var deliveryLine: String? {
        guard let last = messages.last(where: { (m: MBChatMessage) -> Bool in m.kind == .yours }), last.delivery == .sent,
              let id = serverIDs[last.id] else { return nil }
        if read >= id { return "Read" }
        if delivered >= id { return "Delivered" }
        return "Sent"
    }

    func open() {
        guard ticket == nil else { return }
        if thread.allowsTyping { OnlineLive.shared.watch(thread: thread.channel) }
        ticket = OnlineLive.shared.subscribe([.user(me)], screen: .other, owner: "chat:\(thread.key)") { [weak self] (e: LiveEvent) in
            guard let self else { return }
            guard e.isReset || e.isSafety || ((e.kind == "chat" || e.kind == "chat-read") && e.ref == self.thread.key) else { return }
            Task { await self.fetch() }
        }
        Task { await fetch() }
    }

    func close() {
        if let t = ticket { OnlineLive.shared.unsubscribe(t) }
        ticket = nil
        readTask?.cancel()
        if thread.allowsTyping { OnlineLive.shared.unwatch(thread: thread.channel) }
    }

    func composerChanged(_ text: String) {
        guard thread.allowsTyping, !text.isEmpty else { return }
        OnlineLive.shared.announceTyping(thread: thread.channel)
    }

    func send(_ text: String) async {
        let body: String = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        MBHaptics.play(.tick)
        let local: String = OnlineActions.shared.makeKey()
        messages.append(MBChatMessage(id: local, kind: .yours, text: body, delivery: .sending))
        await deliver(local, text: body)
    }

    func retry(_ id: String) async {
        guard let i = messages.firstIndex(where: { (m: MBChatMessage) -> Bool in m.id == id }) else { return }
        messages[i].delivery = .sending
        await deliver(id, text: messages[i].text)
    }

    func discard(_ id: String) {
        messages.removeAll { (m: MBChatMessage) -> Bool in m.id == id && m.delivery == .failed }
    }

    private func deliver(_ local: String, text: String) async {
        let key: String = thread.key
        let client: SupabaseOnlineService? = client
        let spec = WriteSpec(op: "send_chat", args: ["p_thread": .string(key), "p_text": .string(text), "p_request": .string(local)],
                             label: "Message", scope: "chat:\(key):\(local)", overlay: .mark("sending"), needsLiveLink: false,
                             timeToLive: thread.allowsTyping ? 21_600 : nil, expect: nil,
                             call: { () async throws -> JSONValue in
                                 guard let client else { throw OnlineError.offline }
                                 return try await client.sendChat(thread: key, text: text, key: local)
                             })
        let result: WriteResult = await OnlineActions.shared.perform(spec)
        guard let i = messages.firstIndex(where: { (m: MBChatMessage) -> Bool in m.id == local }) else { return }
        switch result {
        case .done(let r):
            withAnimation(MBMotion.fade) { messages[i].delivery = .sent }
            if let id = Self.number(r.raw, "id") {
                serverIDs[local] = id
                lastServerID = max(lastServerID, id)
            }
        case .rolledBack:
            messages[i].delivery = .failed
        case .pending:
            messages[i].delivery = .sending
        }
    }

    func fetch() async {
        guard let client else { return }
        guard let batch = try? await client.chatSince(thread: thread.key, after: lastServerID == 0 ? nil : lastServerID) else { return }
        if case .object(let o) = batch {
            if let d = o["delivered"].flatMap(Self.int) { withAnimation(MBMotion.fade) { delivered = d } }
            if let r = o["read"].flatMap(Self.int) { withAnimation(MBMotion.fade) { read = r } }
            append(o["messages"] ?? .null)
        } else {
            append(batch)
        }
        scheduleRead()
    }

    private func append(_ list: JSONValue) {
        guard case .array(let rows) = list else { return }
        for row in rows {
            guard case .object(let o) = row, let id = o["id"].flatMap(Self.int), id > lastServerID else { continue }
            lastServerID = id
            let from: String = Self.text(o["sender"] ?? o["from"])
            let body: String = Self.text(o["text"])
            let system: Bool = Self.text(o["kind"]) == "gift"
            if from == me {
                if serverIDs.values.contains(id) { continue }
                if let pending = messages.firstIndex(where: { (m: MBChatMessage) -> Bool in m.kind == .yours && m.delivery != .sent && m.text == body }) {
                    messages[pending].delivery = .sent
                    serverIDs[messages[pending].id] = id
                    continue
                }
                serverIDs["s\(id)"] = id
                messages.append(MBChatMessage(id: "s\(id)", kind: system ? .system : .yours, text: body, delivery: .sent))
            } else {
                withAnimation(MBMotion.enter) {
                    messages.append(MBChatMessage(id: "s\(id)", kind: system ? .system : .theirs, text: body, delivery: .sent))
                }
            }
        }
    }

    private func scheduleRead() {
        readTask?.cancel()
        let upTo: Int = lastServerID
        guard upTo > 0, let client else { return }
        let key: String = thread.key
        readTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled, self?.ticket != nil, UIApplication.shared.applicationState == .active else { return }
            try? await client.chatRead(thread: key, upTo: upTo)
        }
    }

    private static func text(_ v: JSONValue?) -> String {
        if case .string(let s)? = v { return s }
        return ""
    }

    private static func int(_ v: JSONValue) -> Int? {
        if case .number(let n) = v { return Int(n) }
        if case .string(let s) = v { return Int(s) }
        return nil
    }

    private static func number(_ v: JSONValue, _ field: String) -> Int? {
        if case .object(let o) = v, let f = o[field] { return int(f) }
        return int(v)
    }
}

@MainActor @Observable
final class ChatUnreadCounts {
    static let shared = ChatUnreadCounts()
    private(set) var byThread: [String: Int] = [:]
    @ObservationIgnored private var ticket: LiveTicket?

    var total: Int { byThread.values.reduce(0, +) }

    func count(_ thread: ChatThreadKey) -> Int { byThread[thread.key] ?? 0 }

    func start(accountID: String) {
        guard ticket == nil else { return }
        ticket = OnlineLive.shared.subscribe([.user(accountID)], screen: .other, owner: "chat-unread") { [weak self] (e: LiveEvent) in
            guard e.kind == "chat" || e.kind == "chat-read" || e.isReset else { return }
            Task { await self?.refetch() }
        }
        Task { await refetch() }
    }

    func stop() {
        if let t = ticket { OnlineLive.shared.unsubscribe(t) }
        ticket = nil
    }

    func refetch() async {
        guard let client = OnlineBackend.shared as? SupabaseOnlineService, let v = try? await client.chatUnread() else { return }
        var out: [String: Int] = [:]
        switch v {
        case .array(let rows):
            for row in rows {
                if case .object(let o) = row, case .string(let t)? = o["thread"], case .number(let n)? = o["unread"] { out[t] = Int(n) }
            }
        case .object(let o):
            for (k, value) in o { if case .number(let n) = value { out[k] = Int(n) } }
        default: break
        }
        byThread = out
    }
}

@MainActor @Observable
final class FriendPresence {
    static let shared = FriendPresence()
    private(set) var lastSeen: [String: Double] = [:]
    @ObservationIgnored private var watchers = 0
    @ObservationIgnored private var loop: Task<Void, Never>?

    func isOnline(_ id: String, now: Double = Date().timeIntervalSince1970) -> Bool {
        guard let t = lastSeen[id] else { return false }
        return now - t < 150
    }

    func begin() {
        watchers += 1
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refetch()
                try? await Task.sleep(nanoseconds: 45_000_000_000)
            }
        }
    }

    func end() {
        watchers = max(0, watchers - 1)
        guard watchers == 0 else { return }
        loop?.cancel()
        loop = nil
    }

    func refetch() async {
        guard let client = OnlineBackend.shared as? SupabaseOnlineService, let v = try? await client.friendsPresence() else { return }
        guard case .array(let rows) = v else { return }
        var out: [String: Double] = [:]
        for row in rows {
            guard case .object(let o) = row, case .string(let id)? = o["id"] ?? o["player_id"] else { continue }
            if case .number(let t)? = o["last_seen"] { out[id] = t }
            else if case .string(let s)? = o["last_seen"], let d = ISO8601DateFormatter().date(from: s) { out[id] = d.timeIntervalSince1970 }
        }
        lastSeen = out
    }
}

@MainActor @Observable
final class FriendPlayModel {
    static let shared = FriendPlayModel()
    private static let key = "ledger.friendplay.v1"

    struct Saved: Codable, Equatable {
        var raceWeek = 0
        var base = 0.0
        var growth = 0.0
        var pendingWeek = 0
        var pendingGrowth = 0.0
        var lastGiftDay = 0
        var goalWeek = 0
        var counted: [Int] = []
        var mine = 0.0
        var claimedGoalWeek = 0
    }

    private(set) var saved: Saved
    private(set) var race: [RaceEntry] = []
    private(set) var lastPlace: Int?
    private(set) var lastReward = 0
    private(set) var goal: GoalState?
    private(set) var loaded = false

    private init() {
        if let d = UserDefaults.standard.data(forKey: Self.key), let s = try? JSONDecoder().decode(Saved.self, from: d) { saved = s } else { saved = Saved() }
    }

    private func persist() {
        if let d = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(d, forKey: Self.key) }
    }

    var canGift: Bool { GiftRules.canSend(lastSentDay: saved.lastGiftDay, today: GameStore.calendarDay()) }

    func markGift() {
        saved.lastGiftDay = GameStore.calendarDay()
        persist()
    }

    var goalClaimable: Bool { (goal?.met ?? false) && !(goal?.reward.isEmpty ?? true) && saved.claimedGoalWeek != goal?.week }

    func refresh(engine: GameEngine?, friends: [PlayerProfile], service: any FriendPlayService) async {
        let today: Int = GameStore.calendarDay()
        let week: Int = FriendRace.week(ofDay: today)
        var changed = false
        if let e = engine {
            let nw: Double = e.leaderboardSubmission(playerID: "me").netWorth
            if saved.raceWeek != week {
                if saved.raceWeek != 0 { saved.pendingWeek = saved.raceWeek; saved.pendingGrowth = saved.growth }
                saved.raceWeek = week
                saved.base = nw
                saved.growth = 0
                changed = true
            } else if saved.base <= 0, nw > 0 {
                saved.base = nw
                changed = true
            } else {
                let g: Double = FriendRace.growth(base: saved.base, now: nw)
                if g != saved.growth { saved.growth = g; changed = true }
            }
            if saved.goalWeek != week {
                saved.goalWeek = week
                saved.counted = []
                saved.mine = 0
                changed = true
            }
            if !saved.counted.contains(e.state.week) {
                saved.counted.append(e.state.week)
                saved.mine += SharedGoalRules.contribution(e.state)
                changed = true
            }
        }
        if changed { persist() }
        if engine != nil {
            try? await service.submitRaceScore(week: week, growth: saved.growth)
            try? await service.submitGoalUnits(week: week, units: saved.mine)
            if saved.pendingWeek != 0 { try? await service.submitRaceScore(week: saved.pendingWeek, growth: saved.pendingGrowth) }
        }
        let others: [RaceEntry] = (try? await service.raceEntries(week: week, day: today, friends: friends)) ?? []
        race = FriendRace.standings([RaceEntry(id: "me", name: "You", growth: saved.growth, isYou: true)] + others)
        if saved.pendingWeek != 0 {
            let past: [RaceEntry] = (try? await service.raceEntries(week: saved.pendingWeek, day: saved.pendingWeek * 7 + 6, friends: friends)) ?? []
            let field: [RaceEntry] = past + [RaceEntry(id: "me", name: "You", growth: saved.pendingGrowth, isYou: true)]
            lastPlace = FriendRace.place(of: "me", in: field)
            lastReward = FriendRace.reward(place: lastPlace, racers: field.count)
            if lastReward == 0 { saved.pendingWeek = 0; persist() }
        } else {
            lastPlace = nil
            lastReward = 0
        }
        let mates: [Double] = (try? await service.groupContributions(week: week, day: today, friends: friends)) ?? []
        goal = SharedGoalRules.state(week: week, members: friends.count + 1, contributions: [saved.mine] + mates, owned: SeasonModel.shared.pass.owned)
        loaded = true
    }

    func claimRace() async -> Int {
        guard saved.pendingWeek != 0, lastReward > 0 else { return 0 }
        if StoreSession.shared.isServerBacked {
            // The server works out the place from the scores it holds and pays once per week.
            let out = await StoreSession.shared.claimRaceGold(week: saved.pendingWeek)
            if out.settled {
                saved.pendingWeek = 0
                persist()
                lastReward = 0
            }
            return out.gold
        }
        let gold: Int = lastReward
        saved.pendingWeek = 0
        persist()
        lastReward = 0
        StoreSession.shared.receiveDaily(boxes: 0, gold: gold)
        return gold
    }

    func claimGoal(service: any FriendPlayService) async -> String? {
        guard goalClaimable, let g = goal else { return nil }
        let week: Int = g.week
        let spec = WriteSpec(op: "claim_friend_goal", args: ["p_week": .number(Double(week))], label: "Shared goal", scope: "goal:\(week)",
                             overlay: .remove, needsLiveLink: true, timeToLive: nil, expect: nil,
                             call: { () async throws -> JSONValue in .bool(try await service.claimGoalReward(week: week)) })
        guard case .done(let out) = await OnlineActions.shared.perform(spec) else { return nil }
        let granted: Bool = out.raw == .bool(true)
        saved.claimedGoalWeek = g.week
        persist()
        guard granted else { return nil }
        SeasonModel.shared.grantOwned(g.reward)
        return GoldCosmetics.cosmetic(g.reward)?.item.title ?? "a cosmetic"
    }
}
