import SwiftUI
import GameCore
import Countries
import Events
import Businesses
import Simulation

private struct RankReplay {
    var before: [RankRowLine]
    var oldRank: Int
}

struct RankingsBoards: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbMotion) private var motion
    @Environment(PhoneTabSelection.self) private var selection

    @DayKept("rankings.kind") private var kind: LeaderboardKind = .netWorth
    @State private var others: [LeaderboardSubmission] = []
    @State private var loaded = false
    @State private var realCount: Int?
    @State private var board: RankBoardSummary?
    @State private var replay: RankReplay?
    @State private var showBefore = false
    @State private var heroShown: Int?
    @State private var climbed: Int?
    @State private var profiles: [String: PlayerProfile] = [:]
    @State private var opened: RankOpened?
    @State private var changes = BoardChanges()

    private static let service: any LeaderboardService = LeaderboardBackend.make()
    private static let publishedKey = "rankings.publishedWeek"

    private var scope: LeaderboardScope { selection.boardScope }

    var body: some View {
        if let e = store.engine {
            content(e)
                .task(id: e.state.week) { await load(e) }
                .onChange(of: kind) { _, _ in Task { await refresh(e) } }
                .onChange(of: selection.boardScope) { _, _ in
                    loaded = false
                    Task { await load(e) }
                }
                .navigationDestination(item: $opened) { (o: RankOpened) in
                    PlayerProfileView(playerID: o.id, knownName: o.name).id(o.id)
                }
        }
    }

    private var selectors: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s))
            : AnyLayout(HStackLayout(spacing: MB.Space.s))
        return layout {
            ForEach(Array(LeaderboardKind.allCases), id: \.self) { (k: LeaderboardKind) in kindButton(k) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.top, MB.Space.page)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Ranked by")
    }

    private func kindButton(_ k: LeaderboardKind) -> some View {
        let on: Bool = kind == k
        return Button {
            guard !on else { return }
            MBHaptics.play(.select)
            MBSound.play(.select)
            kind = k
        } label: {
            Text(Self.title(k))
                .mbText(.momentTitle, color: on ? MB.brassInk : MB.ink)
                .padding(.horizontal, MB.Space.l)
                .frame(minHeight: MB.Space.touch)
                .background {
                    if on { Rectangle().fill(MBInk(MB.ink)) }
                }
                .overlay { Rectangle().strokeBorder(MBInk(MB.ink), lineWidth: MB.Stroke.rim) }
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("board-kind-\(k.rawValue)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private static func title(_ k: LeaderboardKind) -> String { k == .netWorth ? "Net worth" : "Trading result" }

    private func content(_ e: GameEngine) -> some View {
        MBScroll {
            VStack(spacing: 0) {
                hero
                RankRule()
                selectors
                if loaded, realCount == 0, online.offline {
                    MBEmptyState.error(title: "You are offline, so other players could not be loaded.", retry: { Task { await load(e) } })
                }
                if loaded, let b = board {
                    board(b)
                } else if !loaded {
                    MBSkeletonCard(kind: .half)
                        .padding(.horizontal, MB.Space.stageSide)
                        .padding(.top, MB.Space.page)
                }
            }
            .padding(.horizontal, -MB.Space.page)
        }
    }

    @ViewBuilder private func board(_ b: RankBoardSummary) -> some View {
        RankBoardList(lines: showBefore ? (replay?.before ?? b.top) : b.top, around: showBefore ? [] : b.around,
                      tradingResult: kind == .tradingResult, onOpen: { (o: RankOpened) in opened = o })
            .id("\(kind.rawValue).\(scope.rawValue)")
        Text(kind == .netWorth ? "Net worth counts companies you cannot sell in a day for less."
                               : "Trading result is what you made on the exchange: shares sold and shares still held, fees included.")
            .mbText(.caption, color: MB.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, MB.Space.stageSide)
            .padding(.top, MB.Space.m)
        RankingRecords()
    }

    private var scopeLine: String {
        switch scope {
        case .global: return "In the whole world"
        case .city: return "In your city"
        case .country: return "In your country"
        case .friends: return "Among your friends"
        }
    }

    @ViewBuilder private var hero: some View {
        if loaded, let b = board {
            RankHeroView(rank: heroShown, count: b.count, climbed: climbed, you: b.you, next: b.next,
                         caption: scopeLine, tradingResult: kind == .tradingResult)
        } else {
            MBSkeletonCard(kind: .hero)
                .padding(.horizontal, MB.Space.stageSide)
        }
    }

    private func line(_ x: LeaderboardEntry, cur: Currency, kind: LeaderboardKind, profiles: [String: PlayerProfile]) -> RankRowLine {
        let privacy: PrivacyLevel = x.isYou ? .everyone : BoardProfiles.privacy(playerID: x.id)
        let avatar: RankAvatar
        if !x.isYou, let p = profiles[x.id] { avatar = .directory(p) } else { avatar = .name(x.name, isYou: x.isYou) }
        return RankRowLine(id: x.id, rank: x.rank, name: x.name, value: x.value,
                           valueText: kind == .netWorth ? cur.compact(x.value) : MarketFormat.money(x.value, cur),
                           isYou: x.isYou, avatar: avatar,
                           showsFigure: ProfileVisibility.showsBoardFigure(privacy),
                           moved: (kind == .netWorth ? changes.netWorth : changes.tradingResult)[x.id])
    }

    private func summarise(_ e: GameEngine, _ me: LeaderboardSubmission) -> RankBoardSummary {
        let cur: Currency = e.homeCurrency
        let view: LeaderboardView = Leaderboards.view(kind, me: me, others: others)
        let k: LeaderboardKind = kind
        let lines: (LeaderboardEntry) -> RankRowLine = { (x: LeaderboardEntry) -> RankRowLine in
            line(x, cur: cur, kind: k, profiles: profiles)
        }
        let you: RankRowLine? = view.you.map(lines)
        let top: [RankRowLine] = view.top.map(lines)
        let around: [RankRowLine] = view.around.map(lines)
        let next: RankNext? = RankNext.make(you: you, rows: top + around) { (gap: Double) -> String in
            k == .netWorth ? cur.compact(gap) : MarketFormat.money(gap, cur)
        }
        return RankBoardSummary(heroRank: view.you?.rank, count: view.count, top: top, around: around, you: you, next: next)
    }

    private func climb(_ b: RankBoardSummary, week: Int) -> RankReplay? {
        guard scope == .global, let you = b.you else { return nil }
        let d = UserDefaults.standard
        let rankKey = BoardRankMemory.rankKey(kind)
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
        climbed = nil
        if let r = climb(b, week: e.state.week) {
            climbed = b.you.map { (you: RankRowLine) -> Int in r.oldRank - you.rank }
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
            withAnimation(MBMotion.timed(.easeInOut, MBMotion.quick)) {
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
        let friendRows: [LeaderboardSubmission]? = await Self.service.friends()
        selection.boardFriends = friendRows != nil
        if friendRows == nil, scope == .friends { selection.boardScope = .global }
        let wanted: LeaderboardScope = scope
        let moves: BoardChanges = await Self.service.changes(scope: wanted)
        let real: [LeaderboardSubmission] = await Self.service.submissions(scope: wanted).filter { (s: LeaderboardSubmission) -> Bool in s.playerID != me.playerID }
        guard wanted == scope else { return }
        others = real
        changes = moves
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
