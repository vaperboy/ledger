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

    var key: String {
        switch self {
        case .offer: return "decision-offer"
        case .message(let id): return "decision-\(id)"
        }
    }
}

extension GameStore {

    func queueDayDecisions() {
        guard let e = engine, tutorialStep == nil else {
            decisionQueue = []
            return
        }
        var ids: [Int] = []
        let asked: [Message] = [e.blockingMessage, e.dayCard].compactMap { (m: Message?) -> Message? in m } + e.popupDecisions
        for m in asked where m.status == "open" && !m.options.isEmpty && !decisionsBefore.contains(m.id) && !ids.contains(m.id) {
            ids.append(m.id)
        }
        decisionQueue = ids.map { (id: Int) -> DecisionPopupItem in .message(id) } + (e.dayOffer != nil ? [.offer] : [])
    }

    var shownDecision: DecisionPopupItem? {
        guard !isAdvancing, !isDayTurning, recap == nil, dayReport == nil, awayReport == nil, events.stage == nil, let e = engine else { return nil }
        return decisionQueue.first { (item: DecisionPopupItem) -> Bool in
            switch item {
            case .offer: return e.dayOffer != nil
            case .message(let id): return e.state.inbox.contains { (m: Message) -> Bool in m.id == id && (m.status == "open" || DecisionBoard.shared.lingering == id) }
            }
        }
    }

    func openDecision(_ item: DecisionPopupItem) {
        decisionQueue.removeAll { (x: DecisionPopupItem) -> Bool in x == item }
        decisionQueue.insert(item, at: 0)
    }

    func postponeDecision(_ item: DecisionPopupItem) {
        decisionQueue.removeAll { (x: DecisionPopupItem) -> Bool in x == item }
    }
}

extension GameStore {
    var popupOpen: Bool {
        reportSheet != nil || dailySheet != nil || dayReport != nil || errorText != nil || events.stage != nil
    }
}
