import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Property

public struct AwayNotice: Equatable, Sendable {
    public enum Category: String, Sendable { case money, property, rewards, events }
    public enum Page: String, Sendable { case tax, trouble, insurance, map, goals, pass, group, inbox }

    public var category: Category
    public var page: Page
    public var keys: [String]
    public var title: String
    public var body: String
    public var urgent: Bool
}

public struct PassStanding: Equatable, Sendable {
    public var season: Int
    public var tier: Int
    public var ready: Int

    public init(season: Int, tier: Int, ready: Int) {
        self.season = season
        self.tier = tier
        self.ready = ready
    }
}

public extension GameEngine {
    static let claimNewsDays = 14
    static let urgentTaxDays = 3
    static let yearGoalWarningWeeks = 8

    func awayNotices(pass: PassStanding, today: Int) -> [AwayNotice] {
        guard state.gameOver == nil else { return [] }
        return taxNotice() + troubleNotice() + claimNotices() + renewalNotices() + buildNotices() + rewardNotice(pass: pass, today: today) + yearGoalNotices() + managerAskNotice()
    }

    private func yearGoalNotices() -> [AwayNotice] {
        let value = GroupYearGoals.load(state)
        let year = GroupYearGoals.year(state)
        var out: [AwayNotice] = []
        if let result = value.result, !result.seen, result.year == year - 1 {
            out.append(AwayNotice(category: .rewards, page: .group, keys: ["yg.\(result.year).end"], title: "Your year goals are in",
                                  body: "\(result.reached) of \(result.goals.count) goals reached. Open Group to see the year.", urgent: false))
        }
        guard value.year == year, !value.picked.isEmpty else { return out }
        let gaps = chainGapCount
        let reached = value.picked.filter { $0.kind != .noLosers && GroupYearGoals.reached($0, state, gaps: gaps) }
        if !reached.isEmpty {
            out.append(AwayNotice(category: .rewards, page: .group, keys: reached.map { "yg.\(year).\($0.kind.rawValue)" }, title: "Year goal reached",
                                  body: "\(reached.count) of \(value.picked.count) year goals reached. Open Group to see them.", urgent: false))
        }
        let open = value.picked.filter { !GroupYearGoals.reached($0, state, gaps: gaps) }
        if !open.isEmpty && GameCalendar.year(week: state.week + Self.yearGoalWarningWeeks) != year {
            out.append(AwayNotice(category: .rewards, page: .group, keys: ["yg.\(year).late"], title: "Year goals at risk",
                                  body: "\(Figures.counted(open.count, "goal is", "goals are")) still open as the year ends. Open Group to see them.", urgent: false))
        }
        return out
    }

    private func managerAskNotice() -> [AwayNotice] {
        let serious = Set(queuedEvents.filter { $0.severity == .serious }.map(\.message.id))
        let managers = Set(state.companies.compactMap { $0.managerID.flatMap { state.people[$0]?.name } })
        let asks = needsYou.filter { (m: Message) -> Bool in
            m.kind == MessageKind.ask && !serious.contains(m.id) && (m.from == "Your managers" || managers.contains(m.from) || !m.value("mgrName").isNull)
        }
        guard let first = asks.first else { return [] }
        return [AwayNotice(category: .events, page: .inbox, keys: asks.map { "ask.\($0.id)" }, title: "Your manager needs a decision",
                           body: "\(first.title). Open Inbox to answer.", urgent: false)]
    }

    private func taxNotice() -> [AwayNotice] {
        let account = taxAccount
        guard account.bill > 0, let due = account.dueDay, let left = account.daysLeft else { return [] }
        let amount = homeCurrency.amount(account.bill)
        if account.isLate {
            return [AwayNotice(category: .money, page: .tax, keys: ["tax.\(due).late"], title: "Tax bill late",
                               body: "Your tax of \(amount) is late. Pay it in Bank.", urgent: true)]
        }
        guard let step = ([TaxBills.termDays] + TaxBills.reminderDays).filter({ left <= $0 }).min() else { return [] }
        let when = left == 0 ? "today" : "in \(Figures.counted(left, "day", "days"))"
        return [AwayNotice(category: .money, page: .tax, keys: ["tax.\(due).\(step)"], title: "Tax bill due",
                           body: "Your tax of \(amount) is due \(when). Pay it in Bank.", urgent: left <= Self.urgentTaxDays)]
    }

    private func troubleNotice() -> [AwayNotice] {
        guard moneyTroubleOpen else { return [] }
        let key: String
        switch debtStanding.phase {
        case .grace(_, let week): key = "trouble.grace.\(week)"
        case .sellingDown: key = "trouble.selling"
        case .fine: key = "trouble.\(MoneyWarning.recentWeek(state) ?? state.week)"
        }
        return [AwayNotice(category: .money, page: .trouble, keys: [key], title: "Money is running out",
                           body: "Open Money trouble and choose what to sell or let.", urgent: true)]
    }

    private func claimNotices() -> [AwayNotice] {
        let today = Claims.today(state)
        return Claims.all(state).compactMap { claim in
            guard let paid = claim.paidDay, today - paid <= Self.claimNewsDays else { return nil }
            return AwayNotice(category: .money, page: .insurance, keys: ["claim.\(claim.id).\(paid)"], title: "Claim paid",
                              body: "Your insurer paid the claim for \(claim.place). Open Insurance to see it.", urgent: false)
        }
    }

    private func renewalNotices() -> [AwayNotice] {
        let today = Claims.today(state)
        return state.companies.filter { $0.status.isLive }.compactMap { co in
            let days = Cover.held(co).compactMap { kind -> Int? in
                let renews = Cover.record(co, kind)["r"]
                return renews.isNull ? nil : renews.int
            }
            guard let next = days.filter({ $0 >= today && $0 - today <= Cover.reminderDays }).min() else { return nil }
            let when = next == today ? "today" : "in \(Figures.counted(next - today, "day", "days"))"
            return AwayNotice(category: .money, page: .insurance, keys: ["renew.\(co.id).\(next)"], title: "Cover renews soon",
                              body: "Cover at \(co.name) renews \(when). Open Insurance to check it.", urgent: false)
        }
    }

    private func buildNotices() -> [AwayNotice] {
        let recent = state.messages.filter { $0.kind == MessageKind.note && state.week - $0.week <= 1 }
        return recent.compactMap { message in
            if let name = Self.subject(of: message.title, kind: .constructionDone) {
                return AwayNotice(category: .property, page: .map, keys: ["built.\(message.id)"], title: "Building finished",
                                  body: "\(name.prefix(1).uppercased() + name.dropFirst()) is finished. Open Map to use it.", urgent: false)
            }
            if let name = Self.subject(of: message.title, kind: .permitGranted) {
                return AwayNotice(category: .property, page: .map, keys: ["permit.\(message.id)"], title: "Permit granted",
                                  body: "The permit for \(name) is granted. Open Map to follow the work.", urgent: false)
            }
            return nil
        }
    }

    private static func subject(of title: String, kind: PropertyNoticeKind) -> String? {
        let mark = "\u{1}"
        let parts = BuildEffects.message(kind, name: mark).text.components(separatedBy: mark)
        guard parts.count == 2, title.count > parts[0].count + parts[1].count, title.hasPrefix(parts[0]), title.hasSuffix(parts[1]) else { return nil }
        return String(title.dropFirst(parts[0].count).dropLast(parts[1].count))
    }

    private func rewardNotice(pass: PassStanding, today: Int) -> [AwayNotice] {
        let missions = PlayMissions.ready(state, today: today).map { entry in
            "mission.\(entry.id).\(today / entry.period.days)"
        } + claimableGoals.map { "goal.\($0.goalID)" }
        let season = pass.ready > 0 ? ["pass.\(pass.season).\(pass.tier)"] : []
        if !missions.isEmpty {
            return [AwayNotice(category: .rewards, page: .goals, keys: missions + season, title: "Reward ready",
                               body: "A mission reward is ready. Open Goals to claim it.", urgent: false)]
        }
        if !season.isEmpty {
            return [AwayNotice(category: .rewards, page: .pass, keys: season, title: "Reward ready",
                               body: "A Battle Pass reward is ready. Open Goals to claim it.", urgent: false)]
        }
        return []
    }
}
