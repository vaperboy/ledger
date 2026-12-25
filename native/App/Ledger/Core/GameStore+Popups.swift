import SwiftUI
import GameCore
import Simulation

enum DecisionPopupItem: Hashable, Sendable {
    case offer
    case message(Int)

    var messageID: Int? {
        if case .message(let id) = self { return id }
        return nil
    }
}

extension GameStore {

    var hasOpenQuestion: Bool {
        guard let e = engine else { return false }
        if decisionAnswered != nil { return true }
        return decisionQueue.contains { (item: DecisionPopupItem) -> Bool in isOpen(item, in: e) }
    }

    func isOpen(_ item: DecisionPopupItem, in e: GameEngine) -> Bool {
        switch item {
        case .offer: return e.dayOffer != nil
        case .message(let id): return e.state.messages.contains { (m: Message) -> Bool in m.id == id && m.status == "open" }
        }
    }

    func queueDayDecisions() {
        events.questionsPending = { [weak self] in self?.hasOpenQuestion ?? false }
        guard let e = engine, tutorialStep == nil else {
            decisionQueue = []
            return
        }
        let serious: Set<Int> = Set(e.queuedEvents.filter { (q: QueuedEventView) -> Bool in q.severity == .serious }.map { (q: QueuedEventView) -> Int in q.message.id })
        var ids: [Int] = []
        let asked: [Message] = [e.dayCard].compactMap { (m: Message?) -> Message? in m } + e.popupDecisions
        for m in asked where m.status == "open" && !m.options.isEmpty && !decisionsBefore.contains(m.id) && !serious.contains(m.id) && !ids.contains(m.id) {
            ids.append(m.id)
        }
        if let seeded = TourWorld.dayEventID(e), !ids.contains(seeded) { ids.append(seeded) }
        decisionQueue = ids.map { (id: Int) -> DecisionPopupItem in .message(id) } + (e.dayOfferArrivedToday ? [.offer] : [])
        decisionTotal = decisionQueue.count
        decisionAnswered = nil
    }

    var shownDecision: DecisionPopupItem? {
        guard !isAdvancing, !isDayTurning, dayReport == nil, awayReport == nil, events.stage == nil, !WhatsNewCenter.shared.isShown, let e = engine else { return nil }
        if let done = decisionAnswered, decisionQueue.contains(.message(done.id)) { return .message(done.id) }
        return decisionQueue.first { (item: DecisionPopupItem) -> Bool in isOpen(item, in: e) }
    }

    func followReport(_ action: Suggestion.Action) {
        guard case .openMessage(let id) = action, let e = engine,
              e.state.messages.contains(where: { (m: Message) -> Bool in m.id == id && m.status == "open" && !m.options.isEmpty }) else {
            go(popup: action)
            return
        }
        ask(id)
    }

    func ask(_ id: Int) {
        guard let e = engine, e.state.messages.contains(where: { (m: Message) -> Bool in m.id == id }) else { return }
        guard isOpen(.message(id), in: e), e.state.messages.contains(where: { (m: Message) -> Bool in m.id == id && !m.options.isEmpty }) else {
            openMessage(id)
            return
        }
        decisionQueue.removeAll { (x: DecisionPopupItem) -> Bool in x == .message(id) }
        decisionQueue.insert(.message(id), at: 0)
        decisionTotal = decisionQueue.count
        decisionAnswered = nil
    }

    func reopenOffer() {
        guard engine?.dayOffer != nil else { return }
        decisionQueue.removeAll { (x: DecisionPopupItem) -> Bool in x == .offer }
        decisionQueue.insert(.offer, at: 0)
        decisionTotal = decisionQueue.count
    }

    func finishDecision(_ item: DecisionPopupItem) {
        decisionAnswered = nil
        postponeDecision(item)
    }

    func postponeDecision(_ item: DecisionPopupItem) {
        decisionQueue.removeAll { (x: DecisionPopupItem) -> Bool in x == item }
    }
}

extension GameStore {
    var popupOpen: Bool {
        dailySheet != nil || dayReport != nil || errorText != nil || events.stage != nil || WhatsNewCenter.shared.isShown
    }
}
