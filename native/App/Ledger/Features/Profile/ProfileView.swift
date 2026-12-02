import SwiftUI
import GameCore
import Events
import Finance
import Businesses
import Simulation

struct ProfileView: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var local = ProfileLocal.shared
    @ObservedObject private var season = SeasonModel.shared
    @State private var summary: ProfileSummary?
    @State private var showLadder = false
    @State private var renaming = false
    @State private var friends: [PlayerProfile]?
    @State private var privacy: PrivacyLevel = .everyone
    @State private var seal = 1.0
    private let session = StoreSession.shared
    private static let lastSeenKey = "ledger.profile.lastSeenLevel"

    var body: some View {
        Group {
            if let e = store.engine {
                MBScroll {
                    if let s = summary {
                        founder(s)
                        levelCard(s)
                        HStack(spacing: MB.Space.gutter) {
                            wardrobeCard
                            cabinetCard(s)
                        }
                        InviteAcceptCard()
                        trophiesCard(s)
                        friendsCard
                        groupsRow
                        accountCard
                        if online.isSignedIn, online.profile != nil { privacyCard }
                    }
                }
                .levelLadderPopup(isPresented: $showLadder, engine: e)
                .task(id: store.revision) { rebuild(e) }
                .onChange(of: local.avatar) { _, _ in rebuild(e) }
                .onChange(of: local.name) { _, _ in rebuild(e) }
                .onChange(of: season.pass.equipped) { _, _ in rebuild(e) }
                .onChange(of: session.state.cabinet.items.count) { _, _ in rebuild(e) }
            }
        }
        .mbScreen(title: "Profile", accent: PhoneApp.profile.mbAccent) { MBGoldPill(id: "profile") }
        .usernameChange(isPresented: $renaming)
        .task(id: online.isSignedIn) { await syncOnline(); await loadFriends() }
        .onChange(of: online.profile?.privacy) { _, new in if let new { privacy = new } }
    }

    private func rebuild(_ e: GameEngine) {
        let next: ProfileSummary = ProfileSummary.make(e, store: store, online: online, local: local, season: season, cabinet: session.state.cabinet)
        if summary != next { summary = next }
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
            MBFounderCard(summary: s.founder, stage: .live, backdrop: s.backdrop, badges: s.card.exclusiveBadges, badgeTexts: s.card.badgeTexts,
                          supporter: s.card.supporter, hallOfFame: s.card.hallOfFame, strip: s.strip, levelProgress: s.level.progress,
                          onName: { renaming = true })
                .mbStagger(0)
            if local.nameTaken {
                Text("Your username is taken by another player. Tap your name to choose a new one.").mbText(.caption, color: MB.loss)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func levelCard(_ s: ProfileSummary) -> some View {
        Button { MBHaptics.play(.tick); showLadder = true } label: {
            HStack(spacing: MB.Space.l) {
                MBRingGauge(value: s.level.progress, label: "Level progress", tone: .brass, size: .s64, centreText: "\(s.level.level)")
                    .scaleEffect(seal)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Level \(s.level.level)").mbText(.cardTitle, color: MB.ink)
                    Text(s.rank).mbText(.caption, color: MB.inkSoft)
                    Text(s.xpLine).mbText(.caption, color: MB.brass)
                }
                Spacer(minLength: 0)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity)
            .mbCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel("Level \(s.level.level), \(s.rank). Shows every level and what it unlocks.")
        .accessibilityIdentifier("profile-level")
        .mbStagger(1)
    }

    private var wardrobeCard: some View {
        NavigationLink { CustomiseView() } label: {
            VStack(spacing: MB.Space.s) {
                AvatarHead(look: local.avatar, size: 56)
                Text("Wardrobe").mbText(.cardTitle, color: MB.ink)
                Text("Outfit, hair, backdrop").mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity)
            .mbCard()
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("profile-customise")
        .mbStagger(2)
    }

    private func cabinetCard(_ s: ProfileSummary) -> some View {
        NavigationLink { CabinetView() } label: {
            VStack(spacing: MB.Space.s) {
                HStack(spacing: MB.Space.xs) {
                    ForEach(s.recent) { (item: ArtifactItem) in
                        RewardThumb(item: .piece(item), size: 36, opensPreview: false)
                    }
                }
                .frame(minHeight: 56)
                Text("Cabinet").mbText(.cardTitle, color: MB.ink)
                HStack(spacing: MB.Space.xs) {
                    Text("\(s.pieceCount) pieces").mbText(.caption, color: MB.inkSoft)
                    if s.newPieces > 0 {
                        MBNewDot()
                        Text("\(s.newPieces) new").mbText(.caption, color: MB.brassHi)
                    }
                }
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity)
            .mbCard()
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("profile-collection")
        .task { await session.load() }
        .mbStagger(2)
    }

    private func trophiesCard(_ s: ProfileSummary) -> some View {
        NavigationLink { TrophyShowcase() } label: {
            MBRow(title: "Trophies", subtitle: "\(s.trophyCount) of \(s.trophyTotal)", chevron: true,
                  leading: { MBIconView(.trophy, size: 24, color: MB.brass) }, trailing: { EmptyView() })
                .padding(MB.Space.l)
                .mbCard()
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("profile-trophies-all")
        .mbStagger(3)
    }

    private var friendsCard: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack {
                Text("Friends").mbText(.cardTitle, color: MB.ink)
                Spacer()
                if online.isSignedIn {
                    NavigationLink { FriendsScreen() } label: { Text("Add friend") }
                        .buttonStyle(MBQuietButtonStyle())
                        .accessibilityIdentifier("profile-add-friend")
                }
            }
            if let list = friends {
                if list.isEmpty {
                    if online.isSignedIn {
                        NavigationLink { FriendsScreen() } label: { Text("No friends yet.").mbText(.body, color: MB.inkSoft) }
                            .buttonStyle(MBPressStyle())
                    } else {
                        Text("Friends show here once you are online.").mbText(.caption, color: MB.inkSoft)
                    }
                } else {
                    ForEach(list.prefix(5)) { (p: PlayerProfile) in
                        NavigationLink { PlayerProfileView(playerID: p.id) } label: {
                            MBRow(title: p.displayName, subtitle: p.subline, chevron: true,
                                  leading: { MBPortrait(look: AvatarLook.generated(for: p.displayName), mood: nil, size: .s, label: p.displayName) },
                                  trailing: { EmptyView() })
                        }
                        .buttonStyle(MBPressStyle())
                    }
                }
            } else if online.isSignedIn {
                MBSkeletonCard(kind: .half)
                MBSkeletonCard(kind: .half)
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .mbStagger(4)
    }

    private var groupsRow: some View {
        NavigationLink { PlayerGroupsScreen() } label: {
            MBRow(title: "Player groups", subtitle: "Find a group or start your own", chevron: true,
                  leading: { MBIconView(.team, size: 24, color: MB.brass) }, trailing: { EmptyView() })
                .padding(MB.Space.l)
                .mbCard()
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("profile-player-groups")
        .mbStagger(5)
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

    private var privacyCard: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Who can see my profile").mbText(.cardTitle, color: MB.ink)
            MBSegmented(selection: Binding(get: { privacy }, set: { (level: PrivacyLevel) in setPrivacy(level) }),
                        items: PrivacyLevel.allCases, title: { (l: PrivacyLevel) -> String in l.title }, style: .tabs, label: "Who can see my profile")
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("profile-privacy")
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
        let name: String = local.name
        if name.isEmpty, let shown = online.profile?.displayName { local.setName(shown) }
        else if !name.isEmpty, online.profile?.displayName != name, ProfileRules.problem(with: name) == nil {
            if await online.claimUsername(name) == .taken { local.nameTaken = true }
        }
        await online.shareProgress(from: store.engine)
        LookSync.push(online)
    }

    private func loadFriends() async {
        guard online.isSignedIn else { friends = []; return }
        friends = (try? await online.service.friends().friends) ?? []
    }
}
