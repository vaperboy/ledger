import Foundation
import Observation
import CoreGraphics
import Simulation

@MainActor
@Observable
final class MBEventCenter {
    private(set) var toasts: [MBEvent] = []
    @ObservationIgnored private var diverts: [MBEventFamily: (token: UUID, sink: (MBEvent) -> Void)] = [:]
    private(set) var cards: [MBEvent] = []
    private var waiting: [MBEvent] = []
    private(set) var heldToasts: [MBEvent] = []
    private(set) var heldCards: [MBEvent] = []
    private(set) var isHolding = false
    private(set) var dayRunning = false
    private(set) var openTasks: Set<String> = []
    private(set) var coveredByStage = false
    private(set) var startCovers = false
    private(set) var stage: MBEvent?
    private(set) var waitingAlarms: [MBEvent] = []
    private(set) var waitingMoments: [MBEvent] = []
    private(set) var gridEffect: MBGridEffect?
    private(set) var cashStage: MBCashStage = .ok
    private(set) var gameOverStarted: Date?
    private(set) var homeBadge: Int = 0
    var onHome: Bool = true {
        didSet { if onHome { homeBadge = 0 } }
    }
    var saveKey: String = ""

    struct StoredAlarm: Codable, Equatable {
        var id: String
        var row: String
        var title: String
        var text: String
        var amount: Double?
        var companyID: Int?
        var week: Int
    }

    @ObservationIgnored var questionsPending: @MainActor () -> Bool = { false }
    @ObservationIgnored private(set) var stageTaps = DayTapGuard()
    @ObservationIgnored var heroFrame: CGRect = .zero
    @ObservationIgnored private(set) var postedAt: [String: Date] = [:]
    @ObservationIgnored private var recentIDs: [String: Date] = [:]
    @ObservationIgnored private var recent: [String: Date] = [:]
    @ObservationIgnored private var collapsedCount = 0
    @ObservationIgnored private var settling: Task<Void, Never>?

    private static let collapsedPrefix = "more."

    var taskOpen: Bool { !openTasks.isEmpty }
    var alarmPending: Bool { stage?.level == .alarm || (!waitingAlarms.isEmpty && !questionsPending()) }

    func questionsChanged() { pump() }

    func post(_ e: MBEvent) {
        if gameOverStarted != nil && e.row != .gameOver { return }
        let stamp = Date()
        recentIDs = recentIDs.filter { stamp.timeIntervalSince($0.value) < 10 }
        postedAt = postedAt.filter { stamp.timeIntervalSince($0.value) < 10 }
        if recentIDs[e.id] != nil { return }
        recentIDs[e.id] = stamp
        if e.level == .moment {
            waitingMoments.append(e)
            waitingMoments = Self.sortedMoments(waitingMoments)
            pump()
            return
        }
        if e.level == .alarm {
            waitingAlarms.append(e)
            if e.persists { storeAlarm(e) }
            pump()
            return
        }
        if e.level == .toast, let divert = diverts[e.family] {
            divert.sink(e)
            return
        }
        if isHolding {
            if e.level == .toast { heldToasts.append(e) } else if e.level == .card { heldCards.append(e) }
            return
        }
        switch e.level {
        case .toast:
            let key = e.title + e.text
            let now = Date()
            recent = recent.filter { now.timeIntervalSince($0.value) < 3 }
            if recent[key] != nil { return }
            recent[key] = now
            waiting.append(e)
            collapseIfNeeded()
            promote()
        case .card:
            cards.insert(e, at: 0)
            postedAt[e.id] = Date()
            if onHome {
                let own = e.family == .personJoins && e.team != nil
                var leaving = false
                if case .portrait(_, _, let l)? = e.lead { leaving = l }
                if !own && !leaving && !startCovers {
                    MBHaptics.play(e.feel ?? .cardLand)
                    MBSound.play(e.sound ?? .toast)
                }
            } else {
                homeBadge += 1
            }
        case .moment, .alarm:
            break
        }
    }

    func divert(_ family: MBEventFamily, to sink: @escaping (MBEvent) -> Void) -> MBDivertToken {
        let id = UUID()
        diverts[family] = (id, sink)
        return MBDivertToken { [weak self] in
            guard let self, self.diverts[family]?.token == id else { return }
            self.diverts[family] = nil
        }
    }

    func hold() {
        settling?.cancel()
        isHolding = true
        toasts.removeAll()
    }

    func holdForDay() {
        dayRunning = true
        hold()
    }

    func releaseCards() {
        let now = Date()
        for card in heldCards { postedAt[card.id] = now }
        cards.insert(contentsOf: heldCards, at: 0)
        heldCards.removeAll()
    }

    func takeHeldToasts() -> [MBEvent] {
        let taken = heldToasts
        heldToasts.removeAll()
        return taken
    }

    func endHold() {
        if waitingMoments.count > 3 {
            let folded = waitingMoments.dropFirst(2)
            var also = MBEvent(id: "also-" + UUID().uuidString, level: .moment, family: .reward, title: "Also today", text: "")
            also.row = .alsoToday
            also.feel = .momentRise
            also.sound = .momentRise
            also.moment = MBMomentContent(headline: "Also today", figure: .none, closingList: folded.map { $0.title })
            waitingMoments = Array(waitingMoments.prefix(2)) + [also]
        }
        dayRunning = false
        isHolding = false
        promote()
        pump()
    }

    func beginTask(_ id: String) {
        openTasks.insert(id)
        hold()
        pump()
    }

    func endTask(_ id: String) {
        openTasks.remove(id)
        settling?.cancel()
        settling = Task { @MainActor [weak self] in
            guard !Task.isCancelled else { return }
            self?.settleTasks()
        }
    }

    private func settleTasks() {
        if openTasks.isEmpty && !dayRunning { endHold() } else { pump() }
    }

    func surfaceAlarm() {
        guard !startCovers, gameOverStarted == nil, stage == nil, let a = waitingAlarms.first else { return }
        waitingAlarms.removeFirst()
        toasts = []
        gridEffect = .alarmStrike(companyID: a.companyID, started: .now)
        stage = a
    }

    func resolve(_ id: String) {
        guard stage?.id == id else { return }
        if stage?.persists == true { removeStoredAlarm(id) }
        stageTaps.close()
        stage = nil
        gridEffect = nil
        pump()
    }

    func setCashStage(_ s: MBCashStage) {
        cashStage = s
    }

    func beginGameOver() {
        settling?.cancel()
        toasts = []
        waiting = []
        heldToasts = []
        heldCards = []
        cards = []
        waitingAlarms = []
        waitingMoments = []
        stage = nil
        openTasks = []
        dayRunning = false
        gameOverStarted = .now
        gridEffect = .powerDown(started: .now)
    }

    func resetAll() {
        settling?.cancel()
        toasts = []
        cards = []
        waiting = []
        heldToasts = []
        heldCards = []
        isHolding = false
        dayRunning = false
        openTasks = []
        coveredByStage = false
        stage = nil
        waitingAlarms = []
        waitingMoments = []
        gridEffect = nil
        stageTaps = DayTapGuard()
        cashStage = .ok
        gameOverStarted = nil
        homeBadge = 0
        onHome = true
        heroFrame = .zero
        postedAt = [:]
        recentIDs = [:]
        recent = [:]
        collapsedCount = 0
    }

    func storedAlarms() -> [StoredAlarm] {
        guard !saveKey.isEmpty, let data = UserDefaults.standard.data(forKey: Self.alarmsKey(saveKey)) else { return [] }
        return (try? JSONDecoder().decode([StoredAlarm].self, from: data)) ?? []
    }

    private func storeAlarm(_ e: MBEvent) {
        guard !saveKey.isEmpty else { return }
        var all = storedAlarms().filter { $0.id != e.id }
        all.append(StoredAlarm(id: e.id, row: e.row?.rawValue ?? "", title: e.title, text: e.text, amount: e.amount, companyID: e.companyID, week: e.arrivedDay / 7))
        writeAlarms(all)
    }

    private func removeStoredAlarm(_ id: String) {
        guard !saveKey.isEmpty else { return }
        writeAlarms(storedAlarms().filter { $0.id != id })
    }

    private func writeAlarms(_ all: [StoredAlarm]) {
        let key = Self.alarmsKey(saveKey)
        if all.isEmpty {
            UserDefaults.standard.removeObject(forKey: key)
        } else if let data = try? JSONEncoder().encode(all) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private static func alarmsKey(_ saveKey: String) -> String { "ledger.alarms." + saveKey }

    private static func momentGroup(_ row: EventRow?) -> Int {
        switch row {
        case .netWorthThreshold, .trophy, .richList, .richListTopTen, .businessAwards, .firstYear: return 1
        case .levelUp, .newRank: return 2
        case .alsoToday: return 3
        default: return 0
        }
    }

    private static func sortedMoments(_ list: [MBEvent]) -> [MBEvent] {
        list.enumerated()
            .sorted { a, b in
                let ga = momentGroup(a.element.row), gb = momentGroup(b.element.row)
                return ga != gb ? ga < gb : a.offset < b.offset
            }
            .map { $0.element }
    }

    func setStartCovers(_ on: Bool) {
        guard startCovers != on else { return }
        startCovers = on
        promote()
        pump()
    }

    private func pump() {
        guard !startCovers, gameOverStarted == nil else { return }
        if stage == nil, let a = waitingAlarms.first, (!isHolding && !taskOpen && !questionsPending()) || a.row == .gameOver {
            waitingAlarms.removeFirst()
            toasts = []
            gridEffect = .alarmStrike(companyID: a.companyID, started: .now)
            stage = a
            return
        }
        guard !isHolding else { return }
        if stage == nil, waitingAlarms.isEmpty, !taskOpen, !coveredByStage, !questionsPending(), !waitingMoments.isEmpty {
            stage = waitingMoments.removeFirst()
            return
        }
        promote()
    }

    func dismissToast(_ id: String) {
        guard toasts.contains(where: { $0.id == id }) else { return }
        toasts.removeAll { $0.id == id }
        promote()
    }

    func setCovered(_ on: Bool) {
        coveredByStage = on
        promote()
        pump()
    }

    func toastDuration(_ e: MBEvent, voiceOver: Bool) -> Double {
        let over = max(0, (e.title + e.text).count - 40)
        let base = min(4.0, 2.0 + 0.4 * (Double(over) / 40).rounded(.up))
        return voiceOver ? base * 2 : base
    }

    private func promote() {
        guard !startCovers, !isHolding, !coveredByStage, stage == nil else { return }
        while toasts.isEmpty, let i = waiting.firstIndex(where: { $0.level == .toast }) {
            let next = waiting.remove(at: i)
            if next.id.hasPrefix(Self.collapsedPrefix) { collapsedCount = 0 }
            toasts.append(next)
        }
    }

    private func collapseIfNeeded() {
        let queued = waiting.filter { $0.level == .toast }
        guard queued.count > 4 else { return }
        collapsedCount += queued.filter { !$0.id.hasPrefix(Self.collapsedPrefix) }.count
        waiting.removeAll { $0.level == .toast }
        var more = MBEvent.toast("\(collapsedCount) more updates", tone: .info, link: .app(.inbox))
        more.id = Self.collapsedPrefix + more.id
        waiting.append(more)
    }
}

@MainActor
final class MBDivertToken {
    private var onCancel: (() -> Void)?

    init(_ onCancel: @escaping () -> Void) { self.onCancel = onCancel }

    func cancel() {
        onCancel?()
        onCancel = nil
    }
}
