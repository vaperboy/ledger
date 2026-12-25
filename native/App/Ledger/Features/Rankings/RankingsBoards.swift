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
    @DayKept("rankings.view") private var view: RankView = .world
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
    @State private var choosing = false
    @State private var moreOpen = false
    @State private var topShown = false
    @State private var hallShown = false
    @State private var slow = false
    @State private var friendsShown = false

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
                .onChange(of: store.appRequest, initial: true) { _, _ in answerRace() }
                .onChange(of: view) { _, now in
                    selection.boardHelpful = false
                    if let before = held[now] {
                        fetched = before
                        Task { await refresh(e) }
                    }
                    Task { await load(e) }
                }
                .task(id: fetched == nil) {
                    slow = false
                    guard fetched == nil else { return }
                    try? await Task.sleep(for: .seconds(5))
                    slow = !Task.isCancelled
                }
                .mbSheet(isPresented: $choosing, title: "Choose a list", detent: .page) {
                    RankChooser(pick: RankPick(kind, helpful: helpful), view: view, city: cityName(e), country: countryName(e), onPick: { pick($0) }, onView: { (v: RankView) in
                        selection.boardHelpful = false
                        view = v
                    }, close: { choosing = false })
                }
                .navigationDestination(isPresented: $friendsShown) { FriendsScreen().environment(store).environment(online) }
                .navigationDestination(item: $opened) { (o: RankOpened) in
                    PlayerProfileView(playerID: o.id, knownName: o.name).id(o.id)
                }
        }
    }

    private func answerRace() {
        guard store.takeFriendRaceRequest() else { return }
        selection.boardHelpful = false
        kind = .weekProfit
        view = .friends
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

    private func cityName(_ e: GameEngine) -> String {
        let cities: Set<String> = Set(e.state.companies.filter { $0.status.isLive }.map(\.cityID))
        if cities.count > 1 { return "Your cities" }
        let id: String = cities.first ?? e.state.player.cityID
        return e.homeCountry.cities.first { $0.id == id }?.name ?? "Your city"
    }

    private func countryName(_ e: GameEngine) -> String { OnlineCountry.name(e.state.homeCountryCode) }

    private var picker: some View {
        HStack(spacing: MB.Space.s) {
            pill(RankChoice.title(RankPick(kind, helpful: helpful)), id: "rank-choose-list")
            if !helpful { pill(store.engine.map { RankChoice.title(view, city: cityName($0), country: countryName($0)) } ?? RankChoice.title(view), id: "rank-choose-scope") }
        }
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.top, MB.Space.m)
    }

    private func pill(_ title: String, id: String) -> some View {
        Button {
            MBHaptics.play(.tick)
            choosing = true
        } label: {
            HStack(spacing: MB.Space.xs) {
                Text(title).mbText(.momentTitle).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: MB.Space.xs)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.ink).rotationEffect(.degrees(90))
            }
            .padding(.horizontal, MB.Space.l)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .overlay(Capsule().strokeBorder(MBInk(MB.ink), lineWidth: MB.Stroke.rim))
            .contentShape(Capsule())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(id)
    }

    private func pick(_ p: RankPick) {
        selection.boardHelpful = p == .helpful
        if let k = p.kind { kind = k }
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

    private func ownWaitingRow(_ e: GameEngine) -> some View {
        let mine: LeaderboardSubmission = e.shownLeaderboardRow(playerID: online.profile?.id ?? "me")
        let cur: Currency = e.homeCurrency
        let value: Double = mine.value(kind)
        let name: String = e.state.player.name
        let row = RankRowLine(id: mine.playerID, rank: view == .world ? BoardRankMemory.lastRank(kind) ?? 0 : 0, name: name, value: value,
                              valueText: kind == .netWorth ? cur.compact(value) : MarketFormat.money(value, cur),
                              isYou: true, avatar: .name(name, isYou: true), showsFigure: kind != .weekProfit || mine.weekProfit != nil)
        return RankRow(line: row, tradingResult: kind != .netWorth)
            .padding(.top, MB.Space.s)
    }

    private func content(_ e: GameEngine) -> some View {
        MBScroll {
            VStack(spacing: 0) {
                if helpful {
                    RankCaptionRow(caption: "Helping new players, in the whole world")
                        .padding(.horizontal, MB.Space.stageSide)
                        .padding(.bottom, MB.Space.s)
                } else {
                    hero(e)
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
                    } else {
                        ownWaitingRow(e)
                    }
                }
                links
            }
            .padding(.horizontal, -MB.Space.page)
        }
    }

    private var reviewsOpen: Bool {
        guard let e = store.engine else { return false }
        return PhoneTab.reviews.visibility(e) == .open
    }

    private var links: some View {
        VStack(spacing: 0) {
            if view != .friends {
                link("Friends", "This week\u{2019}s race, win gold", id: "rank-friends") {
                    selection.boardHelpful = false
                    view = .friends
                }
            }
            link("More", reviewsOpen ? "Top 10, Hall of Fame, reviews" : "Top 10, Hall of Fame", open: moreOpen, id: "rank-more") {
                withAnimation(MBMotion.enter) { moreOpen.toggle() }
            }
            if moreOpen {
                link("Top 10", "The ten best", open: topShown, id: "rank-top") { withAnimation(MBMotion.enter) { topShown.toggle() } }
                if topShown, let b = board {
                    RankBoardList(title: "Top 10", lines: b.best, around: [], tradingResult: kind != .netWorth,
                                  onOpen: { (o: RankOpened) in opened = o })
                }
                link("Hall of Fame", hallLine, open: hallShown, id: "rank-hall") { withAnimation(MBMotion.enter) { hallShown.toggle() } }
                if hallShown { RankingRecords() }
                if reviewsOpen {
                    link("Customer reviews", reviewLine, id: "phone-tab-Reviews") { selection.tab = .reviews }
                }
            }
        }
        .padding(.top, MB.Space.s)
    }

    private var reviewLine: String {
        guard let e = store.engine else { return "" }
        let s: ReviewsSummary = ReviewsSummary.make(e, companyID: 0, isNew: { (_: String) -> Bool in false })
        return RankChoice.reviews(enough: s.enough, rating: s.rating, word: s.word)
    }

    private var hallLine: String {
        guard let s = store.summary(RankingRecordsSummary.key, { (e: GameEngine) -> RankingRecordsSummary in RankingRecordsSummary.make(e) }) else { return "" }
        return s.inHall ? "\(s.rankTitle), you are in" : "\(s.rankTitle), not in yet"
    }

    private func link(_ title: String, _ line: String, open: Bool? = nil, id: String, action: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            HStack(spacing: MB.Space.m) {
                Text(title).mbText(.name)
                Spacer(minLength: MB.Space.s)
                Text(line).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.ink).rotationEffect(.degrees(open == nil ? 0 : (open == true ? -90 : 90)))
            }
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch + MB.Space.s)
            .overlay(alignment: .bottom) { Rectangle().fill(MBInk(MB.ink)).opacity(0.15).frame(height: MB.Stroke.hair) }
            .padding(.horizontal, MB.Space.stageSide)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(id)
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
                             actionTitle: "Find friends", action: { openFriends() }, actionID: "board-find-friends")
                    .padding(.horizontal, MB.Space.stageSide)
                    .accessibilityIdentifier("board-empty")
            }
        case .alone:
            EmptyView()
        }
    }

    @ViewBuilder private func board(_ b: RankBoardSummary) -> some View {
        if !notCounted {
            let rows: [RankRowLine] = showBefore ? (replay?.before ?? b.top) : b.top
            RankBoardList(title: "",
                          lines: RankWindow.of(rows + (showBefore ? [] : b.around)), around: [],
                          tradingResult: kind != .netWorth, onOpen: { (o: RankOpened) in opened = o })
                .id("\(kind.rawValue).\(shownView.rawValue)")
                .padding(.top, MB.Space.s)
        }
    }

    private var notCounted: Bool { kind == .weekProfit && board?.you == nil && (changes.weeksLeft ?? 0) > 0 }

    @ViewBuilder private func hero(_ e: GameEngine) -> some View {
        if fetched != nil, let b = board {
            if notCounted, let weeks = changes.weeksLeft {
                RankWaitHero(weeksLeft: weeks, daysLeft: changes.daysLeft ?? 0, onRichest: { kind = .netWorth })
            } else {
                RankHeroView(rank: heroShown, count: b.count, moved: moved, next: b.next,
                             join: kind == .weekProfit && b.you == nil ? RankJoin.line(weeksLeft: changes.weeksLeft, daysLeft: changes.daysLeft) : nil,
                             onFriends: { openFriends() })
            }
        } else {
            RankHeroSkeleton(last: view == .world ? BoardRankMemory.lastRank(kind) : nil, slow: slow, retry: { Task { await load(e) } })
        }
    }

    private func openFriends() { friendsShown = true }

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
        return RankBoardSummary(heroRank: standing.you?.rank, count: standing.count, top: top, around: around, you: you, next: next,
                                best: standing.top.prefix(10).map(lines))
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
        let missing: [String] = RankLooks.missing(rows: b.top + b.around + b.best, known: profiles)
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
