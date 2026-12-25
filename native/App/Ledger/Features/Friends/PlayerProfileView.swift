import SwiftUI
import Countries
import GameCore
import Businesses
import Simulation

struct PlayerProfileView: View {
    var playerID: String
    var preset: PlayerProfile?
    var knownName: String? = nil
    @Environment(OnlineSession.self) private var online
    @Environment(GameStore.self) private var store
    @State private var profile: PlayerProfile?
    @State private var failure: String?
    @State private var loading = false
    @State private var attempt = UUID()
    @State private var busy = false
    @State private var pending: PendingAction?
    @State private var reporting: ReportTarget?
    @State private var reportSent = false
    @State private var showAbout = false
    @State private var challenging = false
    @State private var gifting = false
    @State private var inviting = false
    static var visitRoute: ((PlayerProfile) -> AnyView)?
    @State private var tester: TesterRewardModel?
    @State private var extras: ProfileExtras?
    @State private var targets: OfferTargets?
    @State private var offering: OfferRequest?
    @State private var showCompanies = false

    init(playerID: String, preset: PlayerProfile? = nil, knownName: String? = nil) {
        self.playerID = playerID
        self.preset = preset
        self.knownName = knownName
        _profile = State(initialValue: preset)
    }

    private var shownProfile: PlayerProfile? { profile ?? fallback }
    private var title: String { shownProfile?.displayName ?? "Player" }

    var body: some View {
        let data: PlayerCardData? = shownProfile.map { (p: PlayerProfile) -> PlayerCardData in PlayerCardData(profile: p) }
        MBScroll {
            if let p = shownProfile, let data {
                front(p, data: data).padding(.horizontal, -MB.Space.page)
            } else if failure != nil {
                loadStatus
            } else {
                MBSkeletonCard(kind: .hero)
            }
        }
        .peoplePage(title: title, header: { PlayerProfileHeader(title: title, data: data) },
                    ground: { ProfileGround(worn: data?.worn ?? [:], showsBackdrop: true) })
        .mbPhoneStyle(.profile)
        .task(id: playerID) {
            await FriendPlayModel.shared.refreshChallenges(service: online.service)
            await load()
            await prepareReward()
        }
        .mbConfirm($pending)
        .mbSheet(isPresented: $showAbout, title: "Adding a friend", detent: .card) {
            Text("If you add \(profile?.displayName ?? fallback?.displayName ?? "this player"), they get a request. Friends see the companies you run (as your privacy setting allows) and can be invited into a joint venture. You can remove them any time.")
                .mbText(.body, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
        }
        .mbSheet(isPresented: $challenging, title: "Challenge for a week", detent: .page) {
            ChallengePickSheet { (goal: ChallengeGoal) in challenge(goal) }
        }
        .mbSheet(isPresented: $gifting, title: "Send a gift", detent: .page) {
            if let friend = shownProfile { GiftPickSheet(friend: friend) { gifting = false } }
        }
        .mbSheet(isPresented: $inviting, title: "Invite a friend", detent: .page) { FriendInviteSheet(service: online.service) }
        .mbSheet(item: $reporting, title: { _ in "Report player" }, detent: .page) { (t: ReportTarget) in
            ReportSheet(target: t, onSend: send)
        }
        .mbSheet(item: $offering, title: { _ in "Make an offer" }, detent: .page) { (r: OfferRequest) in
            if let targets { MakeOfferSheet(seller: playerID, targets: targets, preselected: r.preselected, onSent: { offering = nil }).environment(store).environment(online) }
        }
        .navigationDestination(isPresented: $showCompanies) {
            if let shownProfile { FriendCompaniesView(player: shownProfile, looks: extras?.looks ?? []) }
        }
    }

    private func send(_ target: ReportTarget, _ reason: ReportReason, _ note: String) {
        let service: any OnlineService = online.service
        let id: String = target.id
        let spec = WriteSpec(op: "report_player", args: ["p_target": .string(id), "p_reason": .string(reason.rawValue)], label: "Report",
                             scope: "report:\(id)", overlay: nil, expect: nil,
                             call: { () async throws -> JSONValue in
                                 try await service.report(id, reason: reason, note: note)
                                 return .null
                             })
        Task {
            switch await OnlineActions.shared.perform(spec) {
            case .done:
                store.tell("", "Report sent. Thank you.", tone: "good")
                reportSent = true
            case .rolledBack, .pending:
                store.show("The report was not sent. Try again.", tone: "warn")
            }
        }
    }

    private var fallback: PlayerProfile? {
        if let known = OnlineDirectoryCache.players.first(where: { (q: PlayerProfile) -> Bool in q.id == playerID }) { return known }
        guard let name = knownName, !name.isEmpty else { return nil }
        return PlayerProfile(id: playerID, code: "", displayName: name, avatarColour: AvatarCatalog.colour(for: name), countryCode: "", level: nil, badges: [],
                             privacy: .everyone, companyCount: nil, companies: nil, gameWeek: nil, tradesCompleted: nil, relation: .none)
    }

    @ViewBuilder private var loadStatus: some View {
        if let failure {
            MBEmptyState.error(title: failure, retry: { Task { await load() } })
                .accessibilityIdentifier("profile-retry")
        } else if loading {
            VStack(spacing: MB.Space.s) {
                Text("Loading the rest of the profile").mbText(.caption, color: MB.inkSoft)
                MBSkeletonCard(kind: .strip)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func front(_ p: PlayerProfile, data: PlayerCardData) -> some View {
        let hidden: Bool = data.privateNote != nil
        let country: String = (try? CountryBook.bundled())?.countries.first { (c: Country) -> Bool in c.code == p.countryCode }?.name ?? ""
        let line: String = ProfileWords.line(level: hidden ? nil : p.level, title: data.title, country: country)
        return ProfileFront(data: withNetWorth(data), line: line, companies: tiles(p, data: data), openCompany: { (id: Int) in openCompany(id) },
                            buttons: { actions(p) }, rest: { rest(p, data: data) })
    }

    private func withNetWorth(_ data: PlayerCardData) -> PlayerCardData {
        guard data.privateNote == nil, let worth = extras?.netWorth else { return data }
        var shown: PlayerCardData = data
        let kept: [PlayerCardFigure] = data.figures.filter { (f: PlayerCardFigure) -> Bool in f.title == "Level" || f.title == "Companies" }
        shown.figures = kept + [PlayerCardFigure(title: "Net worth", value: store.compact(worth))]
        return shown
    }

    private func tiles(_ p: PlayerProfile, data: PlayerCardData) -> [ProfileCompanyTile] {
        guard data.privateNote == nil, let looks = extras?.looks, !looks.isEmpty else { return [] }
        return (p.companies ?? []).compactMap { (c: OnlineCompany) -> ProfileCompanyTile? in
            guard let id = OnlineSettlements.companyID(fromKey: c.id), let look = looks.first(where: { (l: CompanyLookShare) -> Bool in l.id == c.id }) else { return nil }
            return ProfileCompanyTile(id: id, name: c.name, logoID: look.logo, tradeID: look.trade, hue: look.hue, mark: look.mark)
        }
    }

    private func openCompany(_ id: Int) {
        let key: String = "own.\(id)"
        if targets?.targets.contains(where: { (t: OfferTarget) -> Bool in t.id == key }) == true {
            offering = OfferRequest(id: key, preselected: key)
        } else {
            showCompanies = true
        }
    }

    @ViewBuilder private func offerButton(_ p: PlayerProfile) -> some View {
        if p.relation != .you, p.relation != .blocked, targets?.targets.isEmpty == false {
            Button("Make an offer") { offering = OfferRequest(id: "any", preselected: nil) }
                .buttonStyle(MBSecondaryButtonStyle())
                .accessibilityIdentifier("profile-make-offer")
        }
    }

    private func loadTrade() async {
        guard let server = online.service as? SupabaseOnlineService else { return }
        let found: ProfileExtras? = try? await server.profileExtras(id: playerID)
        let open: OfferTargets? = try? await server.offerTargets(id: playerID)
        extras = found
        targets = open
    }

    @ViewBuilder private func rest(_ p: PlayerProfile, data: PlayerCardData) -> some View {
        if profile == nil {
            loadStatus
        } else if p.relation == .blocked {
            Text("You blocked this player. They cannot send you requests.").mbText(.body, color: MB.inkSoft).multilineTextAlignment(.center).frame(maxWidth: .infinity)
        } else {
            detailGroups(p, data: data)
        }
        moderation(p)
    }

    @ViewBuilder private func detailGroups(_ p: PlayerProfile, data: PlayerCardData) -> some View {
        ProfileCollectionRow(itemIDs: data.collection)
        ProfileShelfStrip(defIDs: data.shelf, trophies: data.trophyCount)
        FunderProfileSection(playerID: playerID)
        if let about = p.about {
            Text(about).mbText(.body, color: MB.inkSoft).multilineTextAlignment(.center).frame(maxWidth: .infinity).accessibilityIdentifier("profile-about")
        }
        if let places = p.placesHeld, places > 0 {
            Text(Figures.counted(places, "place held", "places held")).mbText(.caption, color: MB.inkFaint).frame(maxWidth: .infinity).accessibilityIdentifier("profile-places")
        }
        if let list = p.companies, !list.isEmpty {
            OnlineGroup(title: "Companies and how they are doing") {
                OnlineCompanyList(companies: Array(list.prefix(3)), looks: extras?.looks ?? [])
                if list.count > 3 {
                    NavigationLink { FriendCompaniesView(player: p, looks: extras?.looks ?? []) } label: {
                        MBRow(title: "All \(Figures.counted(list.count, "company", "companies"))", chevron: true, leading: { EmptyView() }, trailing: { EmptyView() })
                    }
                    .buttonStyle(MBRowButtonStyle())
                }
            }
        } else if p.privacy != .onlyMe || p.relation == .you {
            Text(hiddenNote(p)).mbText(.caption, color: MB.inkFaint).multilineTextAlignment(.center).frame(maxWidth: .infinity)
        }
    }

    private func hiddenNote(_ p: PlayerProfile) -> String {
        if let list = p.companies, list.isEmpty { return "No companies yet." }
        switch p.privacy {
        case .everyone: return "Friends see which companies this player runs."
        case .friends: return "Only friends see this player's companies."
        case .onlyMe: return "This player keeps their profile private."
        }
    }

    private func actions(_ p: PlayerProfile) -> some View {
        VStack(spacing: MB.Space.s) {
            switch p.relation {
            case .none:
                HStack(spacing: MB.Space.s) {
                    Button("Add friend") {
                        run(done: "Friend request sent.") { try await online.service.sendFriendRequest(to: p.id) }
                    }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large)).accessibilityIdentifier("profile-add-friend")
                    MBRoundButton(icon: .info, label: "About adding a friend") { showAbout = true }
                }
            case .requestSent:
                Text("Friend request sent").mbText(.body, color: MB.inkSoft)
                Button("Cancel request") {
                    run(done: "Removed.") { try await online.service.cancelFriendRequest(to: p.id) }
                }.buttonStyle(MBSecondaryButtonStyle())
            case .requestReceived:
                Button("Accept request") {
                    run(done: "You are friends now.", feel: .personJoin) { try await online.service.acceptFriendRequest(from: p.id) }
                }.buttonStyle(MBPrimaryButtonStyle(size: .large))
                Button("Decline") {
                    run(done: "Removed.") { try await online.service.declineFriendRequest(from: p.id) }
                }.buttonStyle(MBSecondaryButtonStyle())
            case .friend:
                friendPlay(p)
                Button("Remove friend") {
                    run(done: "Removed.") { try await online.service.removeFriend(p.id) }
                }.buttonStyle(MBSecondaryButtonStyle())
            case .blocked:
                Button("Unblock") {
                    run(done: "Unblocked.") { try await online.service.unblockPlayer(p.id) }
                }.buttonStyle(MBSecondaryButtonStyle())
            case .you:
                EmptyView()
            }
            offerButton(p)
            ProfileLateGameButtons(playerID: playerID, name: p.displayName, companies: p.companies ?? [], isYou: p.relation == .you)
        }
        .environment(\.mbButtonLoading, busy)
        .disabled(busy)
    }

    private func moderation(_ p: PlayerProfile) -> some View {
        VStack(spacing: MB.Space.s) {
            if p.relation != .you {
                MBRowStack {
                    if p.relation != .blocked {
                        Button {
                            pending = PendingAction.online(title: "Block \(p.displayName)?", effect: "they are removed from your friends and requests, and cannot find you in search or send you requests.",
                                                           button: "Block", destructive: true, tone: .danger, icon: "hand.raised") { run(done: "Blocked.") { try await online.service.blockPlayer(p.id) } }
                        } label: {
                            MBRow(title: "Block player", subtitle: "They cannot find you or send requests", leading: { MBIconView(.cross, size: 22, color: MB.loss) })
                        }
                        .buttonStyle(MBRowButtonStyle())
                        .accessibilityIdentifier("profile-block")
                    }
                    if !reportSent {
                        Button { reporting = ReportTarget(id: p.id, name: p.displayName) } label: {
                            MBRow(title: "Report player", subtitle: "Tell the moderators", chevron: true, leading: { MBIconView(.warning, size: 22, color: MB.brass) })
                        }
                        .buttonStyle(MBRowButtonStyle())
                        .accessibilityIdentifier("profile-report")
                    }
                }
                .frame(maxWidth: .infinity)
                .mbCard()
            }
            if p.relation != .you, let tester { TesterRewardRow(model: tester, pending: $pending) }
            if let failure, profile != nil { Text(failure).mbText(.caption, color: MB.loss) }
        }
        .environment(\.mbButtonLoading, busy)
        .disabled(busy)
    }

    @ViewBuilder private func friendPlay(_ p: PlayerProfile) -> some View {
        let open: FriendChallenge? = ChallengeRules.open(with: p.id, in: FriendPlayModel.shared.challenges)
        HStack(spacing: MB.Space.s) {
            if let visit = Self.visitRoute {
                NavigationLink { visit(p) } label: { Text("Visit").frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                    .accessibilityIdentifier("profile-visit")
            }
            NavigationLink { CompareCitiesView(friend: p) } label: { Text("Compare").frame(maxWidth: .infinity) }
                .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                .accessibilityIdentifier("profile-compare")
            Button { Task { await StoreSession.shared.load() }; gifting = true } label: { Text("Gift").frame(maxWidth: .infinity) }
                .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                .accessibilityIdentifier("profile-gift")
            if open == nil {
                Button { challenging = true } label: { Text("Race").frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                    .accessibilityIdentifier("profile-challenge")
            }
        }
        .frame(minHeight: 44)
        if let open {
            Text(open.kind.title + " \u{00B7} " + ChallengeText.line(open)).mbText(.body, color: MB.inkSoft).multilineTextAlignment(.center)
        }
        if let note = raceNote(p) { Text(note).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center) }
        NavigationLink { HomeEntry.screen("", visit: HouseVisit(ownerID: p.id, name: p.displayName)) } label: { Text("See their homes") }
            .buttonStyle(MBQuietButtonStyle())
            .accessibilityIdentifier("profile-homes")
        Button("Invite friends") { inviting = true }
            .buttonStyle(MBQuietButtonStyle())
            .accessibilityIdentifier("profile-invite")
    }

    private func raceNote(_ p: PlayerProfile) -> String? {
        let race: [RaceEntry] = FriendPlayModel.shared.race
        guard let mine = race.first(where: { (r: RaceEntry) -> Bool in r.isYou }), let theirs = race.first(where: { (r: RaceEntry) -> Bool in r.id == p.id }) else { return nil }
        let gap: Double = mine.growth - theirs.growth
        if abs(gap) < 0.0005 { return "This week you and \(p.displayName) are level." }
        return "This week you grew \(Figures.percent(abs(gap), decimals: 1)) \(gap > 0 ? "more" : "less") than \(p.displayName)."
    }

    private func challenge(_ goal: ChallengeGoal) {
        challenging = false
        let id: String = playerID
        run(done: "Challenge sent.") {
            try await online.service.sendChallenge(to: id, goal: goal)
            await FriendPlayModel.shared.refreshChallenges(service: online.service)
        }
    }

    private func prepareReward() async {
        tester = nil
        guard online.isAdmin else { return }
        await FeedbackAccess.shared.refresh(using: online.service)
        guard FeedbackAccess.shared.canRead else { return }
        tester = TesterRewardModel(service: online.service, playerID: playerID, playerName: profile?.displayName ?? fallback?.displayName ?? "this player")
    }

    private func load() async {
        let mine: UUID = UUID()
        attempt = mine
        loading = true
        failure = nil
        do {
            let loaded: PlayerProfile = try await online.service.profile(id: playerID)
            guard attempt == mine else { return }
            profile = loaded
            failure = nil
        } catch {
            guard attempt == mine else { return }
            if profile == nil { failure = (error as? LocalizedError)?.errorDescription ?? "Could not load this profile. Try again." }
        }
        if attempt == mine { loading = false }
        await loadTrade()
    }

    private func run(done: String, feel: MBFeel? = nil, _ call: @escaping () async throws -> Void) {
        busy = true
        Task {
            do {
                try await call()
                failure = nil
                store.tell("", done)
                if let feel { MBHaptics.play(feel) }
            } catch {
                let text = OnlineWords.friendly(error)
                failure = text
                store.show(text, tone: "warn")
            }
            await load()
            busy = false
        }
    }
}

struct GiftPickSheet: View {
    var friend: PlayerProfile
    var done: () -> Void
    @Environment(OnlineSession.self) private var online
    @Environment(GameStore.self) private var store
    @State private var sending = false

    var body: some View {
        let items: [ArtifactItem] = StoreSession.shared.state.cabinet.items
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if items.isEmpty {
                Text("Your trophy shelf is empty. Open a box in the Store to find something to give.").mbText(.body, color: MB.inkSoft)
                Button("Open the Store") { done(); store.selectTab(.custom) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            } else {
                MBRowStack(inset: 0) {
                    ForEach(items) { (item: ArtifactItem) in
                        Button { send(item) } label: {
                            MBRow(title: ArtifactCatalog.def(item.defID)?.name ?? "Piece", subtitle: ArtifactCatalog.label(item), leading: {
                                if let def = ArtifactCatalog.def(item.defID) { ItemArt(artifact: def, size: 44) }
                            }, trailing: { EmptyView() })
                        }
                        .buttonStyle(MBRowButtonStyle())
                        .disabled(sending)
                    }
                }
            }
        }
    }

    private func send(_ item: ArtifactItem) {
        guard !sending else { return }
        sending = true
        Task { @MainActor in
            let sent: Bool = await GiftSender.send(item, to: friend, online: online)
            sending = false
            guard sent else { return }
            MBHaptics.play(.sealThud)
            store.show("Gift sent to \(friend.displayName).", tone: "good")
            done()
        }
    }
}

struct OfferRequest: Identifiable {
    var id: String
    var preselected: String?
}

struct ReportTarget: Identifiable { var id: String; var name: String }

struct ReportSheet: View {
    var target: ReportTarget
    var onSend: (ReportTarget, ReportReason, String) -> Void
    @Environment(\.popupClose) private var popupClose
    @State private var reason: ReportReason?
    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Why are you reporting \(target.name)?").mbText(.body)
            ForEach(ReportReason.allCases, id: \.self) { (r: ReportReason) in
                MBChip(title: r.title, icon: nil, isSelected: reason == r) { reason = r }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            MBField(text: $note, placeholder: "Add detail (optional)")
            Text("If you send this, the report goes to the moderators with your name on it. \(target.name) is not told who reported them.").mbText(.caption, color: MB.inkSoft)
        }
        .mbSheetTitle("Report player")
        .mbSheetFooter {
            VStack(spacing: MB.Space.s) {
                Button("Send report") {
                    if let r = reason { onSend(target, r, note); popupClose?() }
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular)).disabled(reason == nil)
                Button("Cancel") { popupClose?() }.buttonStyle(MBQuietButtonStyle(role: .cancel))
            }
        }
    }
}

struct ChallengePickSheet: View {
    var onPick: (ChallengeGoal) -> Void

    var body: some View {
        MBRowStack(inset: 0) {
            ForEach(ChallengeGoal.allCases, id: \.self) { (g: ChallengeGoal) in
                Button { onPick(g) } label: {
                    MBRow(title: g.title, subtitle: g.note, chevron: true, leading: { MBIconView(.trophy, size: 22, color: MB.brass) }, trailing: { EmptyView() })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("challenge-goal-\(g.rawValue)")
            }
        }
    }
}

struct FriendCompaniesView: View {
    var player: PlayerProfile
    var looks: [CompanyLookShare] = []

    var body: some View {
        MBScroll {
            OnlineGroup(title: "Companies", footer: "How a company is doing is shown in words. Figures stay private.") {
                OnlineCompanyList(companies: player.companies ?? [], looks: looks)
            }
        }
        .peoplePage(title: player.displayName) { PeopleHeader(title: player.displayName, subtitle: "Companies") }
    }
}

private struct PlayerProfileHeader: View {
    var title: String
    var data: PlayerCardData?

    var body: some View {
        HStack(spacing: MB.Space.s) {
            MBAppBack()
            Spacer(minLength: MB.Space.s)
            if let data { PlayerCardShareButton(data: data, label: "Share this card") }
            MBAppTools(place: title)
        }
        .mbHeaderRow()
    }
}
