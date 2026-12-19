import SwiftUI
import GameCore
import Events
import Businesses
import Simulation

struct PlayerNewsContext: Equatable {
    var viewerTrades: Set<String>
    var country: String
}

struct PlayerNewsLine: Equatable, Identifiable {
    var id: String
    var kicker: String
    var country: String
    var age: String
    var text: String
    var playerID: String
    var isFriend: Bool
}

struct PlayerNewsSection: View {
    @Environment(OnlineSession.self) private var online
    @Environment(GameStore.self) private var store
    @State private var requests = 0
    private let session = StoreSession.shared
    @ObservedObject private var feed: NewsFeedStore = NewsFeedStore.shared
    @State private var events: [PlayerEvent] = []
    @State private var context = PlayerNewsContext(viewerTrades: [], country: "")
    @State private var shown: [PlayerNewsLine] = []
    @State private var filter: PlayerNewsFilter = .everyone
    @State private var loaded = false
    @State private var lastSync: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            Text("Source: public events from other players. Nothing here comes from a player who keeps their profile private.")
                .mbText(.caption).fixedSize(horizontal: false, vertical: true)
            worthALook
            filterBar
            content
            if filter == .everyone || filter == .friends { friendActivity }
            footer
        }
        .task(id: online.isSignedIn) { await load() }
        .onChange(of: filter) { _, _ in rebuild(animated: false) }
        .accessibilityIdentifier("news-players")
    }

    @ViewBuilder private var content: some View {
        if !loaded {
            ForEach(0..<3, id: \.self) { (_: Int) in MBSkeletonCard(kind: .wide) }
        } else if shown.isEmpty && online.offline && events.isEmpty {
            MBEmptyState.error(title: "Player news could not load.", retry: { Task { await load() } })
        } else if shown.isEmpty {
            MBEmptyState.nothingYet(title: emptyText, action: nil)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { (i: Int, line: PlayerNewsLine) in
                    if i > 0 { MBHairline() }
                    row(line)
                }
            }
            .mbCard(lift: .flat)
        }
    }

    private var emptyText: String {
        switch filter {
        case .everyone: return "No player news yet."
        case .friends: return "Nothing from your friends yet."
        case .myTrade: return "Nothing from your trade yet."
        case .myCountry: return "Nothing from your country yet."
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.s) {
                ForEach(PlayerNewsFilter.allCases, id: \.self) { (f: PlayerNewsFilter) in
                    MBChip(title: f.title, isSelected: filter == f) { filter = f }
                        .accessibilityIdentifier("news-filter-\(f.rawValue)")
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder private func row(_ line: PlayerNewsLine) -> some View {
        if line.isFriend {
            NavigationLink { PlayerProfileView(playerID: line.playerID) } label: { rowBody(line) }
                .buttonStyle(MBPressStyle())
        } else {
            rowBody(line)
        }
    }

    private func rowBody(_ line: PlayerNewsLine) -> some View {
        HStack(spacing: MB.Space.m) {
            MBIconView(.newspaper, size: 18, color: MBAccent.news.color)
                .frame(width: 36, height: 36)
                .mbWell(radius: 18)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(line.text).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Text(line.kicker + " \u{00B7} " + line.country + " \u{00B7} " + line.age).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: MB.Space.s)
            if line.isFriend { MBIconView(.chevron, size: 14, color: MB.inkFaint) }
        }
        .padding(.vertical, MB.Space.m)
        .padding(.horizontal, MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func kicker(_ k: PlayerEventKind) -> String {
        switch k {
        case .branchMilestone: return "Growth"
        case .wentViral: return "Startup"
        case .supplierMilestone: return "Supply"
        case .acquisition: return "Deal"
        case .newAssociation: return "Player group"
        }
    }

    private func age(_ day: Int) -> String {
        let today: Int = Int(Date().timeIntervalSince1970 / 86_400)
        let d: Int = max(0, today - day)
        return d == 0 ? "Today" : d == 1 ? "Yesterday" : "\(d) days ago"
    }

    @ViewBuilder private var worthALook: some View {
        let lines: [String] = alerts
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(lines, id: \.self) { (l: String) in
                    MBRow(title: l) { bellWell }
                }
                if requests > 0 {
                    Button { store.openProfile() } label: {
                        MBRow(title: "Open your profile to answer", chevron: true) { bellWell }
                    }
                    .buttonStyle(MBQuietButtonStyle())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: .flat)
        }
    }

    private var bellWell: some View {
        MBIconView(.bell, size: MB.Icon.m, color: MB.brass)
            .frame(width: 36, height: 36)
            .mbWell(radius: 18)
    }

    private var alerts: [String] {
        var out: [String] = []
        if requests > 0 { out.append(requests == 1 ? "1 friend request is waiting." : "\(requests) friend requests are waiting.") }
        if let snap = session.auctions {
            for a in snap.auctions where a.isLive(at: snap.now) && a.secondsLeft(at: snap.now) < 86_400 && (a.seller == GoldVault.meID || a.leader == GoldVault.meID) {
                let name: String = ArtifactCatalog.def(a.item.defID)?.name ?? "A piece"
                out.append(a.seller == GoldVault.meID ? "Your auction for \(name) ends within a day." : "You lead the auction for \(name), ending within a day.")
            }
        }
        return Array(out.prefix(3))
    }

    @ViewBuilder private var friendActivity: some View {
        let items: [FriendActivityItem] = Array(online.friendActivity.activity.prefix(8))
        if !items.isEmpty {
            LazyVStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { (i: Int, a: FriendActivityItem) in
                    if i > 0 { MBHairline() }
                    NavigationLink { PlayerProfileView(playerID: a.playerID, knownName: a.playerName) } label: {
                        HStack(spacing: MB.Space.m) {
                            MBIconView(.person, size: 18, color: MBAccent.news.color)
                                .frame(width: 36, height: 36)
                                .mbWell(radius: 18)
                            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                                Text(a.sentence).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                                Text("Friends").mbText(.caption, color: MB.inkSoft)
                            }
                            Spacer(minLength: MB.Space.s)
                            MBIconView(.chevron, size: 14, color: MB.inkFaint)
                        }
                        .padding(.vertical, MB.Space.m)
                        .padding(.horizontal, MB.Space.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .accessibilityElement(children: .combine)
                    }
                    .buttonStyle(MBRowButtonStyle())
                }
            }
            .mbCard(lift: .flat)
        }
    }

    private var footer: some View {
        var text: String = "Only public events, and friends' events as their privacy allows."
        if let p = online.pulse { text = "\(p.online) of \(p.players) players are online now. " + text }
        if !OnlineConfig.useServer { text += " This build uses a stand-in server, so other players are samples." }
        return Text(text).mbText(.caption).fixedSize(horizontal: false, vertical: true)
    }

    private func rebuild(animated: Bool) {
        let next: [PlayerNewsLine] = events.compactMap { (e: PlayerEvent) -> PlayerNewsLine? in
            let friend: Bool = feed.service.isFriend(e.playerID)
            guard PlayerNewsRules.matches(e, filter: filter, viewerIsFriend: friend, viewerTrades: context.viewerTrades, viewerCountry: context.country),
                  let text = PlayerNewsRules.sentence(e, namesVisible: friend) else { return nil }
            return PlayerNewsLine(id: e.id, kicker: kicker(e.kind), country: OnlineCountry.name(e.countryCode), age: age(e.day), text: text,
                                  playerID: e.playerID, isFriend: friend)
        }
        if animated { withAnimation(MBMotion.enter) { shown = next } } else { shown = next }
    }

    private func load() async {
        if let e = store.engine {
            context = PlayerNewsContext(viewerTrades: Set(e.state.companies.filter { $0.status == .open }.map { e.tradeName($0) }),
                                        country: e.state.homeCountryCode)
        }
        events = await feed.service.events(now: Date())
        rebuild(animated: loaded)
        loaded = true
        if online.isSignedIn {
            requests = (try? await online.service.friends().incoming.count) ?? 0
        } else { requests = 0 }
        if lastSync.map({ Date().timeIntervalSince($0) > 60 }) ?? true {
            lastSync = Date()
            if online.isSignedIn { await online.syncWorld(store: store) }
            await session.refreshAuctions()
        }
    }
}
