import SwiftUI
import Observation
import GameCore
import Events
import Simulation

struct ResolvedLine: Equatable, Sendable {
    var good: Bool
    var text: String
    var amount: Double?
    var currencyCode: String
    var link: NavRoute?
}

enum DecisionCardState: Equatable {
    case asked
    case resolved(ResolvedLine)
    case expired(ResolvedLine)
}

struct DecisionCardSummary: Equatable, Sendable, Identifiable {
    var id: Int
    var sender: String
    var role: String
    var face: MBArtKey?
    var companyName: String?
    var companyID: Int
    var question: String
    var expiry: Double?
    var expiryText: String
    var isStrategic: Bool
    var isQuiet: Bool
    var talkID: String
    var look: MBDecisionLook

    @MainActor
    static func make(_ m: Message, in e: GameEngine) -> DecisionCardSummary {
        let parts: [String] = m.from.split(separator: ",", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
        let sender: String = parts.first ?? ""
        let company: String = m.companyID != 0 ? (e.state.company(m.companyID)?.name ?? "") : ""
        var subtitle: [String] = []
        for part in [parts.count > 1 ? parts[1] : "", company] where !part.isEmpty {
            let repeated: Bool = part.caseInsensitiveCompare(sender) == .orderedSame
                || subtitle.contains { (s: String) -> Bool in s.localizedCaseInsensitiveContains(part) }
            if !repeated { subtitle.append(part) }
        }
        let day: Int = e.state.week * 7 + e.state.day
        var fraction: Double? = nil
        var text = ""
        if let exp = m.expiresWeek {
            let total = Double(max(1, exp - m.week) * 7)
            let left = Double(exp * 7 - day)
            fraction = min(1, max(0, left / total))
            let weeks = Int((max(0, left) / 7).rounded(.up))
            text = weeks <= 1 ? "Expires this week" : "Expires in \(weeks) weeks"
        }
        let look: MBDecisionLook = MBDecisionEvents.decisionLook(m, e) ?? .plain
        return DecisionCardSummary(
            id: m.id, sender: sender, role: subtitle.joined(separator: " \u{00B7} "),
            face: m.inboxFace(e).map { MBArtKey.face($0) },
            companyName: nil, companyID: m.companyID,
            question: withoutCompany(e.displayText(look.intro ?? m.title, companyID: m.companyID), company: company),
            expiry: fraction, expiryText: text,
            isStrategic: m.sev >= 3 && m.kind == "decision",
            isQuiet: m.flag(DailyBeat.fillerKey), talkID: "decision.\(m.id)", look: look)
    }

    private static func withoutCompany(_ text: String, company: String) -> String {
        guard !company.isEmpty else { return text }
        return text.replacingOccurrences(of: " from \(company)", with: "")
    }

    @MainActor
    static func homeDecisions(_ e: GameEngine) -> [DecisionCardSummary] {
        e.popupDecisions
            .filter { (m: Message) -> Bool in MBDecisionEvents.decisionLook(m, e) != nil }
            .sorted { (a: Message, b: Message) -> Bool in
                switch (a.expiresWeek, b.expiresWeek) {
                case (let x?, let y?): return x != y ? x < y : a.id < b.id
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil): return a.id < b.id
                }
            }
            .map { (m: Message) -> DecisionCardSummary in make(m, in: e) }
    }
}

@MainActor @Observable
final class DecisionBoard {
    static let shared = DecisionBoard()

    var states: [Int: DecisionCardState] = [:]
    var resolved: [Int: ResolvedLine] = [:]

    func clearResolved() {
        resolved = [:]
    }
}

extension DecisionAnswering {
    @MainActor
    static func applyOnCard(_ store: GameStore, messageID: Int, option: Int) -> DecisionAnswer? {
        let m: Message? = store.engine?.state.inbox.first { $0.id == messageID }
        let before: Set<Int> = Set(store.engine?.volumeContracts(companyID: m?.companyID ?? 0).map(\.id) ?? [])
        let a: DecisionAnswer? = store.act { (g: inout GameEngine) -> DecisionAnswer in g.answerDecision(messageID: messageID, option: option) }
        if let a, a.applied, let m { store.postAnswerExtras(message: m, answer: a, contractsBefore: before) }
        return a
    }
}

struct HomeDecisionCard: View, Equatable {
    let summary: DecisionCardSummary
    let board: DecisionBoard
    let currencyCode: String

    @Environment(GameStore.self) private var store

    static func == (a: HomeDecisionCard, b: HomeDecisionCard) -> Bool {
        a.summary == b.summary && a.currencyCode == b.currencyCode
    }

    private var state: DecisionCardState {
        if let line = board.resolved[summary.id] { return .resolved(line) }
        return board.states[summary.id] ?? .asked
    }

    var body: some View {
        MBDecisionCard(summary: summary, state: state, currencyCode: currencyCode,
                       onOpen: { store.push(.decisionChat(summary.id)) },
                       onLater: later,
                       onOpenLink: { (r: NavRoute) in store.push(r) })
            .mbGrowSource(.decisionChat(summary.id))
            .transition(.opacity.combined(with: .scale(scale: 0.97)))
    }

    private func later() {
        guard let m = store.engine?.state.inbox.first(where: { (x: Message) -> Bool in x.id == summary.id }) else { return }
        withAnimation(MBMotion.exit) { store.laterDecision(m) }
    }
}
