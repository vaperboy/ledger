import Foundation
import Observation

@MainActor
@Observable
final class MBEventCenter {
    private(set) var toasts: [MBEvent] = []
    private(set) var cards: [MBEvent] = []
    private var waiting: [MBEvent] = []
    private(set) var heldToasts: [MBEvent] = []
    private(set) var heldCards: [MBEvent] = []
    private(set) var isHolding = false
    private(set) var openTasks: Set<String> = []
    private(set) var coveredByStage = false

    @ObservationIgnored private var recent: [String: Date] = [:]
    @ObservationIgnored private var collapsedCount = 0

    private static let collapsedPrefix = "more."

    func post(_ e: MBEvent) {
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
        case .moment, .alarm:
            waiting.append(e)
        }
    }

    func hold() {
        isHolding = true
        toasts.removeAll()
    }

    func releaseCards() {
        cards.insert(contentsOf: heldCards, at: 0)
        heldCards.removeAll()
    }

    func takeHeldToasts() -> [MBEvent] {
        let taken = heldToasts
        heldToasts.removeAll()
        return taken
    }

    func endHold() {
        isHolding = false
        promote()
    }

    func beginTask(_ id: String) {
        openTasks.insert(id)
        hold()
    }

    func endTask(_ id: String) {
        openTasks.remove(id)
        if openTasks.isEmpty { endHold() }
    }

    func dismissToast(_ id: String) {
        guard toasts.contains(where: { $0.id == id }) else { return }
        toasts.removeAll { $0.id == id }
        promote()
    }

    func dismissCard(_ id: String) {
        cards.removeAll { $0.id == id }
    }

    func setCovered(_ on: Bool) {
        coveredByStage = on
        promote()
    }

    func toastDuration(_ e: MBEvent, voiceOver: Bool) -> Double {
        let over = max(0, (e.title + e.text).count - 40)
        let base = min(4.0, 2.0 + 0.4 * (Double(over) / 40).rounded(.up))
        return voiceOver ? base * 2 : base
    }

    private func promote() {
        guard !isHolding, !coveredByStage else { return }
        while toasts.count < 2, let i = waiting.firstIndex(where: { $0.level == .toast }) {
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
