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
        .peoplePage(title: "Profile", header: { ProfileHeader(tab: $tab) }, ground: { ProfileGround(split: tab == .profile) })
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
                VStack(spacing: 0) {
                    header(s).profileRise(0)
                    deep(s).profileRise(1)
                }
                .padding(.horizontal, -MB.Space.page)
            }
        }
    }

    private func deep(_ s: ProfileSummary) -> some View {
        VStack(spacing: MB.Space.l) {
            if local.nameTaken {
                Text("Your username is taken by another player. Tap your name to choose a new one.").mbText(.caption, color: MB.loss)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            ProfileLevelButton(summary: s, seal: seal, onOpen: { showLadder = true })
            ProfileBento(summary: s, friends: friends)
            InviteAcceptCard()
            ProfileShelfSection(trophyCount: s.trophyCount, trophyTotal: s.trophyTotal)
            ProfileCollectionRow(itemIDs: Self.collectionIDs(store.engine))
            ProfileSettingsCard(privacy: $privacy, plan: ent.planName)
            ProfileAccountCard()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.bottom, MB.Space.page)
        .background(MBAppLook.profileDeep.ground)
        .mbPhoneStyle(.profileDeep)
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

    private func header(_ s: ProfileSummary) -> some View {
        var founder: MBFounderCard.Summary = s.founder
        founder.netWorth = nil
        return PlayerBanner(summary: founder, rankPosition: BoardRankMemory.lastRank(.netWorth), backdrop: s.backdrop,
                            flair: LookKit.item(SeasonModel.shared.pass.equipped[SeasonReward.Kind.richListFlair.rawValue] ?? ""), badges: s.card.exclusiveBadges, badgeTexts: s.card.badgeTexts,
                            supporter: s.card.supporter, foundersEdition: ent.showsFounderSeal, hallOfFame: s.card.hallOfFame,
                            onName: { renaming = true }, open: true)
    }

    private func openRequestedFriends() {
        guard online.isSignedIn, store.takeFriendsRequest() else { return }
        showFriends = true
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

private struct ProfileGround: View {
    let split: Bool

    var body: some View {
        if split {
            VStack(spacing: 0) {
                MBAppLook.profile.ground
                MBAppLook.profileDeep.ground
            }
            .ignoresSafeArea()
        } else {
            MBGround()
        }
    }
}
