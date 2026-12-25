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

    func queueDayDecisions() {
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
        decisionSkipped = []
    }

    var shownDecision: DecisionPopupItem? {
        guard !isAdvancing, !isDayTurning, dayReport == nil, awayReport == nil, events.stage == nil, !WhatsNewCenter.shared.isShown, let e = engine else { return nil }
        return decisionQueue.first { (item: DecisionPopupItem) -> Bool in
            switch item {
            case .offer: return e.dayOffer != nil
            case .message(let id): return e.state.messages.contains { (m: Message) -> Bool in m.id == id && m.status == "open" }
            }
        }
    }

    func reopenOffer() {
        guard engine?.dayOffer != nil else { return }
        decisionQueue.removeAll { (x: DecisionPopupItem) -> Bool in x == .offer }
        decisionQueue.insert(.offer, at: 0)
        decisionTotal = decisionQueue.count
    }

    func backFromDecision(_ item: DecisionPopupItem) {
        if let previous = decisionSkipped.popLast(), previous != item {
            decisionQueue.removeAll { (x: DecisionPopupItem) -> Bool in x == previous }
            decisionQueue.insert(previous, at: 0)
        } else {
            postponeDecision(item)
        }
    }

    func decideLater(_ item: DecisionPopupItem) {
        decisionSkipped.append(item)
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
