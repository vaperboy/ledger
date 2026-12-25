import SwiftUI
import GameCore
import Countries
import Events
import Businesses
import Simulation

private struct RankFetch {
    var view: RankView
    var others: [LeaderboardSubmission]
    var friends: [PlayerProfile]
    var friendRows: [LeaderboardSubmission]?
    var changes: BoardChanges
}

private struct RankReplay {
    var before: [RankRowLine]
    var oldRank: Int
}

struct RankingsBoards: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.mbMotion) private var motion
    @Environment(PhoneTabSelection.self) private var selection

    @DayKept("rankings.kind") private var kind: LeaderboardKind = .weekProfit
    @DayKept("rankings.view") private var view: RankView = .nearby
    @State private var fetched: RankFetch?
    @State private var held: [RankView: RankFetch] = [:]
    @State private var moved: Int?
    @State private var board: RankBoardSummary?
    @State private var replay: RankReplay?
    @State private var showBefore = false
    @State private var heroShown: Int?
    @State private var profiles: [String: PlayerProfile] = [:]
    @State private var opened: RankOpened?
    @State private var waiting: [WaitingFriend] = []

    private static let service: any LeaderboardService = LeaderboardBackend.make()
    private static let publishedKey = "rankings.publishedWeek"

    private var helpful: Bool { selection.boardHelpful }
    private var shownView: RankView { fetched?.view ?? view }
    private var changes: BoardChanges { fetched?.changes ?? BoardChanges() }

    var body: some View {
        if let e = store.engine {
            content(e)
                .task(id: e.state.week) { await load(e) }
                .task { waiting = (try? await online.service.waitingFriends()) ?? [] }
                .onChange(of: kind) { _, _ in Task { await refresh(e) } }
                .onChange(of: view) { _, now in
                    selection.boardHelpful = false
                    if let before = held[now] {
                        fetched = before
                        Task { await refresh(e) }
                    }
                    Task { await load(e) }
                }
                .navigationDestination(item: $opened) { (o: RankOpened) in
                    PlayerProfileView(playerID: o.id, knownName: o.name).id(o.id)
                }
        }
    }

    @ViewBuilder private var waitingLines: some View {
        if kind == .weekProfit && !waiting.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                ForEach(waiting.prefix(3)) { (f: WaitingFriend) in
                    Text(f.line).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, MB.Space.stageSide)
            .padding(.vertical, MB.Space.m)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("board-waiting-friends")
        }
    }

    private var picker: some View {
        MBSegmented(selection: Binding(get: { RankPick(kind, helpful: helpful) }, set: { pick($0) }),
                    items: RankPick.allCases, title: { (p: RankPick) -> String in p.title }, label: "Ranked by",
                    identifier: { (p: RankPick) -> String in "board-kind-\(p.rawValue)" })
            .padding(.horizontal, MB.Space.stageSide)
            .padding(.top, MB.Space.m)
    }

    private func pick(_ p: RankPick) {
        selection.boardHelpful = p == .helpful
        if let k = p.kind { kind = k }
    }

    private var caption: String {
        switch kind {
        case .weekProfit:
            return changes.weeksLeft != nil ? "What your companies earn per game week." : "What your companies earn per game week. Counted after 26 game weeks and 7 real days."
        case .netWorth: return "Everything you own, minus what you owe. Counts from your first day."
        case .tradingResult: return "What you made on shares, sold and still held, fees included."
        }
    }

    private func moves(_ k: LeaderboardKind) -> [String: Int] {
        switch k {
        case .weekProfit: return changes.weekProfit ?? [:]
        case .netWorth: return changes.netWorth
        case .tradingResult: return changes.tradingResult
        }
    }

    private func ownRow(_ e: GameEngine) -> LeaderboardSubmission {
        var row: LeaderboardSubmission = e.shownLeaderboardRow(playerID: online.profile?.id ?? "me")
        row.weekProfit = changes.mine
        return row
    }

    private func content(_ e: GameEngine) -> some View {
        MBScroll {
            VStack(spacing: 0) {
                if helpful {
                    RankCaptionRow(caption: "Helping new players, in the whole world")
                        .padding(.horizontal, MB.Space.stageSide)
                        .padding(.bottom, MB.Space.s)
                } else {
                    hero
                }
                RankRule()
                picker
                if helpful {
                    HelpfulBoard()
                        .padding(.horizontal, MB.Space.stageSide)
                        .padding(.top, MB.Space.page)
                } else {
                    if view == .friends { FriendRaceBoard() }
                    if let f = fetched, f.others.isEmpty, online.offline {
                        MBEmptyState.error(title: "You are offline, so other players could not be loaded.", retry: { Task { await load(e) } })
                    }
                    if fetched != nil, let b = board {
                        notice(b)
                        board(b)
                        waitingLines
                        unlisted
                        RankingRecords()
                    } else {
                        RankRowsSkeleton()
                    }
                }
            }
            .padding(.horizontal, -MB.Space.page)
        }
    }

    @ViewBuilder private var unlisted: some View {
        let rest: [PlayerProfile] = fetched.map { (f: RankFetch) -> [PlayerProfile] in
            f.view == .friends ? RankWeek.unlisted(friends: f.friends, rows: RankWeek.friendRows(all: f.others, ids: Set(f.friends.map(\.id)), server: f.friendRows)) : []
        } ?? []
        if !rest.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                RankHeading(title: "Not ranked yet")
                ForEach(rest) { (p: PlayerProfile) in
                    Button { opened = RankOpened(id: p.id, name: p.displayName) } label: {
                        Text(p.displayName)
                            .mbText(.bodyStrong)
                            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
                            .padding(.horizontal, MB.Space.stageSide)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("board-unranked-\(p.id)")
                }
            }
        }
    }

    @ViewBuilder private func notice(_ b: RankBoardSummary) -> some View {
        let friendsView: Bool = shownView == .friends
        let state: RankBoardNotice = RankBoardNotice.of(rows: b.top.count + b.around.count, count: b.count, hasYou: b.you != nil,
                                                        friendsView: friendsView, friendCount: fetched?.friends.count ?? 0)
        switch state {
        case .quiet:
            EmptyView()
        case .empty:
            if !(online.offline && (fetched?.others.isEmpty ?? true)) {
                MBEmptyState(drawing: .emptyTray, title: friendsView ? "None of your friends are on this board yet." : "No one is on this board yet.",
                             actionTitle: "Find friends", action: { store.openFriends() }, actionID: "board-find-friends")
                    .padding(.horizontal, MB.Space.stageSide)
                    .accessibilityIdentifier("board-empty")
            }
        case .alone:
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(friendsView ? "None of your friends are on this board yet." : "You are the only player on this board so far.")
                    .mbText(.bodyStrong)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Find friends") { store.openFriends() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("board-find-friends")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, MB.Space.stageSide)
            .padding(.top, MB.Space.page)
        }
    }

    @ViewBuilder private func board(_ b: RankBoardSummary) -> some View {
        Text(caption)
            .mbText(.caption, color: MB.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, MB.Space.stageSide)
            .padding(.top, MB.Space.s)
        RankBoardList(title: shownView.listTitle,
                      lines: showBefore ? (replay?.before ?? b.top) : b.top, around: showBefore ? [] : b.around,
                      tradingResult: kind != .netWorth, onOpen: { (o: RankOpened) in opened = o })
            .id("\(kind.rawValue).\(shownView.rawValue)")
    }

    @ViewBuilder private var hero: some View {
        if fetched != nil, let b = board {
            RankHeroView(rank: heroShown, count: b.count, moved: moved, you: b.you, next: b.next,
                         caption: shownView.line, tradingResult: kind != .netWorth,
                         join: kind == .weekProfit && b.you == nil ? RankJoin.line(weeksLeft: changes.weeksLeft, daysLeft: changes.daysLeft) : nil)
        } else {
            RankHeroSkeleton(caption: view.line)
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
                           moved: moves(kind)[x.id])
    }

    private func summarise(_ e: GameEngine, _ me: LeaderboardSubmission, _ f: RankFetch) -> RankBoardSummary {
        let cur: Currency = e.homeCurrency
        let shownView: RankView = f.view
        let shownOthers: [LeaderboardSubmission] = shownView == .friends
            ? RankWeek.friendRows(all: f.others, ids: Set(f.friends.map(\.id)), server: f.friendRows) : f.others
        let standing: LeaderboardView = Leaderboards.view(kind, me: me, others: shownOthers, topCount: shownView == .nearby ? Int.max : 10)
        let k: LeaderboardKind = kind
        let lines: (LeaderboardEntry) -> RankRowLine = { (x: LeaderboardEntry) -> RankRowLine in
            line(x, cur: cur, kind: k, profiles: profiles)
        }
        let you: RankRowLine? = standing.you.map(lines)
        let top: [RankRowLine] = (shownView == .nearby ? RankWeek.nearby(standing.top) : standing.top).map(lines)
        let around: [RankRowLine] = standing.around.map(lines)
        let next: RankNext? = RankNext.make(you: you, rows: top + around) { (gap: Double) -> String in
            k == .netWorth ? cur.compact(gap) : MarketFormat.money(gap, cur)
        }
        return RankBoardSummary(heroRank: standing.you?.rank, count: standing.count, top: top, around: around, you: you, next: next)
    }

    private func climb(_ b: RankBoardSummary, week: Int) -> RankReplay? {
        guard shownView == .world, let you = b.you else { return nil }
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
        guard let f = fetched else { return }
        let me: LeaderboardSubmission = ownRow(e)
        let b: RankBoardSummary = summarise(e, me, f)
        board = b
        let stored: Int? = f.view == .friends ? nil : b.you.flatMap { (you: RankRowLine) -> Int? in RankWeek.moved(kind, scope: f.view.scope, week: e.state.week, rank: you.rank) }
        moved = RankWeek.playerMoved(server: b.you?.moved, stored: stored)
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
        let served: [LeaderboardSubmission]? = await Self.service.friends()
        selection.boardFriends = served != nil
        let wanted: RankView = view
        var mine: [PlayerProfile] = []
        var rows: [LeaderboardSubmission]?
        if wanted == .friends {
            mine = (try? await online.service.friends())?.friends ?? []
            rows = served
        }
        let moves: BoardChanges = await Self.service.changes(scope: wanted.scope)
        let listed: LeaderboardScope = wanted == .friends ? .global : wanted.scope
        let real: [LeaderboardSubmission] = await Self.service.submissions(scope: listed).filter { (s: LeaderboardSubmission) -> Bool in s.playerID != me.playerID }
        let got: RankFetch = RankFetch(view: wanted, others: real, friends: mine, friendRows: rows, changes: moves)
        held[wanted] = got
        guard wanted == view else { return }
        fetched = got
        profiles = Dictionary(OnlineDirectoryCache.players.map { (p: PlayerProfile) -> (String, PlayerProfile) in (p.id, p) }, uniquingKeysWith: { a, _ in a })
        await refresh(e)
        await fetchLooks(e)
    }

    private func fetchLooks(_ e: GameEngine) async {
        guard let b = board, let f = fetched else { return }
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
        let me: LeaderboardSubmission = ownRow(e)
        board = summarise(e, me, f)
    }
}
