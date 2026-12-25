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

    @DayKept("rankings.kind") private var kind: LeaderboardKind = .weekProfit
    @DayKept("rankings.view") private var view: RankView = .nearby
    @State private var friends: [PlayerProfile] = []
    @State private var friendRows: [LeaderboardSubmission]?
    @State private var changes = BoardChanges()
    @State private var moved: Int?
    @State private var others: [LeaderboardSubmission] = []
    @State private var loaded = false
    @State private var realCount: Int?
    @State private var board: RankBoardSummary?
    @State private var replay: RankReplay?
    @State private var showBefore = false
    @State private var heroShown: Int?
    @State private var profiles: [String: PlayerProfile] = [:]
    @State private var opened: RankOpened?
    @State private var helpful = false
    @State private var waiting: [WaitingFriend] = []

    private static let service: any LeaderboardService = LeaderboardBackend.make()
    private static let publishedKey = "rankings.publishedWeek"

    private var scope: LeaderboardScope { view == .friends ? .friends : selection.boardScope }

    var body: some View {
        if let e = store.engine {
            content(e)
                .task(id: e.state.week) { await load(e) }
                .task { waiting = (try? await online.service.waitingFriends()) ?? [] }
                .onChange(of: kind) { _, _ in Task { await refresh(e) } }
                .onChange(of: selection.boardScope) { _, _ in
                    loaded = false
                    Task { await load(e) }
                }
                .onChange(of: view) { _, _ in
                    loaded = false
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

    private var selectors: some View {
        let stacked = AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s))
        let row = AnyLayout(HStackLayout(spacing: MB.Space.s))
        return ViewThatFits(in: .horizontal) {
            pills(type.isAccessibilitySize ? stacked : row)
            pills(stacked)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.top, MB.Space.s)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Ranked by")
    }

    private func pills(_ layout: AnyLayout) -> some View {
        layout {
            ForEach(Array(LeaderboardKind.allCases), id: \.self) { (k: LeaderboardKind) in kindButton(k) }
            helpfulButton
        }
        .padding(MB.Space.xxs)
        .overlay { RoundedRectangle(cornerRadius: MB.Space.stageSide, style: .continuous).strokeBorder(MBInk(MB.ink), lineWidth: MB.Stroke.rim) }
    }

    private var places: some View {
        HStack(spacing: MB.Space.l) {
            ForEach([LeaderboardScope.global, .city, .country], id: \.self) { (s: LeaderboardScope) in
                let on: Bool = selection.boardScope == s
                Button {
                    guard !on else { return }
                    MBHaptics.play(.select)
                    MBSound.play(.select)
                    selection.boardScope = s
                } label: {
                    Text(s.title)
                        .underline(on)
                        .mbText(on ? .bodyStrong : .body, color: on ? MB.ink : MB.inkSoft)
                        .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("board-scope-\(s.rawValue)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.stageSide)
    }

    private var helpfulButton: some View {
        Button {
            guard !helpful else { return }
            MBHaptics.play(.select)
            MBSound.play(.select)
            helpful = true
        } label: {
            Text("Helpful")
                .mbText(.momentTitle, color: helpful ? MB.brassInk : MB.ink)
                .padding(.horizontal, MB.Space.l)
                .frame(minHeight: MB.Space.touch)
                .background {
                    if helpful { Capsule().fill(MBInk(MB.ink)) }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("board-kind-helpful")
        .accessibilityAddTraits(helpful ? .isSelected : [])
    }

    private func kindButton(_ k: LeaderboardKind) -> some View {
        let on: Bool = kind == k && !helpful
        return Button {
            guard !on else { return }
            MBHaptics.play(.select)
            MBSound.play(.select)
            helpful = false
            kind = k
        } label: {
            Text(Self.title(k))
                .mbText(.momentTitle, color: on ? MB.brassInk : MB.ink)
                .padding(.horizontal, MB.Space.l)
                .frame(minHeight: MB.Space.touch)
                .background {
                    if on { Capsule().fill(MBInk(MB.ink)) }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("board-kind-\(k.rawValue)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private static func title(_ k: LeaderboardKind) -> String {
        switch k {
        case .weekProfit: return "Best profit"
        case .netWorth: return "Richest"
        case .tradingResult: return "Trading result"
        }
    }

    private var caption: String {
        switch kind {
        case .weekProfit: return "What your companies earn per game week. Counted after 26 game weeks and 7 real days."
        case .netWorth: return "Net worth today: everything you own, minus what you owe."
        case .tradingResult: return "Trading result is what you made on the exchange: shares sold and shares still held, fees included."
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
                if !helpful { hero }
                RankRule()
                ScrollView(.horizontal) { selectors }
                    .scrollIndicators(.hidden)
                if helpful {
                    HelpfulBoard()
                        .padding(.horizontal, MB.Space.stageSide)
                        .padding(.top, MB.Space.page)
                } else {
                    if view != .friends { places }
                    if view == .friends { FriendRaceBoard() }
                    if loaded, realCount == 0, online.offline {
                        MBEmptyState.error(title: "You are offline, so other players could not be loaded.", retry: { Task { await load(e) } })
                    }
                    if loaded, let b = board {
                        if b.count <= 1 && (view != .friends || friends.isEmpty) && (kind != .weekProfit || b.you != nil) { alone }
                        board(b)
                        waitingLines
                        unlisted
                    } else if !loaded {
                        MBSkeletonCard(kind: .half)
                            .padding(.horizontal, MB.Space.stageSide)
                            .padding(.top, MB.Space.page)
                    }
                }
            }
            .padding(.horizontal, -MB.Space.page)
        }
    }

    @ViewBuilder private var unlisted: some View {
        let rest: [PlayerProfile] = view == .friends ? RankWeek.unlisted(friends: friends, rows: RankWeek.friendRows(all: others, ids: Set(friends.map(\.id)), server: friendRows)) : []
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

    private var alone: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(view == .friends ? "None of your friends are on this board yet." : "You are the only player on this board so far.")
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

    @ViewBuilder private func board(_ b: RankBoardSummary) -> some View {
        Text(caption)
            .mbText(.caption, color: MB.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, MB.Space.stageSide)
            .padding(.vertical, MB.Space.s)
        RankBoardList(title: view == .world ? "Top players" : view.rawValue,
                      lines: showBefore ? (replay?.before ?? b.top) : b.top, around: showBefore ? [] : b.around,
                      tradingResult: kind != .netWorth, onOpen: { (o: RankOpened) in opened = o })
            .id("\(kind.rawValue).\(scope.rawValue).\(view.rawValue)")
        if kind == .netWorth {
            Text("Richest counts from your first day.")
                .mbText(.caption, color: MB.inkSoft)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, MB.Space.stageSide)
                .padding(.top, MB.Space.m)
        }
        RankingRecords()
    }

    private var scopeLine: String {
        if view == .friends { return "Among your friends" }
        switch scope {
        case .global: return "In the whole world"
        case .city: return "In your city"
        case .country: return "In your country"
        case .friends: return "Among your friends"
        }
    }

    @ViewBuilder private var hero: some View {
        if loaded, let b = board {
            RankHeroView(rank: heroShown, count: b.count, moved: moved, you: b.you, next: b.next,
                         caption: scopeLine, tradingResult: kind != .netWorth)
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
                           moved: moves(kind)[x.id])
    }

    private func summarise(_ e: GameEngine, _ me: LeaderboardSubmission) -> RankBoardSummary {
        let cur: Currency = e.homeCurrency
        let shownView: RankView = view
        let shownOthers: [LeaderboardSubmission] = shownView == .friends
            ? RankWeek.friendRows(all: others, ids: Set(friends.map(\.id)), server: friendRows) : others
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
        guard view == .world, scope == .global, let you = b.you else { return nil }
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
        let me: LeaderboardSubmission = ownRow(e)
        let b: RankBoardSummary = summarise(e, me)
        board = b
        let stored: Int? = view == .friends ? nil : b.you.flatMap { (you: RankRowLine) -> Int? in RankWeek.moved(kind, scope: scope, week: e.state.week, rank: you.rank) }
        moved = RankWeek.playerMoved(server: b.you?.moved, stored: stored)
        if view != .world, scope == .global, view != .friends, let you = b.you {
            UserDefaults.standard.set(you.rank, forKey: BoardRankMemory.rankKey(kind))
        }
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
        if served == nil, scope == .friends { selection.boardScope = .global }
        let wanted: LeaderboardScope = scope
        let shownView: RankView = view
        var mine: [PlayerProfile] = []
        var rows: [LeaderboardSubmission]?
        if shownView == .friends {
            mine = (try? await online.service.friends())?.friends ?? []
            rows = served
        }
        let moves: BoardChanges = await Self.service.changes(scope: wanted)
        let listed: LeaderboardScope = wanted == .friends ? .global : wanted
        let real: [LeaderboardSubmission] = await Self.service.submissions(scope: listed).filter { (s: LeaderboardSubmission) -> Bool in s.playerID != me.playerID }
        guard wanted == scope, shownView == view else { return }
        others = real
        friends = mine
        friendRows = rows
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
        let me: LeaderboardSubmission = ownRow(e)
        board = summarise(e, me)
    }
}
