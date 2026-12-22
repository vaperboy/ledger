import SwiftUI
import GameCore
import Events
import Finance
import Businesses
import Simulation

enum ProfileTab: String, CaseIterable, Hashable {
    case profile = "Profile", stats = "Records"
}

struct ProfileView: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(Entitlements.self) private var ent
    @ObservedObject private var local = ProfileLocal.shared
    @ObservedObject private var season = SeasonModel.shared
    @State private var summary: ProfileSummary?
    @State private var showLadder = false
    @State private var showFriends = false
    @State private var renaming = false
    @State private var friends: [PlayerProfile]?
    @State private var privacy: PrivacyLevel = .everyone
    @State private var seal = 1.0
    @State private var choosingPrivacy = false
    @State private var tab: ProfileTab
    private let session = StoreSession.shared
    private static let lastSeenKey = "ledger.profile.lastSeenLevel"

    init(start: ProfileTab = .profile) {
        _tab = State(initialValue: start)
    }

    var body: some View {
        Group {
            if let e = store.engine {
                MBPager(items: ProfileTab.allCases, selection: $tab) { (t: ProfileTab) in
                    switch t {
                    case .profile: profilePage
                    case .stats: StatsPanel()
                    }
                }
                .levelLadderPopup(isPresented: $showLadder, engine: e)
                .task(id: store.revision) { rebuild(e) }
                .navigationDestination(isPresented: $showFriends) { FriendsScreen() }
                .onAppear { openRequestedFriends() }
                .onChange(of: store.appRequest) { _, _ in openRequestedFriends() }
                .onChange(of: local.avatar) { _, _ in rebuild(e) }
                .onChange(of: local.name) { _, _ in rebuild(e) }
                .onChange(of: season.pass.equipped) { _, _ in rebuild(e) }
                .onChange(of: session.state.cabinet.items.count) { _, _ in LookSync.push(online) }
            }
        }
        .mbScreen(title: "Profile", accent: PhoneApp.profile.mbAccent, pinned: {
            MBSegmented(selection: $tab, items: ProfileTab.allCases, title: { (t: ProfileTab) -> String in t.rawValue },
                        style: .tabs, label: "Profile sections", identifier: { (t: ProfileTab) -> String in "profile-tab-" + t.rawValue })
                .padding(.horizontal, MB.Space.page)
                .padding(.bottom, MB.Space.s)
        }, trailing: { MBGoldPill(id: "profile") })
        .usernameChange(isPresented: $renaming)
        .task(id: online.isSignedIn) { await syncOnline(); await loadFriends() }
        .onChange(of: online.profile?.privacy) { _, new in if let new { privacy = new } }
        .task { take() }
        .onChange(of: store.appRequest) { _, _ in take() }
    }

    private func take() {
        if store.takeStatsRequest() { tab = .stats }
    }

    private var profilePage: some View {
        MBScroll {
            if let s = summary {
                founder(s)
                InviteAcceptCard()
                MBRowStack {
                    levelRow(s)
                    ForEach(s.card.figures) { (f: PlayerCardFigure) in
                        MBRow(title: f.title, leading: { EmptyView() }, trailing: { Text(f.value).mbText(.rowFigure, color: MB.ink).monospacedDigit() })
                    }
                }
                .frame(maxWidth: .infinity)
                .mbCard()
                .mbStagger(1)
                ProfileCollectionRow(itemIDs: Self.collectionIDs(store.engine))
                    .mbStagger(2)
                ProfileShelfSection(trophyCount: s.trophyCount, trophyTotal: s.trophyTotal)
                    .mbStagger(2)
                MBRowStack {
                    wardrobeRow
                    friendsRow
                    groupsRow
                    if online.isSignedIn, online.profile != nil { privacyRow }
                }
                .frame(maxWidth: .infinity)
                .mbCard()
                .mbStagger(3)
                accountCard
            }
        }
    }

    static func collectionIDs(_ e: GameEngine?) -> [String] {
        guard let e else { return [] }
        var seen: Set<String> = []
        return e.luxuryPieces.sorted { (a: Luxury.Piece, b: Luxury.Piece) -> Bool in a.value > b.value }
            .map { (p: Luxury.Piece) -> String in p.item.id }
            .filter { (id: String) -> Bool in seen.insert(id).inserted }
            .prefix(ProfileLookCode.collectionSlots).map { $0 }
    }

    private func rebuild(_ e: GameEngine) {
        let next: ProfileSummary = ProfileSummary.make(e, store: store, online: online, local: local, season: season)
        if summary != next { summary = next }
        if local.trophyCount != next.trophyCount { local.trophyCount = next.trophyCount; LookSync.push(online) }
        let owned: [String] = Self.collectionIDs(e)
        if local.collectionIDs != owned { local.collectionIDs = owned; LookSync.push(online) }
        celebrateLevel(next.level.level)
    }

    private func celebrateLevel(_ level: Int) {
        let seen: Int = UserDefaults.standard.integer(forKey: Self.lastSeenKey)
        guard level > seen else { return }
        UserDefaults.standard.set(level, forKey: Self.lastSeenKey)
        guard seen > 0 else { return }
        seal = 1.3
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 600_000_000)
            withAnimation(MBMotion.reward) { seal = 1 }
            MBHaptics.play(.rewardRise)
            MBSound.play(.reward)
        }
    }

    private func founder(_ s: ProfileSummary) -> some View {
        VStack(spacing: MB.Space.s) {
            PlayerBanner(summary: s.founder, rankPosition: BoardRankMemory.lastRank(.netWorth), backdrop: s.backdrop,
                         flair: LookKit.item(SeasonModel.shared.pass.equipped[SeasonReward.Kind.richListFlair.rawValue] ?? ""), badges: s.card.exclusiveBadges, badgeTexts: s.card.badgeTexts,
                         supporter: s.card.supporter, foundersEdition: ent.showsFounderSeal, hallOfFame: s.card.hallOfFame, levelProgress: s.level.progress,
                         onName: { renaming = true })
                .mbStagger(0)
            if local.nameTaken {
                Text("Your username is taken by another player. Tap your name to choose a new one.").mbText(.caption, color: MB.loss)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func levelRow(_ s: ProfileSummary) -> some View {
        Button { MBHaptics.play(.tick); showLadder = true } label: {
            MBRow(title: "Level \(s.level.level)", subtitle: s.rank, chevron: true) {
                MBRingGauge(value: s.level.progress, label: "Level progress", tone: .brass, size: .s28, centre: nil)
                    .scaleEffect(seal)
            } trailing: {
                Text(s.xpLine).mbText(.caption, color: MB.brass)
            }
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityLabel("Level \(s.level.level), \(s.rank). Shows every level and what it unlocks.")
        .accessibilityIdentifier("profile-level")
    }

    private var wardrobeRow: some View {
        Button { MBHaptics.play(.tick); store.push(.customise) } label: {
            MBRow(title: "Wardrobe", subtitle: "Look, businesses, sounds", chevron: true) {
                AvatarHead(look: local.avatar, size: 36)
            } trailing: { EmptyView() }
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("profile-customise")
    }

    private func openRequestedFriends() {
        guard online.isSignedIn, store.takeFriendsRequest() else { return }
        showFriends = true
    }

    @ViewBuilder private var friendsRow: some View {
        if online.isSignedIn {
            NavigationLink { FriendsScreen() } label: {
                MBRow(title: "Friends", subtitle: friends?.isEmpty == true ? "Add your first friend" : nil, chevron: true,
                      leading: { MBIconView(.personPlus, size: 24, color: MB.brass) },
                      trailing: {
                          if let list = friends, !list.isEmpty { MBCountText(value: Double(list.count)).mbText(.rowFigure, color: MB.ink) }
                      })
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("profile-add-friend")
        } else {
            MBRow(title: "Friends", subtitle: "Shown once you are online", leading: { MBIconView(.personPlus, size: 24, color: MB.inkFaint) })
        }
    }

    private var groupsRow: some View {
        NavigationLink { PlayerGroupsScreen() } label: {
            MBRow(title: "Player groups", subtitle: "Find a group or start your own", chevron: true,
                  leading: { MBIconView(.team, size: 24, color: MB.brass) }, trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("profile-player-groups")
    }

    @ViewBuilder private var accountCard: some View {
        if online.canLink || !online.isSignedIn {
            VStack(spacing: MB.Space.s) {
                Text(guestNote).mbText(.body, color: MB.inkSoft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                if online.canLink { SignInButtons() }
                if let problem = online.problem { Text(problem).mbText(.caption, color: MB.loss).multilineTextAlignment(.center) }
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity)
            .mbCard()
        }
    }

    private var guestNote: String {
        if online.offline { return "Offline. Your game stays on this device and the online world returns by itself." }
        if online.service.createsAccountsItself { return online.pausedByPlayer ? "You are offline by choice. Go online from Settings." : "Setting up your online profile." }
        return "Link an account to get a friend code and use the online world. Your game stays on this device."
    }

    private var privacyRow: some View {
        Button { MBHaptics.play(.tick); choosingPrivacy = true } label: {
            MBRow(title: "Who can see my profile", chevron: true, leading: { MBIconView(.eye, size: 24, color: MB.brass) }, trailing: {
                Text(privacy.title).mbText(.rowFigure, color: MB.ink)
            })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("profile-privacy")
        .mbSheet(isPresented: $choosingPrivacy, title: "Who can see my profile", detent: .fit) {
            MBSegmented(selection: Binding(get: { privacy }, set: { (level: PrivacyLevel) in setPrivacy(level); choosingPrivacy = false }),
                        items: PrivacyLevel.allCases, title: { (l: PrivacyLevel) -> String in l.title }, style: .tabs, label: "Who can see my profile")
        }
    }

    private func setPrivacy(_ level: PrivacyLevel) {
        let before: PrivacyLevel = privacy
        privacy = level
        Task {
            if await online.update(ProfileUpdate(privacy: level)) == nil {
                store.show("Profile is now \(level.title).", tone: "good")
            } else {
                privacy = before
            }
        }
    }

    private func syncOnline() async {
        guard online.isSignedIn else { return }
        await online.refreshProfile()
        if let p = online.profile?.privacy { privacy = p }
        let name: String = local.shown(store.engine?.state.player.name ?? "")
        if ProfileRules.isOwnName(name, profile: online.profile) {
            local.nameTaken = false
        } else if ProfileRules.problem(with: name) == nil {
            let result: UsernameResult? = await online.claimUsername(name)
            local.nameTaken = ProfileRules.showsTaken(result, name: name, profile: online.profile, chosen: !local.name.isEmpty,
                                                  checked: online.profile != nil && !online.pausedByPlayer && OnlineLink.shared.quality == .online)
        }
        await online.shareProgress(from: store.engine)
        LookSync.push(online)
    }

    private func loadFriends() async {
        guard online.isSignedIn else { friends = []; return }
        friends = (try? await online.service.friends().friends) ?? []
    }
}
