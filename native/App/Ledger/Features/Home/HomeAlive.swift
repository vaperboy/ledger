import SwiftUI
import GameCore
import Businesses
import Property
import Simulation

struct HomeNeedsSummary: Equatable, Sendable {
    enum Target: Equatable, Sendable {
        case message(Int)
        case group
        case staff(Int)
        case company(Int)
    }

    struct Row: Equatable, Sendable, Identifiable {
        var id: String
        var icon: MBIcon
        var title: String
        var detail: String
        var target: Target
    }

    var rows: [Row] = []

    static let shownExpiring = 3

    static func ends(expiresWeek: Int, week: Int) -> String {
        let left: Int = expiresWeek - week
        if left <= 0 { return "Ends this week" }
        return left == 1 ? "Ends in 1 week" : "Ends in \(left) weeks"
    }

    static func make(_ e: GameEngine) -> HomeNeedsSummary {
        var rows: [Row] = []
        let waiting: [Message] = e.needsYou
        if waiting.count > 1 {
            let expiring: [Message] = waiting.filter { (m: Message) -> Bool in m.expiresWeek != nil }
                .sorted { (a: Message, b: Message) -> Bool in (a.expiresWeek ?? 0, a.id) < (b.expiresWeek ?? 0, b.id) }
            for m in expiring.prefix(shownExpiring) {
                rows.append(Row(id: "expiring-\(m.id)", icon: .warning, title: e.displayText(m.title, companyID: m.companyID),
                                detail: ends(expiresWeek: m.expiresWeek ?? e.state.week, week: e.state.week), target: .message(m.id)))
            }
        }
        let live: Set<Int> = Set(e.state.liveCompanies.map { (co: Company) -> Int in co.id })
        let offers: Int = e.state.messages.filter { (m: Message) -> Bool in
            m.status == "open" && live.contains(m.companyID) && GroupEntityOwnership.isOwnerOffer(m)
        }.count
        if offers > 0 {
            rows.append(Row(id: "offers", icon: .chartUp, title: offers == 1 ? "1 offer for your companies" : "\(offers) offers for your companies",
                            detail: "Answer in your group", target: .group))
        }
        let open: [TeamOverview.Vacancy] = e.teamOverview().vacancies.filter { (v: TeamOverview.Vacancy) -> Bool in v.needed && v.companyID != nil }
        if let first = open.first, let id = first.companyID {
            rows.append(Row(id: "hiring", icon: .team, title: open.count == 1 ? "1 job to fill" : "\(open.count) jobs to fill",
                            detail: first.title, target: .staff(id)))
        }
        let projects: [ProjectTimeline] = e.projectTimelines().filter { (p: ProjectTimeline) -> Bool in
            (p.kind == .job || p.kind == .event || p.kind == .development) && live.contains(p.companyID)
        }
        if let first = projects.first {
            rows.append(Row(id: "projects", icon: .truck, title: projects.count == 1 ? "1 job under way" : "\(projects.count) jobs under way",
                            detail: e.state.company(first.companyID)?.name ?? "", target: .company(first.companyID)))
        }
        return HomeNeedsSummary(rows: rows)
    }
}

struct HomeNeedsCard: View {
    let summary: HomeNeedsSummary
    let look: PlayerLook
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Needs you").mbText(.cardTitle, color: look.ink).accessibilityAddTraits(.isHeader)
                .padding(.bottom, MB.Space.xs)
            ForEach(Array(summary.rows.enumerated()), id: \.element.id) { (i: Int, row: HomeNeedsSummary.Row) in
                if i > 0 { Rectangle().fill(look.line).frame(height: 1) }
                HomeLineRow(icon: row.icon, tint: look.accent, title: row.title, detail: row.detail, look: look) { open(row.target) }
                    .accessibilityIdentifier("home-needs-" + row.id)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-needs")
    }

    private func open(_ target: HomeNeedsSummary.Target) {
        switch target {
        case .message(let id): store.openMessage(id)
        case .group: store.selectTab(.group)
        case .staff(let id): store.push(.companyAt(id, .staff))
        case .company(let id): store.push(.company(id))
        }
    }
}

struct HomeLineRow: View {
    let icon: MBIcon
    let tint: Color
    let title: String
    let detail: String
    let look: PlayerLook
    let action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            HStack(spacing: MB.Space.m) {
                MBIconView(icon, size: MB.Icon.m, color: tint)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(look.tile))
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).mbText(.name, color: look.ink).lineLimit(3)
                    if !detail.isEmpty { Text(detail).mbText(.caption, color: look.soft).lineLimit(3) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.vertical, MB.Space.s)
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
    }
}

struct HomeCityCard: View {
    let news: [HomeTodaySummary.News]
    let look: PlayerLook
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?

    private var town: CityKey? {
        store.engine.map { (e: GameEngine) -> CityKey in CityKey(countryCode: e.state.homeCountryCode, cityID: e.state.player.cityID) }
    }

    var body: some View {
        let changes: [CityChange] = town.map { (t: CityKey) -> [CityChange] in CityNeighbours.shared.away(t) } ?? []
        VStack(alignment: .leading, spacing: 0) {
            if !changes.isEmpty || !news.isEmpty {
                Text("Around town").mbText(.cardTitle, color: look.ink).accessibilityAddTraits(.isHeader)
                    .padding(.bottom, MB.Space.xs)
                ForEach(changes) { (change: CityChange) in changeRow(change) }
                ForEach(news) { (n: HomeTodaySummary.News) in
                    HomeLineRow(icon: .bell, tint: n.tone > 0 ? look.gain : (n.tone < 0 ? look.loss : look.second),
                                title: n.text, detail: "In the news this week", look: look) { store.openApp(.inbox, tab: .news) }
                        .accessibilityIdentifier("home-city-news-\(n.id)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-city")
        .task(id: town) {
            guard let town, let online, online.isSignedIn else { return }
            await CityNeighbours.shared.load(town, service: online.service)
        }
    }

    private func changeRow(_ change: CityChange) -> some View {
        let words: (String, String) = CityNeighbourWords.changeTitle(change, engine: store.engine)
        return HomeLineRow(icon: .storefront, tint: look.second, title: words.0, detail: words.1, look: look) {
            guard let town else { return }
            store.push(.cityPlace(countryCode: town.countryCode, cityID: town.cityID, placeID: change.placeID))
        }
    }
}
