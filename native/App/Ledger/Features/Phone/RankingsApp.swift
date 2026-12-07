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
    var fraction: Double
    var isYou: Bool
    var avatar: RankAvatar
    var showsFigure: Bool
}

struct RankBoardSummary: Equatable {
    var heroRank: Int?
    var heroContext: String
    var count: Int
    var top: [RankRowLine]
    var around: [RankRowLine]
    var you: RankRowLine?
}

private struct RankReplay {
    var before: [RankRowLine]
    var oldRank: Int
}

struct RankingsBoards: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.mbMotion) private var motion
    enum Picking { case board, scope }

    @State private var picking: Picking?
    @State private var kind: LeaderboardKind = .netWorth
    @State private var scope: LeaderboardScope = .global
    @State private var others: [LeaderboardSubmission] = []
    @State private var loaded = false
    @State private var realCount: Int?
    @State private var board: RankBoardSummary?
    @State private var replay: RankReplay?
    @State private var showBefore = false
    @State private var heroShown: Int?
    @State private var sheenOn = false
    @State private var sheenPhase: CGFloat = -0.4
    @State private var youVisible = false
    @State private var profiles: [String: PlayerProfile] = [:]
    @Namespace private var rowsNS

    private static let service: any LeaderboardService = LeaderboardBackend.make()
    private static let publishedKey = "rankings.publishedWeek"

    var body: some View {
        if let e = store.engine {
            content(e)
            .mbSheet(isPresented: Binding(get: { picking != nil }, set: { if !$0 { picking = nil } }),
                     title: picking == .scope ? "Show" : "Board", detent: .fit) { pickerSheet }
            .task(id: e.state.week) { await load(e) }
            .onChange(of: kind) { _, _ in Task { await refresh(e) } }
            .onChange(of: scope) { _, _ in
                loaded = false
                Task { await load(e) }
            }
        }
    }

    private var selectors: some View {
        HStack(spacing: MB.Space.s) {
            Button { picking = .board } label: { selectorLabel(Self.title(kind)) }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("board-kind")
            Button { picking = .scope } label: { selectorLabel(scope.title) }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("board-scope")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var pickerSheet: some View {
        VStack(spacing: MB.Space.s) {
            if picking == .board {
                ForEach(LeaderboardKind.allCases, id: \.self) { (k: LeaderboardKind) in
                    MBChoiceRow(title: Self.title(k), selected: kind == k) {
                        kind = k
                        picking = nil
                    }
                    .accessibilityIdentifier("board-kind-\(k.rawValue)")
                }
            } else {
                ForEach(LeaderboardScope.allCases, id: \.self) { (s: LeaderboardScope) in
                    MBChoiceRow(title: s.title, selected: scope == s) {
                        scope = s
                        picking = nil
                    }
                    .accessibilityIdentifier("board-scope-\(s.rawValue)")
                }
            }
        }
    }

    private func selectorLabel(_ text: String) -> some View {
        HStack(spacing: MB.Space.xs) {
            Text(text).mbText(.name, color: MB.ink).lineLimit(1)
            MBIconView(.chevronUpChevronDown, size: 12, color: MB.inkSoft)
        }
        .padding(.horizontal, MB.Space.m)
        .frame(minHeight: MB.Space.touch)
        .background(Capsule().fill(MB.well))
        .contentShape(Capsule())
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
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if loaded, !youVisible, let y = board?.you { yourBar(y).transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
        .animation(MBMotion.fade, value: youVisible)
    }

    private var scopeSuffix: String {
        switch scope {
        case .global: return ""
        case .city: return " in your city"
        case .country: return " in your country"
        }
    }

    @ViewBuilder private var hero: some View {
        if loaded, let b = board {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(kind == .netWorth ? "Your place by net worth" : "Your place by trading result").mbText(.cardTitle)
                if let r = heroShown {
                    Text("#\(r)").mbText(.heroFigure, color: MB.brassHi).contentTransition(.numericText(value: Double(r)))
                } else {
                    Text("Not placed").mbText(.bigFigure, color: MB.inkSoft)
                }
                if !b.heroContext.isEmpty { Text(b.heroContext).mbText(.caption, color: MB.inkSoft) }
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
        Group {
            if showBefore, let r = replay {
                card(title: "Top players", lines: r.before)
            } else {
                card(title: "Top players", lines: b.top)
                if !b.around.isEmpty { card(title: "Around you", lines: b.around) }
            }
        }
        .transition(.opacity)
    }

    private func card(title: String, lines: [RankRowLine]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.cardTitle)
            VStack(spacing: 0) {
                ForEach(lines) { (l: RankRowLine) in row(l) }
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    @ViewBuilder private func row(_ l: RankRowLine) -> some View {
        let cell = rowBody(l)
            .matchedGeometryEffect(id: l.id, in: rowsNS, isSource: true)
        if l.isYou {
            cell.onScrollVisibilityChange(threshold: 0.6) { (visible: Bool) in youVisible = visible }
        } else {
            NavigationLink { PlayerProfileView(playerID: l.id, knownName: l.name) } label: { cell }
                .buttonStyle(MBPressStyle())
        }
    }

    private func rowBody(_ l: RankRowLine) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous)
        return HStack(spacing: MB.Space.m) {
            Text("\(l.rank)").mbText(.rowFigure, color: l.isYou ? MB.brassHi : MB.inkSoft)
                .contentTransition(.numericText(value: Double(l.rank)))
                .frame(width: 36, alignment: .leading)
            avatar(l.avatar, 36)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                HStack(alignment: .firstTextBaseline) {
                    Text(l.isYou ? "You" : l.name).mbText(.name, color: l.isYou ? MB.brassHi : MB.ink)
                    if let flair = flair(l) { FlairMark(reward: flair, size: 20, glows: false).alignmentGuide(.firstTextBaseline) { (d: ViewDimensions) -> CGFloat in d[VerticalAlignment.center] + 5 } }
                    Spacer(minLength: MB.Space.s)
                    if l.showsFigure {
                        Text(l.valueText).mbText(.rowFigure, color: kind == .tradingResult ? MB.change(l.value) : MB.ink)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                if l.showsFigure {
                    Capsule().fill(MB.well).frame(height: 3)
                        .overlay(alignment: .leading) {
                            GeometryReader { (g: GeometryProxy) in
                                Capsule().fill(l.isYou ? MB.brassHi : MB.inkFaint).frame(width: g.size.width * l.fraction)
                            }
                        }
                }
            }
        }
        .padding(.vertical, MB.Space.s)
        .padding(.horizontal, l.isYou ? MB.Space.s : 0)
        .background {
            if l.isYou { shape.fill(MB.selectedTop).overlay(shape.strokeBorder(MB.selectedEdge, lineWidth: MB.Stroke.hair)) }
        }
        .overlay {
            if l.isYou, sheenOn { sheen(shape) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(l.isYou ? "board-you" : "board-row-\(l.rank)")
    }

    private func sheen(_ shape: RoundedRectangle) -> some View {
        GeometryReader { (g: GeometryProxy) in
            LinearGradient(colors: [.clear, MB.sheen, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: g.size.width * 0.4)
                .offset(x: g.size.width * sheenPhase)
        }
        .clipShape(shape)
        .allowsHitTesting(false)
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
            if PlayerLookArt.backdrop(p.avatarLook) != nil {
                PlayerBackdropTile(name: p.displayName, colour: p.avatarColour, look: p.avatarLook, size: size)
            } else {
                PlayerAvatar(player: p, size: size)
            }
        case .name(let n, let isYou):
            PlayerAvatar(name: n, isYou: isYou, size: size)
        }
    }

    private func yourBar(_ y: RankRowLine) -> some View {
        HStack(spacing: MB.Space.m) {
            Text("\(y.rank)").mbText(.rowFigure, color: MB.brassHi)
            avatar(y.avatar, 32)
            Text("You").mbText(.name, color: MB.brassHi)
            Spacer(minLength: MB.Space.s)
            Text(y.valueText).mbText(.rowFigure, color: MB.ink)
        }
        .padding(.horizontal, MB.Space.l).padding(.vertical, MB.Space.m)
        .background { Capsule().fill(MB.ground).overlay(Capsule().fill(MB.chromeTop)).mbLift(.chrome) }
        .padding(.horizontal, MB.Space.page).padding(.bottom, MB.Space.s)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("board-your-row")
    }

    private func line(_ x: LeaderboardEntry, top: Double, cur: Currency, kind: LeaderboardKind, profiles: [String: PlayerProfile]) -> RankRowLine {
        let privacy: PrivacyLevel = x.isYou ? .everyone : BoardProfiles.privacy(playerID: x.id)
        let avatar: RankAvatar
        if !x.isYou, let p = profiles[x.id] { avatar = .directory(p) } else { avatar = .name(x.name, isYou: x.isYou) }
        return RankRowLine(id: x.id, rank: x.rank, name: x.name, value: x.value,
                           valueText: kind == .netWorth ? cur.short(x.value) : MarketFormat.money(x.value, cur),
                           fraction: max(0, min(1, x.value / top)), isYou: x.isYou, avatar: avatar,
                           showsFigure: ProfileVisibility.showsBoardFigure(privacy))
    }

    private func summarise(_ e: GameEngine, _ me: LeaderboardSubmission) -> RankBoardSummary {
        let cur: Currency = e.homeCurrency
        let view: LeaderboardView = Leaderboards.view(kind, me: me, others: others)
        let top: Double = max(1, view.top.map { (x: LeaderboardEntry) -> Double in x.value }.max() ?? 1)
        let k: LeaderboardKind = kind
        let lines: (LeaderboardEntry) -> RankRowLine = { (x: LeaderboardEntry) -> RankRowLine in
            line(x, top: top, cur: cur, kind: k, profiles: profiles)
        }
        let you: RankRowLine? = view.you.map(lines)
        var context: String = ""
        if let y = you { context = y.valueText + " \u{00B7} " + (view.count == 1 ? "1 player" : "\(view.count) players") + scopeSuffix }
        return RankBoardSummary(heroRank: view.you?.rank, heroContext: context, count: view.count,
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
        let me: LeaderboardSubmission = e.leaderboardSubmission(playerID: online.profile?.id ?? "me")
        let b: RankBoardSummary = summarise(e, me)
        board = b
        youVisible = false
        sheenOn = false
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
        if let rank, rank <= 3, !motion.reduceMotion {
            try? await Task.sleep(for: .milliseconds(50))
            sheenPhase = -0.4
            sheenOn = true
            withAnimation(MBMotion.timed(.easeOut, 0.6)) { sheenPhase = 1.0 }
            try? await Task.sleep(for: .milliseconds(650))
            sheenOn = false
        }
        replay = nil
    }

    private func load(_ e: GameEngine) async {
        let me: LeaderboardSubmission = e.leaderboardSubmission(playerID: online.profile?.id ?? "me")
        if UserDefaults.standard.integer(forKey: Self.publishedKey) != e.state.week {
            await Self.service.publish(me)
            UserDefaults.standard.set(e.state.week, forKey: Self.publishedKey)
        }
        let wanted: LeaderboardScope = scope
        let real: [LeaderboardSubmission] = await Self.service.submissions(scope: wanted).filter { (s: LeaderboardSubmission) -> Bool in s.playerID != me.playerID }
        guard wanted == scope else { return }
        others = real
        realCount = real.count
        profiles = Dictionary(OnlineDirectoryCache.players.map { (p: PlayerProfile) -> (String, PlayerProfile) in (p.id, p) }, uniquingKeysWith: { a, _ in a })
        loaded = true
        await refresh(e)
    }
}
