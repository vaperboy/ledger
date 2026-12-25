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
    func send(_ text: String, id: String) async
    func retry(_ id: String) async
    func discard(_ id: String)
    func open()
    func close()
}

@MainActor @Observable
final class ServerChatThread: ChatThreadSource {
    let thread: ChatThreadKey
    let me: String
    let other: String
    let otherName: String
    let party: MBTalkParty
    private(set) var messages: [MBChatMessage] = []
    private(set) var delivered = 0
    private(set) var read = 0
    private(set) var lastServerID = 0
    private(set) var loaded = false
    @ObservationIgnored private var ticket: LiveTicket?
    @ObservationIgnored private var serverIDs: [String: Int] = [:]
    @ObservationIgnored private var readTask: Task<Void, Never>?

    init(thread: ChatThreadKey, me: String, other: String, otherName: String, party: MBTalkParty? = nil) {
        self.thread = thread
        self.me = me
        self.other = other
        self.otherName = otherName
        self.party = party ?? MBTalkParty(name: otherName, role: "Player")
    }

    private var client: SupabaseOnlineService? { OnlineBackend.shared as? SupabaseOnlineService }

    var deliveryLine: String? {
        guard let last = messages.last(where: { (m: MBChatMessage) -> Bool in m.kind == .yours }), last.delivery == .sent,
              let id = serverIDs[last.id] else { return nil }
        if read >= id { return "Read" }
        if delivered >= id { return "Delivered" }
        return "Sent"
    }

    var shown: [MBChatMessage] {
        var out: [MBChatMessage] = messages
        if let line = deliveryLine, let i = out.lastIndex(where: { (m: MBChatMessage) -> Bool in m.kind == .yours }) { out[i].receipt = line }
        return out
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

    func send(_ text: String, id local: String) async {
        let body: String = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        MBHaptics.play(.tick)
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
        var sentID: Int?
        var failed = false
        if let client {
            do { sentID = Self.number(try await client.sendChat(thread: key, kind: "text", body: text, data: [:], key: local), "id") } catch { failed = true }
        } else {
            failed = true
        }
        guard let i = messages.firstIndex(where: { (m: MBChatMessage) -> Bool in m.id == local }) else { return }
        if failed {
            messages[i].delivery = .failed
            return
        }
        withAnimation(MBMotion.fade) { messages[i].delivery = .sent }
        if let sentID { serverIDs[local] = sentID }
    }

    func fetch() async {
        defer { loaded = true }
        guard let client else { return }
        guard let batch = try? await client.chatSince(thread: thread.key, after: lastServerID == 0 ? nil : lastServerID) else { return }
        guard case .object(let o) = batch else { return }
        if case .object(let theirs)? = o["theirs"], case .object(let mark)? = theirs[other.lowercased()] ?? theirs[other] ?? (other.isEmpty ? theirs.values.first : nil) {
            if let d = mark["delivered"].flatMap(Self.int) { withAnimation(MBMotion.fade) { delivered = d } }
            if let r = mark["read"].flatMap(Self.int) { withAnimation(MBMotion.fade) { read = r } }
        }
        append(o["messages"] ?? .null)
        scheduleRead()
    }

    private func isMine(_ sender: String) -> Bool { sender.lowercased() == me.lowercased() }

    private func offerCard(_ o: [String: JSONValue], mine: Bool) -> MBChatOffer? {
        guard case .object(let d)? = o["data"], case .number(let amount)? = d["amount"] else { return nil }
        let line: String = Self.text(d["line"])
        let currency: String = Self.text(d["currency"])
        var rows: [MBChatOffer.Detail] = []
        if case .array(let list)? = d["details"] {
            for item in list {
                guard case .object(let r) = item else { continue }
                rows.append(MBChatOffer.Detail(label: Self.text(r["label"]), value: Self.text(r["value"])))
            }
        }
        let kindLine: String = mine ? "Your " + line.lowercased() : line + " from " + otherName
        return MBChatOffer(kindLine: kindLine, amount: amount, symbol: currency.isEmpty ? "" : currency + "\u{00A0}", unit: Self.text(d["unit"]), details: rows,
                           decision: Self.decision(d["decision"]))
    }

    private static func decision(_ v: JSONValue?) -> MBChatOffer.Decision? {
        guard case .string(let s)? = v else { return nil }
        return MBChatOffer.Decision(rawValue: s)
    }

    func append(_ list: JSONValue) {
        guard case .array(let rows) = list else { return }
        for row in rows {
            guard case .object(let o) = row, let id = o["id"].flatMap(Self.int), id > lastServerID else { continue }
            lastServerID = id
            let from: String = Self.text(o["sender"])
            let body: String = Self.text(o["body"])
            let kind: String = Self.text(o["kind"])
            let mine: Bool = isMine(from)
            if kind == "system" {
                if case .object(let d)? = o["data"], let decision = Self.decision(d["decision"]),
                   let card = messages.lastIndex(where: { (m: MBChatMessage) -> Bool in m.kind == .offer }) {
                    messages[card].offer?.decision = decision
                } else {
                    messages.append(MBChatMessage(id: "s\(id)", kind: .system, text: body, delivery: .sent))
                }
                continue
            }
            if kind == "offer" {
                guard let card = offerCard(o, mine: mine) else { continue }
                withAnimation(MBMotion.enter) {
                    messages.append(MBChatMessage(id: "s\(id)", kind: .offer, offer: card, delivery: .sent))
                }
                continue
            }
            if mine {
                if serverIDs.values.contains(id) { continue }
                if let pending = messages.firstIndex(where: { (m: MBChatMessage) -> Bool in m.kind == .yours && m.delivery != .sent && m.text == body }) {
                    messages[pending].delivery = .sent
                    serverIDs[messages[pending].id] = id
                    continue
                }
                serverIDs["s\(id)"] = id
                messages.append(MBChatMessage(id: "s\(id)", kind: .yours, text: body, delivery: .sent))
            } else {
                withAnimation(MBMotion.enter) {
                    messages.append(MBChatMessage(id: "s\(id)", kind: .theirs, sender: party, text: body, delivery: .sent))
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
    @ObservationIgnored private var account: String?

    var total: Int { byThread.values.reduce(0, +) }

    func count(_ thread: ChatThreadKey) -> Int { byThread[thread.key] ?? 0 }

    func start(accountID: String) {
        if account != accountID { stop() }
        guard ticket == nil else { Task { await refetch() }; return }
        account = accountID
        ticket = OnlineLive.shared.subscribe([.user(accountID)], screen: .other, owner: "chat-unread") { [weak self] (e: LiveEvent) in
            guard e.kind == "chat" || e.kind == "chat-read" || e.isReset else { return }
            Task { await self?.refetch() }
        }
        Task { await refetch() }
    }

    func stop() {
        if let t = ticket { OnlineLive.shared.unsubscribe(t) }
        ticket = nil
        account = nil
        byThread = [:]
    }

    func refetch() async {
        guard let client = OnlineBackend.shared as? SupabaseOnlineService, let v = try? await client.chatUnread() else { return }
        var out: [String: Int] = [:]
        if case .array(let rows) = v {
            for row in rows {
                if case .object(let o) = row, case .string(let t)? = o["thread"], case .number(let n)? = o["count"] { out[t] = Int(n) }
            }
        }
        byThread = out
    }
}

@MainActor @Observable
final class FriendPresenceWatch {
    static let shared = FriendPresenceWatch()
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
        guard case .object(let root) = v, case .array(let rows)? = root["friends"] else { return }
        var out: [String: Double] = [:]
        for row in rows {
            guard case .object(let o) = row, case .string(let id)? = o["playerID"], case .number(let t)? = o["lastSeen"] else { continue }
            out[id] = t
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
        var baseWeek: Int? = nil
        var boughtBase: Double? = nil
        var span: Int? = nil
        var pendingSpan: Int? = nil

        var average: Double { FriendRace.raceAverage(growth, weeks: span ?? 1) }
        var pendingAverage: Double { FriendRace.raceAverage(pendingGrowth, weeks: pendingSpan ?? 1) }
        var mineAverage: Double {
            let weeks: Int = (counted.last ?? 0) - (counted.first ?? 0) + 1
            return FriendRace.perWeek(mine, weeks: weeks).rounded()
        }
    }

    private(set) var saved: Saved
    private(set) var race: [RaceEntry] = []
    private(set) var lastPlace: Int?
    private(set) var lastReward = 0
    private(set) var goal: GoalState?
    private(set) var challenges: [FriendChallenge] = []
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

    func submitWeek(engine: GameEngine?, service: any FriendPlayService) async {
        let today: Int = GameStore.calendarDay()
        let week: Int = FriendRace.week(ofDay: today)
        var changed = false
        if let e = engine {
            let nw: Double = e.leaderboardSubmission(playerID: "me").netWorth
            if saved.raceWeek != week {
                if saved.raceWeek != 0 { saved.pendingWeek = saved.raceWeek; saved.pendingGrowth = saved.growth; saved.pendingSpan = saved.span }
                saved.raceWeek = week
                saved.base = nw
                saved.boughtBase = MoneyPacks.bought(e.state)
                saved.growth = 0
                saved.baseWeek = e.state.week
                saved.span = 0
                changed = true
            } else if saved.base <= 0, nw > 0 {
                saved.base = nw
                saved.boughtBase = MoneyPacks.bought(e.state)
                saved.baseWeek = e.state.week
                changed = true
            } else {
                if saved.boughtBase == nil { saved.boughtBase = MoneyPacks.bought(e.state); changed = true }
                let bought: Double = MoneyPacks.bought(e.state) - (saved.boughtBase ?? 0)
                let g: Double = FriendRace.growth(base: saved.base, now: nw, bought: bought)
                if g != saved.growth { saved.growth = g; changed = true }
                if saved.baseWeek == nil { saved.baseWeek = e.state.week; changed = true }
                let played: Int = e.state.week - (saved.baseWeek ?? e.state.week)
                if played != saved.span { saved.span = played; changed = true }
            }
            if saved.goalWeek != week {
                saved.goalWeek = week
                saved.counted = []
                saved.mine = 0
                changed = true
            }
            if !saved.counted.contains(e.state.week) {
                let gap: Int = max(1, e.state.week - (saved.counted.last ?? e.state.week - 1))
                saved.counted.append(e.state.week)
                saved.mine += SharedGoalRules.contribution(e.state) * Double(gap)
                changed = true
            }
        }
        if changed { persist() }
        if let e = engine {
            let gameWeek: Int = max(0, e.state.week)
            try? await service.submitRaceScore(week: week, growth: saved.growth, gameWeek: gameWeek)
            try? await service.submitGoalUnits(week: week, units: saved.mine, gameWeek: gameWeek)
            if saved.pendingWeek != 0 { try? await service.submitRaceScore(week: saved.pendingWeek, growth: saved.pendingGrowth, gameWeek: gameWeek) }
        }
    }

    static func lastWeek(_ others: [RaceEntry]?, average: Double) -> (place: Int?, reward: Int)? {
        guard let others else { return nil }
        let field: [RaceEntry] = others + [RaceEntry(id: "me", name: "You", growth: average, isYou: true)]
        let place: Int? = FriendRace.place(of: "me", in: field)
        return (place, FriendRace.reward(place: place, racers: field.count))
    }

    func refresh(engine: GameEngine?, friends: [PlayerProfile], service: any FriendPlayService) async {
        let today: Int = GameStore.calendarDay()
        let week: Int = FriendRace.week(ofDay: today)
        await submitWeek(engine: engine, service: service)
        if let others = try? await service.raceEntries(week: week, day: today, friends: friends) {
            race = FriendRace.standings([RaceEntry(id: "me", name: "You", growth: saved.average, isYou: true)] + others)
        }
        if saved.pendingWeek != 0 {
            let past: [RaceEntry]? = try? await service.raceEntries(week: saved.pendingWeek, day: saved.pendingWeek * 7 + 6, friends: friends)
            if let result = Self.lastWeek(past, average: saved.pendingAverage) {
                lastPlace = result.place
                lastReward = result.reward
                if result.reward == 0 { saved.pendingWeek = 0; persist() }
            }
        } else {
            lastPlace = nil
            lastReward = 0
        }
        let mates: [Double] = (try? await service.groupContributions(week: week, day: today, friends: friends)) ?? []
        goal = SharedGoalRules.state(week: week, members: friends.count + 1, contributions: [saved.mineAverage] + mates, owned: SeasonModel.shared.pass.owned)
        await refreshChallenges(service: service)
        loaded = true
    }

    func claimRace() async -> Int {
        guard saved.pendingWeek != 0, lastReward > 0 else { return 0 }
        if StoreSession.shared.isServerBacked {
            let out = await StoreSession.shared.claimRaceGold(week: saved.pendingWeek)
            if out.settled {
                saved.pendingWeek = 0
                persist()
                lastReward = 0
            }
            return out.gold
        }
        let gold: Int = lastReward
        let week: Int = saved.pendingWeek
        saved.pendingWeek = 0
        persist()
        lastReward = 0
        StoreSession.shared.receiveAccount(.raceWeek(week: week, gold: gold))
        return gold
    }

    func refreshChallenges(service: any FriendPlayService) async {
        guard let list = try? await service.challenges() else { return }
        challenges = ChallengeRules.ordered(list)
    }

    func claimChallenge(_ id: String, service: any FriendPlayService) async -> Int {
        let out = await StoreSession.shared.claimChallengeGold(id)
        if out.settled { await refreshChallenges(service: service) }
        return out.gold
    }

    func claimGoal(service: any FriendPlayService) async -> String? {
        guard goalClaimable, let g = goal else { return nil }
        let week: Int = g.week
        let spec = WriteSpec(op: "claim_friend_goal", args: ["p_week": .number(Double(week))], label: "Shared goal", scope: "goal:\(week)",
                             overlay: .remove, expect: nil,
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
