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
    @Environment(\.mbTabActive) private var tabActive
    @Environment(OnlineSession.self) private var online
    @Environment(Entitlements.self) private var ent
    @ObservedObject private var local = ProfileLocal.shared
    @ObservedObject private var season = SeasonModel.shared
    @State private var summary: ProfileSummary?
    @State private var showLadder = false
    @State private var showFriends = false
    @State private var showCard = false
    @State private var renaming = false
    @State private var friends: [PlayerProfile]?
    @State private var privacy: PrivacyLevel = .everyone
    @State private var seal = 1.0
    @DayKept("profile") private var tab: ProfileTab = .profile
    private let session = StoreSession.shared
    private static let lastSeenKey = "ledger.profile.lastSeenLevel"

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
                .task(id: tabActive ? store.revision : -1) { if tabActive { rebuild(e) } }
                .navigationDestination(isPresented: $showFriends) { FriendsScreen() }
                .navigationDestination(isPresented: $showCard) { YourCardView() }
                .onAppear { openRequestedFriends() }
                .onChange(of: store.appRequest) { _, _ in openRequestedFriends() }
                .onChange(of: local.avatar) { _, _ in rebuild(e) }
                .onChange(of: local.name) { _, _ in rebuild(e) }
                .onChange(of: season.pass.equipped) { _, _ in rebuild(e) }
                .onChange(of: session.state.cabinet.items.count) { _, _ in LookSync.push(online) }
            }
        }
        .peoplePage(title: "Profile", header: { ProfileHeader(tab: $tab, card: summary?.card) },
                    ground: { ProfileGround(worn: summary?.card.worn ?? [:], showsBackdrop: tab == .profile) })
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
                front(s).profileRise(0).padding(.horizontal, -MB.Space.page)
            }
        }
    }

    private func front(_ s: ProfileSummary) -> some View {
        var card: PlayerCardData = s.card
        card.funder = FunderShared.shared.mine?.tier?.rawValue ?? ""
        return ProfileFront(data: card, line: ProfileWords.line(level: s.level.level, title: s.rank, country: ""), onName: { renaming = true },
                     founder: ent.showsFounderSeal, rankPosition: BoardRankMemory.lastRank(.netWorth), companies: s.companies,
                     openCompany: { (id: Int) in store.openCompany(id) },
                     buttons: { buttons }, rest: { rest(s) })
    }

    private var buttons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.s) { lookButton; cardButton }
            VStack(spacing: MB.Space.s) { lookButton; cardButton }
        }
        .frame(maxWidth: .infinity)
    }

    private var lookButton: some View {
        Button { store.push(.customise) } label: { Text("Change your look").frame(maxWidth: .infinity) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("profile-customise")
    }

    private var cardButton: some View {
        Button { showCard = true } label: { Text("Your card").frame(maxWidth: .infinity) }
            .buttonStyle(MBSecondaryButtonStyle(size: .large))
            .accessibilityIdentifier("profile-card")
    }

    @ViewBuilder private func rest(_ s: ProfileSummary) -> some View {
        if local.nameTaken {
            Text("Your username is taken by another player. Tap your name to choose a new one.").mbText(.caption, color: MB.loss)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        ProfileLevelButton(summary: s, seal: seal, onOpen: { showLadder = true })
        if let e = store.engine, !s.companies.isEmpty { GroupNameRow(name: e.groupName) }
        ProfileLinks(summary: s, friends: friends)
        InviteAcceptCard()
        ProfileShelfSection(trophyCount: s.trophyCount, trophyTotal: s.trophyTotal)
        FunderProfileSection()
        ProfileCollectionRow(itemIDs: Self.collectionIDs(store.engine))
        ProfileSettingsCard(privacy: $privacy, plan: ent.planName)
        ProfileAccountCard()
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
