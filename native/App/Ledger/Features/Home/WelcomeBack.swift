import SwiftUI
import Simulation
import OnlineLogic

struct WelcomeBackSummary: Equatable, Sendable {
    struct Line: Equatable, Sendable, Identifiable {
        let id: String
        var icon: MBIcon
        var text: String
        var amount: Double?
        var link: NavRoute?
    }

    static let lineLimit = 3

    var away: String
    var lines: [Line]

    static func make(_ e: GameEngine, lastSeenDay: Int, awaySeconds: Double, online: [AwayItem]) -> WelcomeBackSummary? {
        let open: [AwayItem] = online.filter { $0.needsYou }
        let room: Int = lineLimit - (open.isEmpty ? 0 : 1)
        var lines: [Line] = online.filter { !$0.needsYou }.map { (item: AwayItem) -> Line in
            Line(id: item.id, icon: icon(item.kind), text: item.text, amount: item.amount, link: nil)
        }
        let notes: [String] = e.sinceYouLeft(lastSeenDay: lastSeenDay)?.happened ?? []
        lines += notes.map { (text: String) -> Line in Line(id: text, icon: .newspaper, text: text, amount: nil, link: nil) }
        lines = Array(lines.prefix(room))
        if let first = open.first {
            lines.append(Line(id: first.id, icon: icon(first.kind), text: open.count == 1 ? first.text : waitingLine(open),
                              amount: open.count == 1 ? first.amount : nil, link: open.compactMap { $0.link }.first))
        }
        guard !lines.isEmpty else { return nil }
        return WelcomeBackSummary(away: AwayDuration.text(seconds: awaySeconds), lines: lines)
    }

    static func waitingLine(_ open: [AwayItem]) -> String {
        let kinds: [(AwayItem.Kind, String)] = [(.offer, "offer"), (.message, "message"), (.decision, "decision")]
        var parts: [String] = []
        var count = 0
        for (kind, noun) in kinds {
            let n: Int = open.filter { $0.kind == kind }.count
            count += n
            if n > 0 { parts.append("\(n) \(noun)\(n == 1 ? "" : "s")") }
        }
        guard let last = parts.last else { return "\(open.count) things are waiting" }
        let joined: String = parts.count == 1 ? last : parts.dropLast().joined(separator: ", ") + " and " + last
        return "\(joined) \(count == 1 ? "is" : "are") waiting"
    }

    private static func icon(_ kind: AwayItem.Kind) -> MBIcon {
        switch kind {
        case .auction: return .gavel
        case .sale: return .coin
        case .offer: return .handshake
        case .decision: return .document
        case .gift: return .gift
        case .message: return .inbox
        case .market: return .chartUp
        case .rival: return .flag
        case .news: return .newspaper
        }
    }
}

struct AwayItem: Equatable, Sendable, Identifiable {
    enum Kind: Equatable, Sendable { case auction, sale, offer, decision, gift, message, market, rival, news }

    let id: String
    var kind: Kind
    var text: String
    var amount: Double?
    var needsYou: Bool
    var link: NavRoute?
}

protocol AwaySource: Sendable {
    func items(since: Date) async throws -> [AwayItem]
}

struct NoAwaySource: AwaySource {
    func items(since: Date) async throws -> [AwayItem] { [] }
}

enum AwaySources {
    nonisolated(unsafe) static var current: AwaySource = NoAwaySource()
}

struct SampleAwaySource: AwaySource {
    func items(since: Date) async throws -> [AwayItem] {
        [AwayItem(id: "sample.sale", kind: .sale, text: "Your car lift was sold", amount: 3_250, needsYou: false, link: nil),
         AwayItem(id: "sample.offer", kind: .offer, text: "One offer needs your answer", amount: nil, needsYou: true, link: .app(.inbox))]
    }
}

extension GameStore {
    func prepareWelcomeBack() {
        guard welcomeTask == nil, LaunchState.shared.menuOpen, let e = engine else { return }
        let sample: Bool = TestHooks.shared.awaySample
        let now: Double = Date().timeIntervalSince1970
        let left: Double = sample ? now - 9 * 3_600 : coldLeftAt
        guard WelcomeBackRule.shouldShow(leftAt: left, now: now) else { return }
        let seen: Int = e.lastSeenDay ?? e.gameDayNumber
        let source: AwaySource = sample ? SampleAwaySource() : AwaySources.current
        welcomeTask = Task { @MainActor [weak self] in
            let since = Date(timeIntervalSince1970: left)
            let online: [AwayItem] = (try? await withThrowingTaskGroup(of: [AwayItem].self) { (group: inout ThrowingTaskGroup<[AwayItem], Error>) in
                group.addTask { try await source.items(since: since) }
                group.addTask {
                    try await Task.sleep(for: .seconds(8))
                    throw CancellationError()
                }
                let first: [AwayItem] = try await group.next() ?? []
                group.cancelAll()
                return first
            }) ?? []
            guard !Task.isCancelled, LaunchState.shared.menuOpen, let self, let engine = self.engine else { return }
            self.awayReport = WelcomeBackSummary.make(engine, lastSeenDay: seen, awaySeconds: now - left, online: online)
        }
    }

    func finishWelcomeBack() {
        welcomeTask?.cancel()
        UserDefaults.standard.removeObject(forKey: GameStore.leftAtKey)
        awayReport = nil
        guard var e = engine else { return }
        e.markSeen()
        engine = e
    }
}
