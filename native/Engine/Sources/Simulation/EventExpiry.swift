import Foundation
import GameCore
import Finance
import Events
import Businesses

public extension GameEngine {
    mutating func expireEvents() {
        update { s, _, _ in
            s.adoptOpenQuestions()
            s.pruneEventQueue()
            s.holdForRightHand()
        }
        for due in EventQueueRunner.due(state) {
            ignoreEvent(due)
        }
    }

    internal mutating func ignoreEvent(_ due: DueEvent) {
        if rightHandDecides(due) { return }
        switch due.outcome.kind {
        case .choice:
            guard let index = EventQueueRunner.ignoredOption(state, due: due), answer(messageID: due.message.id, option: index, ignored: true) else {
                update { s, _, _ in EventQueueRunner.close(&s, due: due, pick: -1) }
                return
            }
            update { s, _, _ in EventQueueRunner.close(&s, due: due, pick: index) }
        case .effects:
            update { s, d, c in
                EventQueueRunner.applyEffects(&s, due: due, data: d, context: c)
                EventQueueRunner.close(&s, due: due, pick: -1)
            }
        case .handler(let name):
            update { s, d, c in
                EventQueueRunner.runHandler(name, &s, due: due, data: d, context: c)
                EventQueueRunner.close(&s, due: due, pick: -1)
            }
        case .lapse:
            update { s, _, _ in EventQueueRunner.close(&s, due: due, pick: -1) }
        }
    }

    private mutating func rightHandDecides(_ due: DueEvent) -> Bool {
        guard let hand = Headquarters.rightHand(state), hand.decidesForYou, let person = state.people[hand.personID] else { return false }
        var pick: Int?
        update { s, d, c in pick = EventQueueRunner.delegatedOption(&s, due: due, quality: person.skill / 100, data: d, context: c) }
        guard let pick, answer(messageID: due.message.id, option: pick, ignored: true) else { return false }
        update { s, _, _ in
            s.dequeueEvent(due.message.id)
            s.note("\(person.name) decided for you on \"\(due.message.title)\": \(due.message.options[pick]["l"].string).", tone: "n", companyID: due.message.companyID)
        }
        return true
    }

    var queuedEvents: [QueuedEventView] {
        state.pendingEvents.map { (item: (event: QueuedEvent, message: Message)) -> QueuedEventView in
            QueuedEventView(message: item.message, entry: item.event, severity: EventQueueRunner.severity(of: item.event))
        }.sorted { (a: QueuedEventView, b: QueuedEventView) -> Bool in
            a.severity != b.severity ? a.severity == .serious : a.message.id < b.message.id
        }
    }

    var hasOpenSeriousEvent: Bool {
        queuedEvents.contains { (q: QueuedEventView) -> Bool in q.severity == .serious && q.message.status == "open" && q.message.isOwnerAddressed }
    }

    var nextQueuedEvent: QueuedEventView? { queuedEvents.first { (q: QueuedEventView) -> Bool in q.message.isOwnerAddressed } }
}

extension GameState {
    mutating func holdForRightHand() {
        guard Headquarters.rightHand(self) != nil else { return }
        var queue = eventQueue
        for i in queue.indices {
            guard let k = messages.firstIndex(where: { $0.id == queue[i].id }), let due = messages[k].expiresWeek, messages[k].int("rh") == 0 else { continue }
            messages[k].set("rh", 1)
            messages[k].expiresWeek = due + 1
            queue[i].expiresWeek = due + 1
        }
        eventQueue = queue
    }
}

public struct QueuedEventView: Sendable {
    public let message: Message
    public let entry: QueuedEvent
    public let severity: EventSeverity

    public var expiresWeek: Int? { message.expiresWeek }
}
