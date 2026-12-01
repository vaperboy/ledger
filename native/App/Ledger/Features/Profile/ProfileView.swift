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
    @State private var showLadder = false
    @State private var renaming = false
    @State private var friends: [PlayerProfile] = []
    @State private var pending: PendingAction?
    @State private var detail: ArtifactItem?
    private let session = StoreSession.shared

    var body: some View {
        Group {
            if let e = store.engine {
                PhonePageScroll(spacing: Theme.Space.xl) {
                    identity(e)
                    codeSection
                    InviteAcceptCard()
                    trophies(e)
                    collection
                    friendsSection
                    playerGroupsSection
                    if online.isSignedIn, let p = online.profile { privacySection(p) }
                }
                .levelLadderPopup(isPresented: $showLadder, engine: e)
            }
        }
        .appScreen(title: "Profile", subtitle: "")
        .mbConfirm($pending)
        .usernameChange(isPresented: $renaming)
        .task(id: online.isSignedIn) { await syncOnline(); await loadFriends() }
    }

    private func identity(_ e: GameEngine) -> some View {
        let info: PlayerLevel.Info = e.playerLevel
        let rank: String = e.careerStatus.rank.title
        let accent: Color = Theme.gold
        return VStack(spacing: Theme.Space.s) {
            PlayerCard(data: PlayerCardData.mine(e, store: store, badges: ProfileBadge.ids(isAdmin: online.isAdmin, isBeta: online.isBetaTester)), onRename: { renaming = true })
            if local.nameTaken {
                Text("Your username is taken by another player. Tap your name to choose a new one.").textStyle(.caption, tint: Theme.loss)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            NavigationLink { CustomiseView() } label: { Text("Customise").frame(maxWidth: .infinity) }
                .buttonStyle(PrimaryButtonStyle(fullWidth: true))
                .accessibilityIdentifier("profile-customise")
            Button { MBHaptics.play(.tick); showLadder = true } label: {
                VStack(spacing: Theme.Space.xs) {
                    // the card above already names the level and rank; this line says where the bar leads
                    Text(info.xpForNext > 0 ? "\(max(0, info.xpForNext - info.xpIntoLevel)) XP to level \(info.level + 1) \u{203A}" : "Every level \u{203A}")
                        .textStyle(.caption, tint: Theme.inkSoft)
                    ProgressLine(fraction: info.progress, tint: accent, height: 3).frame(maxWidth: 160)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Level \(info.level), \(rank). Shows every level and what it unlocks.")
            .accessibilityIdentifier("profile-level")
        }
        .frame(maxWidth: .infinity)
    }

    private func trophies(_ e: GameEngine) -> some View {
        let got: [Trophies.Entry] = TrophyList.unlocked(e)
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack {
                Text("Trophies").capsLabel(Theme.inkFaint)
                Spacer()
                NavigationLink { TrophyShowcase() } label: { Text("See all").textStyle(.body, tint: Theme.accent).frame(minHeight: 44) }
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("profile-trophies-all")
            }
            if got.isEmpty {
                Text("Firsts and milestones show up here: the first customer, the first employee, the first million.")
                    .textStyle(.caption).fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: Theme.Space.s) {
                        ForEach(got.prefix(12)) { (t: Trophies.Entry) in
                            VStack(spacing: Theme.Space.xs) {
                                ThumbnailView(kind: .trophy, key: ArtLibrary.trophyKey(id: t.id, group: t.group), size: 48, shape: .round, glyph: Glyph.achievements, tint: Theme.gold)
                                Text(t.name).textStyle(.caption, tint: Theme.ink).lineLimit(2).multilineTextAlignment(.center)
                            }
                            .frame(width: 84)
                            .padding(.vertical, Theme.Space.s)
                            .glassSurface()
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    /// The home of artifacts and cards: a preview of what you own, the full cabinet (collections, sales) behind "See all".
    private var collection: some View {
        let items: [ArtifactItem] = session.state.cabinet.sorted
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack {
                Text("Collection").capsLabel(Theme.inkFaint)
                Spacer()
                NavigationLink { CabinetView() } label: { Text("See all").textStyle(.body, tint: Theme.accent).frame(minHeight: 44) }
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("profile-collection")
            }
            if items.isEmpty {
                Text("Artifacts and cards come from boxes, the Season Pass, levelling and auctions.")
                    .textStyle(.caption).fixedSize(horizontal: false, vertical: true)
            } else {
                PieceGrid(items: Array(items.prefix(6)), idPrefix: "profile-piece-") { (item: ArtifactItem) in detail = item }
                if items.count > 6 {
                    Text("\(items.count - 6) more in See all").textStyle(.caption)
                }
            }
        }
        .task { await session.load() }
        .mbSheet(item: $detail, title: { _ in "" }, detent: .fit) { (item: ArtifactItem) in ArtifactDetailCard(item: item, onDone: { detail = nil }) }
    }

    private var playerGroupsSection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text("Player groups").capsLabel(Theme.inkFaint)
            NavigationLink { PlayerGroupsScreen() } label: {
                CardRow(glyph: Glyph.people, title: "Player groups", subtitle: "Find a group, start your own, see the ones you belong to")
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("profile-player-groups")
        }
    }

    private var friendsSection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack {
                Text("Friends").capsLabel(Theme.inkFaint)
                Spacer()
                if online.isSignedIn {
                    NavigationLink { FriendsScreen() } label: {
                        Text("Add friend").textStyle(.body, tint: Theme.accent, weight: .medium).frame(minHeight: 44)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("profile-add-friend")
                }
            }
            if friends.isEmpty {
                Text(online.isSignedIn ? "No friends yet. Add one." : "Friends show here once you are online.").textStyle(.caption)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(friends.prefix(5).enumerated()), id: \.element.id) { (i: Int, p: PlayerProfile) in
                        if i > 0 { Hairline() }
                        NavigationLink { PlayerProfileView(playerID: p.id) } label: {
                            PlayerRow(player: p) { LedgerGlyph(glyph: Glyph.chevron, size: Theme.Icon.small, tint: Theme.inkFaint) }
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            }
        }
    }

    @ViewBuilder private var codeSection: some View {
        VStack(spacing: Theme.Space.xs) {
            if online.isSignedIn {
                if online.offline { Text("Offline. It reconnects by itself.").textStyle(.caption).accessibilityIdentifier("online-offline") }
            } else {
                Text(guestNote).textStyle(.caption).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            if online.canLink {
                if online.isSignedIn {
                    Text("Sign in to save your profile and game to your account and get them back on a new phone.").textStyle(.caption)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                SignInButtons()
            }
            if let problem = online.problem, online.canLink || !online.isSignedIn {
                Text(problem).textStyle(.caption, tint: Theme.loss).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var guestNote: String {
        if online.offline { return "Offline. Your game stays on this device and the online world returns by itself." }
        if online.service.createsAccountsItself { return online.pausedByPlayer ? "You are offline by choice. Go online from Settings." : "Setting up your online profile." }
        return "Link an account to get a friend code and use the online world. Your game stays on this device."
    }

    private func privacySection(_ p: PlayerProfile) -> some View {
        HStack {
            Text("Who can see my profile").textStyle(.headline)
            Spacer()
            Menu {
                ForEach(PrivacyLevel.allCases, id: \.self) { (level: PrivacyLevel) in
                    Button(level.title) { Task { _ = await online.update(ProfileUpdate(privacy: level)) } }
                }
            } label: { Text(p.privacy.title).textStyle(.body, tint: Theme.accent) }
        }
        .frame(minHeight: 48)
        .accessibilityIdentifier("profile-privacy")
    }

    private func syncOnline() async {
        guard online.isSignedIn else { return }
        await online.refreshProfile()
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
