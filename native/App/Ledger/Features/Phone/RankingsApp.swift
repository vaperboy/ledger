import SwiftUI
import GameCore
import Countries
import Events
import Businesses
import Simulation

struct RankingsApp: View {
    @Environment(GameStore.self) var store

    var body: some View {
        Group {
            if store.engine != nil { RankingsBoards() } else { Color.clear }
        }
        .accessibilityIdentifier("rankings-app")
        .mbScreen(title: "Rankings", accent: PhoneApp.rankings.mbAccent, showsBack: true, pinned: { PhoneTabBar() }, trailing: { EmptyView() })
    }
}

enum RankAvatar: Equatable {
    case directory(PlayerProfile)
    case name(String, isYou: Bool)
}

struct RankRowLine: Equatable, Identifiable {
    var id: String
    var rank: Int
    var name: String
    var value: Double
    var valueText: String
    var isYou: Bool
    var avatar: RankAvatar
    var showsFigure: Bool
}

struct RankBoardSummary: Equatable {
    var heroRank: Int?
    var count: Int
    var top: [RankRowLine]
    var around: [RankRowLine]
    var you: RankRowLine?
}

enum RankLooks {
    static func missing(rows: [RankRowLine], known: [String: PlayerProfile]) -> [String] {
        var seen: Set<String> = []
        return rows.filter { (l: RankRowLine) -> Bool in !l.isYou && !isComputer(l.id) }.map { (l: RankRowLine) -> String in l.id }
            .filter { (id: String) -> Bool in known[id] == nil && seen.insert(id).inserted }
    }

    static func isComputer(_ id: String) -> Bool { id.hasPrefix("cp-") }
}

struct RankOpened: Identifiable, Hashable {
    var id: String
    var name: String
}

private struct RankReplay {
    var before: [RankRowLine]
    var oldRank: Int
}

struct RankingsBoards: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.mbMotion) private var motion

    @State private var kind: LeaderboardKind = .netWorth
    @State private var scope: LeaderboardScope = .global
    @State private var others: [LeaderboardSubmission] = []
    @State private var loaded = false
    @State private var realCount: Int?
    @State private var board: RankBoardSummary?
    @State private var replay: RankReplay?
    @State private var showBefore = false
    @State private var heroShown: Int?
    @State private var profiles: [String: PlayerProfile] = [:]
    @State private var opened: RankOpened?

    private static let service: any LeaderboardService = LeaderboardBackend.make()
    private static let publishedKey = "rankings.publishedWeek"

    var body: some View {
        if let e = store.engine {
            content(e)
                .task(id: e.state.week) { await load(e) }
                .onChange(of: kind) { _, _ in Task { await refresh(e) } }
                .onChange(of: scope) { _, _ in
                    loaded = false
                    Task { await load(e) }
                }
                .navigationDestination(item: $opened) { (o: RankOpened) in
                    PlayerProfileView(playerID: o.id, knownName: o.name).id(o.id)
                }
        }
    }

    private var selectors: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            WrapRow(spacing: MB.Space.s) {
                ForEach(LeaderboardKind.allCases, id: \.self) { (k: LeaderboardKind) in
                    MBChip(title: Self.title(k), isSelected: kind == k) { kind = k }
                        .accessibilityIdentifier("board-kind-\(k.rawValue)")
                }
            }
            WrapRow(spacing: MB.Space.s) {
                ForEach(LeaderboardScope.allCases, id: \.self) { (s: LeaderboardScope) in
                    MBChip(title: s.title, isSelected: scope == s) { scope = s }
                        .accessibilityIdentifier("board-scope-\(s.rawValue)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static func title(_ k: LeaderboardKind) -> String { k == .netWorth ? "Net worth" : "Trading result" }

    private func content(_ e: GameEngine) -> some View {
        MBScroll {
            selectors
            hero
            if loaded, realCount == 0, online.offline {
                MBEmptyState.error(title: "You are offline, so other players could not be loaded.", retry: { Task { await load(e) } })
            }
            if loaded, let b = board {
                lists(b)
                Text(kind == .netWorth ? "Net worth counts companies you cannot sell in a day for less."
                                       : "Trading result is what you made on the exchange: shares sold and shares still held, fees included.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                RankingRecords()
            } else if !loaded {
                MBSkeletonCard(kind: .half)
            }
        }
    }

    private var scopeLine: String {
        switch scope {
        case .global: return "In the whole world"
        case .city: return "In your city"
        case .country: return "In your country"
        }
    }

    private func valueColor(_ l: RankRowLine) -> Color { kind == .tradingResult ? MB.change(l.value) : MB.ink }

    @ViewBuilder private var hero: some View {
        if loaded, let b = board {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(kind == .netWorth ? "Your place by net worth" : "Your place by trading result").mbText(.caption, color: MB.inkSoft)
                if let r = heroShown {
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                        Text("#\(r)").mbText(.heroFigure, color: MB.brassHi).contentTransition(.numericText(value: Double(r)))
                        Text(b.count == 1 ? "of 1 player" : "of \(b.count) players").mbText(.body, color: MB.inkSoft)
                    }
                    if let y = b.you { Text(y.valueText).mbText(.bigFigure, color: valueColor(y)) }
                } else {
                    Text("Not placed").mbText(.bigFigure, color: MB.inkSoft)
                }
                Text(scopeLine).mbText(.caption, color: MB.inkSoft)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("board-hero")
        } else {
            MBSkeletonCard(kind: .hero)
        }
    }

    @ViewBuilder private func lists(_ b: RankBoardSummary) -> some View {
        let lines: [RankRowLine] = showBefore ? (replay?.before ?? b.top) : b.top
        Group {
            if !lines.isEmpty {
                HStack(alignment: .top, spacing: MB.Space.s) {
                    ForEach(Array(lines.prefix(3))) { (l: RankRowLine) in podiumCard(l) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if lines.count > 3 { rowsCard(title: "Top players", lines: Array(lines.dropFirst(3))) }
            if !showBefore, !b.around.isEmpty { rowsCard(title: "Around you", lines: b.around) }
        }
        .transition(.opacity)
    }

    private func rowsCard(title: String, lines: [RankRowLine]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title).mbText(.cardTitle)
            MBRowStack(inset: 0) {
                ForEach(lines) { (l: RankRowLine) in row(l) }
            }
        }
        .padding(.horizontal, MB.Space.l)
        .padding(.vertical, MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    @ViewBuilder private func linked(_ l: RankRowLine, @ViewBuilder _ cell: () -> some View) -> some View {
        if l.isYou || RankLooks.isComputer(l.id) {
            cell()
        } else {
            let target: RankOpened = RankOpened(id: l.id, name: l.name)
            Button { opened = target } label: { cell() }
                .buttonStyle(MBPressStyle())
        }
    }

    private func podiumCard(_ l: RankRowLine) -> some View {
        linked(l) {
            VStack(spacing: MB.Space.s) {
                Text("\(l.rank)").mbText(.cardFigure, color: l.rank == 1 || l.isYou ? MB.brassHi : MB.inkSoft)
                avatar(l.avatar, 56)
                Text(l.isYou ? "You" : l.name).mbText(.name, color: l.isYou ? MB.brassHi : MB.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if l.showsFigure {
                    Text(l.valueText).mbText(.rowFigure, color: valueColor(l)).lineLimit(1).minimumScaleFactor(0.5)
                }
            }
            .padding(.horizontal, MB.Space.s)
            .padding(.vertical, MB.Space.m)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .mbCard(lift: .flat, tint: l.isYou ? MB.brass : nil)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(l.isYou ? "board-you" : "board-row-\(l.rank)")
        }
    }

    private func row(_ l: RankRowLine) -> some View {
        linked(l) {
            HStack(spacing: MB.Space.m) {
                Text("\(l.rank)").mbText(.rowFigure, color: l.isYou ? MB.brassHi : MB.inkSoft)
                    .contentTransition(.numericText(value: Double(l.rank)))
                    .frame(width: 32, alignment: .leading)
                avatar(l.avatar, 36)
                HStack(spacing: MB.Space.xs) {
                    Text(l.isYou ? "You" : l.name).mbText(.name, color: l.isYou ? MB.brassHi : MB.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if let flair = flair(l) { FlairMark(reward: flair, size: 18, glows: false) }
                }
                Spacer(minLength: MB.Space.s)
                if l.showsFigure {
                    Text(l.valueText).mbText(.rowFigure, color: valueColor(l)).lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            .padding(.vertical, MB.Space.s)
            .frame(minHeight: MB.Space.row)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(l.isYou ? "board-you" : "board-row-\(l.rank)")
        }
    }

    private func flair(_ l: RankRowLine) -> SeasonReward? {
        switch l.avatar {
        case .directory(let p): return PlayerLookArt.flair(p.avatarLook)
        case .name(_, let isYou): return isYou ? PlayerLookArt.ownFlair : nil
        }
    }

    @ViewBuilder private func avatar(_ a: RankAvatar, _ size: CGFloat) -> some View {
        switch a {
        case .directory(let p):
            PlayerAvatar(player: p, size: size)
        case .name(let n, let isYou):
            PlayerAvatar(name: n, isYou: isYou, size: size)
        }
    }

    private func line(_ x: LeaderboardEntry, cur: Currency, kind: LeaderboardKind, profiles: [String: PlayerProfile]) -> RankRowLine {
        let privacy: PrivacyLevel = x.isYou ? .everyone : BoardProfiles.privacy(playerID: x.id)
        let avatar: RankAvatar
        if !x.isYou, let p = profiles[x.id] { avatar = .directory(p) } else { avatar = .name(x.name, isYou: x.isYou) }
        return RankRowLine(id: x.id, rank: x.rank, name: x.name, value: x.value,
                           valueText: kind == .netWorth ? cur.short(x.value) : MarketFormat.money(x.value, cur),
                           isYou: x.isYou, avatar: avatar,
                           showsFigure: ProfileVisibility.showsBoardFigure(privacy))
    }

    private func summarise(_ e: GameEngine, _ me: LeaderboardSubmission) -> RankBoardSummary {
        let cur: Currency = e.homeCurrency
        let view: LeaderboardView = Leaderboards.view(kind, me: me, others: others)
        let k: LeaderboardKind = kind
        let lines: (LeaderboardEntry) -> RankRowLine = { (x: LeaderboardEntry) -> RankRowLine in
            line(x, cur: cur, kind: k, profiles: profiles)
        }
        let you: RankRowLine? = view.you.map(lines)
        return RankBoardSummary(heroRank: view.you?.rank, count: view.count,
                                top: view.top.map(lines), around: view.around.map(lines), you: you)
    }

    private func climb(_ b: RankBoardSummary, week: Int) -> RankReplay? {
        guard scope == .global, let you = b.you else { return nil }
        let d = UserDefaults.standard
        let rankKey = "rankings.lastRank.\(kind.rawValue)"
        let weekKey = "rankings.lastWeek.\(kind.rawValue)"
        let lastRank: Int = d.integer(forKey: rankKey)
        let lastWeek: Int? = d.object(forKey: weekKey) == nil ? nil : d.integer(forKey: weekKey)
        d.set(you.rank, forKey: rankKey)
        d.set(week, forKey: weekKey)
        guard lastWeek != week, lastRank > you.rank else { return nil }
        var list: [RankRowLine] = (b.top + b.around).filter { (l: RankRowLine) -> Bool in !l.isYou }
        for i in list.indices where list[i].rank >= you.rank && list[i].rank <= lastRank - 1 { list[i].rank -= 1 }
        var mine: RankRowLine = you
        mine.rank = lastRank
        let at: Int = list.firstIndex { (l: RankRowLine) -> Bool in l.rank >= lastRank } ?? list.count
        list.insert(mine, at: at)
        return RankReplay(before: list, oldRank: lastRank)
    }

    private func refresh(_ e: GameEngine) async {
        guard loaded else { return }
        let me: LeaderboardSubmission = e.shownLeaderboardRow(playerID: online.profile?.id ?? "me")
        let b: RankBoardSummary = summarise(e, me)
        board = b
        if let r = climb(b, week: e.state.week) {
            replay = r
            heroShown = r.oldRank
            showBefore = true
            await play(r, to: b.heroRank)
        } else {
            replay = nil
            showBefore = false
            heroShown = b.heroRank
        }
    }

    private func play(_ r: RankReplay, to rank: Int?) async {
        try? await Task.sleep(for: .milliseconds(400))
        MBHaptics.play(.select)
        MBSound.play(.select)
        if motion.reduceMotion {
            withAnimation(MBMotion.timed(.easeInOut, 0.15)) {
                showBefore = false
                heroShown = rank
            }
        } else {
            withAnimation(MBMotion.enter) { showBefore = false }
            withAnimation(MBMotion.roll) { heroShown = rank }
        }
        try? await Task.sleep(for: .milliseconds(500))
        MBHaptics.play(.figureLand)
        MBSound.play(.figureLand)
        replay = nil
    }

    private func load(_ e: GameEngine) async {
        let me: LeaderboardSubmission = e.leaderboardSubmission(playerID: online.profile?.id ?? "me")
        let publishedKey: String = Self.publishedKey + "." + me.playerID
        if UserDefaults.standard.object(forKey: publishedKey) as? Int != e.state.week {
            await Self.service.publish(me)
            UserDefaults.standard.set(e.state.week, forKey: publishedKey)
        }
        let wanted: LeaderboardScope = scope
        let real: [LeaderboardSubmission] = await Self.service.submissions(scope: wanted).filter { (s: LeaderboardSubmission) -> Bool in s.playerID != me.playerID }
        guard wanted == scope else { return }
        let computers: [LeaderboardSubmission] = wanted == .global ? e.computerLeaderboardRows() : wanted == .country ? e.computerLeaderboardRows(countryCode: e.state.homeCountryCode) : []
        others = real + computers
        realCount = real.count
        profiles = Dictionary(OnlineDirectoryCache.players.map { (p: PlayerProfile) -> (String, PlayerProfile) in (p.id, p) }, uniquingKeysWith: { a, _ in a })
        loaded = true
        await refresh(e)
        await fetchLooks(e)
    }

    private func fetchLooks(_ e: GameEngine) async {
        guard let b = board else { return }
        let missing: [String] = RankLooks.missing(rows: b.top + b.around, known: profiles)
        guard !missing.isEmpty else { return }
        let service: any OnlineService = online.service
        let found: [PlayerProfile] = await withTaskGroup(of: PlayerProfile?.self) { (group: inout TaskGroup<PlayerProfile?>) -> [PlayerProfile] in
            for id in missing { group.addTask { try? await service.profile(id: id) } }
            var out: [PlayerProfile] = []
            for await p in group { if let p { out.append(p) } }
            return out
        }
        guard !found.isEmpty else { return }
        for p in found { profiles[p.id] = p }
        let me: LeaderboardSubmission = e.shownLeaderboardRow(playerID: online.profile?.id ?? "me")
        board = summarise(e, me)
    }
}
