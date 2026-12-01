import SwiftUI
import Simulation

struct WelcomeBackSummary: Equatable, Sendable {
    enum Headline: Equatable, Sendable {
        case money(Double, currencyCode: String, caption: String)
        case none
    }

    var rank: String
    var away: String
    var headline: Headline
    var waiting: [String]
    var items: [AwayItem]
    var notes: [String]
    var motto: String
    var offline: Bool

    var isQuiet: Bool {
        if case .none = headline { return items.isEmpty && notes.isEmpty }
        return false
    }

    static let mottos: [String] = [
        "Discipline beats hype.",
        "Cash is a fact, profit is an opinion.",
        "Small margins, steady years.",
        "Count it twice, spend it once.",
        "Pay your people before you pay yourself.",
        "A good name is the best asset.",
        "Grow slowly, fall rarely.",
        "Know your costs before your customers do.",
        "Save in the good weeks.",
        "Trust the ledger.",
        "Every sale is a promise.",
        "Patience compounds."
    ]

    static func make(_ e: GameEngine, lastSeenDay: Int, online: [AwayItem], offline: Bool) -> WelcomeBackSummary {
        let items: [AwayItem] = offline ? [] : online
        let passed: Int = max(0, e.gameDayNumber - lastSeenDay)
        let away: String = passed == 0 ? "Less than a day away" : passed == 1 ? "1 day away" : "\(passed) days away"
        let amounts: [Double] = items.compactMap { $0.amount }
        let total: Double = amounts.reduce(0, +)
        let headline: Headline = amounts.isEmpty || total == 0
            ? .none
            : .money(total, currencyCode: e.homeCurrency.country.currencyCode, caption: "Arrived while you were away")
        return WelcomeBackSummary(
            rank: e.careerStatus.rank.title,
            away: away,
            headline: headline,
            waiting: waitingLine(items),
            items: items,
            notes: e.sinceYouLeft(lastSeenDay: lastSeenDay)?.lines ?? [],
            motto: mottos[abs(lastSeenDay) % mottos.count],
            offline: offline
        )
    }

    private static func waitingLine(_ items: [AwayItem]) -> [String] {
        let open: [AwayItem] = items.filter { $0.needsYou }
        let kinds: [(AwayItem.Kind, String)] = [(.offer, "offer"), (.message, "message"), (.decision, "decision")]
        var parts: [String] = []
        var count = 0
        for (kind, noun) in kinds {
            let n: Int = open.filter { $0.kind == kind }.count
            count += n
            if n > 0 { parts.append("\(n) \(noun)\(n == 1 ? "" : "s")") }
        }
        guard let last = parts.last else { return [] }
        let joined: String = parts.count == 1 ? last : parts.dropLast().joined(separator: ", ") + " and " + last
        return ["\(joined) \(count == 1 ? "is" : "are") waiting"]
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

extension GameStore {
    static let recapAfterAway: Double = 1_800

    func prepareWelcomeBack() {
        whenIdle { [weak self] in
            guard let self else { return }
            let left: Double = UserDefaults.standard.double(forKey: GameStore.leftAtKey)
            guard left > 0, Date().timeIntervalSince1970 - left >= GameStore.recapAfterAway else { return }
            guard let e = self.engine, let seen: Int = e.lastSeenDay, self.awayReport == nil, self.reportSheet == nil,
                  !self.isDayTurning, self.morning == nil, self.events.stage == nil, !self.events.alarmPending else { return }
            let since = Date(timeIntervalSince1970: left)
            Task { @MainActor [weak self] in
                var online: [AwayItem] = []
                var offline = false
                do {
                    online = try await withThrowingTaskGroup(of: [AwayItem].self) { (group: inout ThrowingTaskGroup<[AwayItem], Error>) in
                        group.addTask { try await AwaySources.current.items(since: since) }
                        group.addTask {
                            try await Task.sleep(for: .seconds(8))
                            throw CancellationError()
                        }
                        let first: [AwayItem] = try await group.next() ?? []
                        group.cancelAll()
                        return first
                    }
                } catch {
                    offline = true
                }
                guard let self, let engine = self.engine, self.awayReport == nil else { return }
                let summary: WelcomeBackSummary = WelcomeBackSummary.make(engine, lastSeenDay: seen, online: online, offline: offline)
                if summary.isQuiet && !summary.offline {
                    self.finishWelcomeBack()
                } else {
                    self.awayReport = summary
                }
            }
        }
    }

    func finishWelcomeBack() {
        UserDefaults.standard.removeObject(forKey: GameStore.leftAtKey)
        awayReport = nil
        guard var e = engine else { return }
        e.markSeen()
        engine = e
    }
}

struct WelcomeBackHost: ViewModifier {
    var summary: WelcomeBackSummary? = nil
    var hold: Double = 0
    var dismiss: (() -> Void)? = nil

    @Environment(GameStore.self) private var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var phase: MBWelcomeBack.Phase = .loading(done: 0)

    private var current: WelcomeBackSummary? { summary ?? store.awayReport }

    func body(content: Content) -> some View {
        content
            .overlay {
                if let s = current, let currency = store.engine?.homeCurrency {
                    MBWelcomeBack(
                        summary: s,
                        currency: currency,
                        phase: phase,
                        onContinue: { finish(nil) },
                        onOpen: { (route: NavRoute) in finish(route) }
                    )
                    .transition(.opacity.animation(MBMotion.resolved(.enter)))
                    .task(id: s.motto + s.away) { await run(s) }
                }
            }
    }

    private func run(_ s: WelcomeBackSummary) async {
        store.events.beginTask("welcomeBack")
        phase = .loading(done: 0)
        let step: Duration = .milliseconds(reduceMotion ? 150 : 350)
        try? await Task.sleep(for: .milliseconds(250))
        for done in 1...3 {
            if Task.isCancelled { return }
            phase = .loading(done: done)
            MBHaptics.play(.tick)
            try? await Task.sleep(for: step)
        }
        if hold > 0 {
            phase = .loading(done: 2)
            try? await Task.sleep(for: .seconds(hold))
        }
        withAnimation(MBMotion.resolved(.enter)) {
            phase = s.offline ? .offline : s.isQuiet ? .quiet : .ready
        }
        MBHaptics.play(.figureLand)
        MBSound.play(.figureLand)
    }

    private func finish(_ route: NavRoute?) {
        MBHaptics.play(.pressMain)
        MBSound.play(.tapMain)
        if let dismiss { dismiss() } else { store.finishWelcomeBack() }
        store.events.endTask("welcomeBack")
        if let route { store.push(route) }
    }
}
