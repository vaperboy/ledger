import Foundation
import GameCore
import Finance
import Events

public extension GameEngine {
    mutating func expireEvents() {
        update { s, _, _ in
            s.adoptOpenQuestions()
            s.pruneEventQueue()
        }
        for due in EventQueueRunner.due(state) {
            ignoreEvent(due)
        }
    }

    internal mutating func ignoreEvent(_ due: DueEvent) {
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

public struct QueuedEventView: Sendable {
    public let message: Message
    public let entry: QueuedEvent
    public let severity: EventSeverity

    public var expiresWeek: Int? { message.expiresWeek }
}
