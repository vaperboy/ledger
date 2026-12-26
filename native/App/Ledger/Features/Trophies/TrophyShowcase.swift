import SwiftUI
import GameCore
import Countries
import Events
import Simulation

enum TrophyList {
    static func unlocked(_ e: GameEngine) -> [Trophies.Entry] {
        Trophies.entries(e.state).filter { $0.reachedWeek != nil }.sorted { ($0.reachedWeek ?? 0) > ($1.reachedWeek ?? 0) }
    }

    static func awards(_ e: GameEngine) -> [(year: Int, result: Awards.Result)] {
        Awards.years(e.state).flatMap { (y: Awards.Year) -> [(year: Int, result: Awards.Result)] in
            y.results.filter { $0.won }.map { (year: y.year, result: $0) }
        }
    }
}

struct TrophySummary: ScreenSummary {
    struct Niche: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var key: String
        var plate: String
        var won: Bool
        var isNew: Bool
        var need: String = ""
        var waiting: String? = nil
        var fraction: Double? = nil
        var firstWon: String = ""
    }

    struct Group: Equatable, Sendable, Identifiable {
        var id: String
        var title: String
        var niches: [Niche]
        var won: Int { niches.filter { $0.won }.count }
    }

    var groups: [Group]

    var won: Int { groups.reduce(0) { $0 + $1.won } }
    var total: Int { groups.reduce(0) { $0 + $1.niches.count } }

    static func make(_ e: GameEngine) -> TrophySummary {
        let all: [Trophies.Entry] = Trophies.entries(e.state)
        let newest: String? = all.filter { $0.reachedWeek != nil && !$0.before }.max { ($0.reachedWeek ?? 0) < ($1.reachedWeek ?? 0) }?.id
        let progress: [String: Trophies.Progress] = e.trophyProgress
        let currency = e.homeCurrency
        var groups: [Group] = Trophies.groups.map { (g: (id: String, name: String)) -> Group in
            let list: [Niche] = all.filter { $0.group == g.id }.map { (t: Trophies.Entry) -> Niche in
                let won: Bool = t.reachedWeek != nil
                let date: String = t.before ? "Before the showroom" : GameCalendar.dateString(week: t.reachedWeek ?? 0)
                let plate: String = !won ? "" : (t.times > 1 ? "Won \(t.times) years" : date)
                let step: Trophies.Progress? = progress[t.id]
                let waiting: String? = step.map { (p: Trophies.Progress) -> String in
                    p.measured ? TrophySummary.words(p) { (v: Double) -> String in currency.compact(v) } : "To do"
                }
                return Niche(id: t.id, name: t.name, key: ArtLibrary.trophyKey(id: t.id, group: t.group), plate: plate, won: won, isNew: won && t.id == newest,
                             need: step?.need ?? "", waiting: waiting, fraction: step.flatMap { (p: Trophies.Progress) -> Double? in p.measured ? p.fraction : nil },
                             firstWon: won && t.times > 1 ? "First " + date : "")
            }
            return Group(id: g.id, title: g.name, niches: list)
        }.filter { !$0.niches.isEmpty }
        let awards: [Niche] = TrophyList.awards(e).enumerated().map { (i: Int, a: (year: Int, result: Awards.Result)) -> Niche in
            Niche(id: "award.\(i)", name: Awards.name(a.result.kind), key: ArtLibrary.awardKey(a.result.kind), plate: String(a.year), won: true, isNew: false)
        }
        if !awards.isEmpty { groups.append(Group(id: "awards", title: "Business awards", niches: awards)) }
        return TrophySummary(groups: groups)
    }

    static func words(_ p: Trophies.Progress, money: (Double) -> String) -> String {
        let now: Double = min(p.now, p.target)
        switch p.unit {
        case .money: return money(max(0, now)) + " of " + money(p.target)
        case .percent: return Figures.percentPoints(now.rounded(.down), decimals: 0) + " of " + Figures.percentPoints(p.target, decimals: 0)
        case .years: return "\(Int(now)) of \(Int(p.target)) years"
        case .count: return "\(Int(now)) of \(Int(p.target))"
        }
    }
}

struct TrophyShowcase: View {
    @Environment(GameStore.self) var store
    @State private var summary: TrophySummary?

    private let columns: [GridItem] = [GridItem(.adaptive(minimum: 80), spacing: MB.Space.gutter, alignment: .top)]

    var body: some View {
        MBScroll {
            if let summary { content(summary) }
        }
        .mbScreen(title: "Trophies", subtitle: summary.map { "\($0.won) of \($0.total) won" } ?? "", accent: PhoneApp.profile.mbAccent)
        .task(id: store.revision) {
            summary = store.summary("trophies") { (e: GameEngine) -> TrophySummary in TrophySummary.make(e) }
        }
    }

    @ViewBuilder private func content(_ s: TrophySummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if s.won == 0 {
                Text("Firsts and milestones are won here.").mbText(.body, color: MB.inkSoft)
            }
            ForEach(s.groups) { (g: TrophySummary.Group) in
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(g.title).mbText(.cardTitle, color: MB.ink)
                        Spacer(minLength: MB.Space.s)
                        Text("\(g.won) of \(g.niches.count)").mbText(.caption, color: MB.inkSoft).monospacedDigit()
                    }
                    LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
                        ForEach(g.niches) { (n: TrophySummary.Niche) in
                            VStack(spacing: MB.Space.xs) {
                                NicheCell(picture: .trophy(key: n.key), name: n.name, plate: n.plate, rarity: nil, isNew: n.isNew, locked: !n.won, waiting: n.waiting)
                                if let fraction = n.fraction {
                                    MBProgressBar(fraction: fraction, tint: MB.brass, height: 4).accessibilityHidden(true)
                                }
                                if !n.firstWon.isEmpty {
                                    Text(n.firstWon).mbText(.micro, color: MB.inkSoft).multilineTextAlignment(.center)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .accessibilityIdentifier("trophy-first-" + n.id)
                                }
                                if !n.need.isEmpty {
                                    Text(n.need).mbText(.micro, color: MB.inkSoft).multilineTextAlignment(.center)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .accessibilityIdentifier("trophy-need-" + n.id)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

struct YearTrophyStrip: View {
    @Environment(GameStore.self) private var store
    private let columns: [GridItem] = [GridItem(.adaptive(minimum: 80), spacing: MB.Space.gutter, alignment: .top)]

    var body: some View {
        let won: [Trophies.Entry] = store.engine.map { (e: GameEngine) -> [Trophies.Entry] in TrophyList.unlocked(e).filter { $0.id.hasPrefix("yg_") } } ?? []
        if LaterFeatures.offers(.trophiesAndCollections) && !won.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Year trophies").mbText(.cardTitle, color: MB.ink)
                LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
                    ForEach(won) { (t: Trophies.Entry) in
                        NicheCell(picture: .trophy(key: ArtLibrary.trophyKey(id: t.id, group: t.group)), name: t.name,
                                  plate: t.times > 1 ? "Won \(t.times) years" : GameCalendar.dateString(week: t.reachedWeek ?? 0), rarity: nil, isNew: false, locked: false)
                            .accessibilityIdentifier("year-trophy-" + t.id)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("year-trophies")
        }
    }
}
