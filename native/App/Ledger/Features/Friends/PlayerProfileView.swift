import SwiftUI
import Countries
import GameCore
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
    @State private var tester: TesterRewardModel?

    init(playerID: String, preset: PlayerProfile? = nil, knownName: String? = nil) {
        self.playerID = playerID
        self.preset = preset
        self.knownName = knownName
        _profile = State(initialValue: preset)
    }

    var body: some View {
        MBScroll {
            if let p = profile ?? fallback {
                card(p)
                if profile == nil {
                    loadStatus
                } else if p.relation == .blocked {
                    Text("You blocked this player. They cannot send you requests.").mbText(.body, color: MB.inkSoft).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                } else {
                    detailGroups(p)
                }
                actions(p)
            } else if failure != nil {
                loadStatus
            } else {
                MBSkeletonCard(kind: .hero)
            }
        }
        .peoplePage(title: profile?.displayName ?? fallback?.displayName ?? "Player") {
            PeopleHeader(title: profile?.displayName ?? fallback?.displayName ?? "Player", subtitle: profile?.subline() ?? "")
        }
        .task(id: playerID) {
            await FriendPlayModel.shared.refreshChallenges(service: online.service)
            await load()
            await prepareReward()
        }
        .mbConfirm($pending)
        .mbSheet(isPresented: $showAbout, title: "Adding a friend", detent: .fit) {
            Text("If you add \(profile?.displayName ?? fallback?.displayName ?? "this player"), they get a request. Friends see the companies you run (as your privacy setting allows) and can be invited into a joint venture. You can remove them any time.")
                .mbText(.body, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
        }
        .mbSheet(isPresented: $challenging, title: "Challenge for a week", detent: .fit) {
            ChallengePickSheet { (goal: ChallengeGoal) in challenge(goal) }
        }
        .mbSheet(item: $reporting, title: { _ in "Report player" }, detent: .fit) { (t: ReportTarget) in
            ReportSheet(target: t, onSend: send)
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

    private func card(_ p: PlayerProfile) -> some View {
        let data: PlayerCardData = PlayerCardData(profile: p)
        return PlayerBanner(summary: MBFounderCard.Summary(profile: p), backdrop: FounderBackdrop(worn: data.worn),
                            flair: LookKit.item(data.worn[SeasonReward.Kind.richListFlair.rawValue] ?? ""),
                            badges: data.exclusiveBadges, badgeTexts: data.badgeTexts, supporter: data.supporter, hallOfFame: data.hallOfFame)
    }

    @ViewBuilder private func detailGroups(_ p: PlayerProfile) -> some View {
        let data: PlayerCardData = PlayerCardData(profile: p)
        if !data.figures.isEmpty {
            MBRowStack {
                ForEach(data.figures) { (f: PlayerCardFigure) in
                    MBRow(title: f.title, leading: { EmptyView() }, trailing: { Text(f.value).mbText(.rowFigure, color: MB.ink).monospacedDigit() })
                }
            }
            .frame(maxWidth: .infinity)
            .mbCard()
        }
        ProfileCollectionRow(itemIDs: data.collection)
        ProfileShelfStrip(defIDs: data.shelf, trophies: data.trophyCount)
        if let list = p.companies, !list.isEmpty {
            OnlineGroup(title: "Companies and how they are doing") {
                OnlineCompanyList(companies: Array(list.prefix(3)))
                if list.count > 3 {
                    NavigationLink { FriendCompaniesView(player: p) } label: {
                        MBRow(title: "All \(list.count) companies", chevron: true, leading: { EmptyView() }, trailing: { EmptyView() })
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
        if let open = ChallengeRules.open(with: p.id, in: FriendPlayModel.shared.challenges) {
            Text(open.kind.title + " \u{00B7} " + ChallengeText.line(open)).mbText(.body, color: MB.inkSoft).multilineTextAlignment(.center)
        } else {
            Button("Challenge") { challenging = true }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("profile-challenge")
        }
        NavigationLink { CompareCitiesView(friend: p) } label: { Text("Compare") }
            .buttonStyle(MBSecondaryButtonStyle())
            .accessibilityIdentifier("profile-compare")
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

    var body: some View {
        MBScroll {
            OnlineGroup(title: "Companies", footer: "How a company is doing is shown in words. Figures stay private.") {
                OnlineCompanyList(companies: player.companies ?? [])
            }
        }
        .peoplePage(title: player.displayName) { PeopleHeader(title: player.displayName, subtitle: "Companies") }
    }
}

extension MBFounderCard.Summary {
    @MainActor init(profile p: PlayerProfile) {
        let hidden: Bool = p.relation != .you && p.privacy == .onlyMe
        let country: Country? = (try? CountryBook.bundled())?.countries.first { (c: Country) -> Bool in c.code == p.countryCode }
        self.init(name: p.displayName,
                  look: ProfileLookCode.decode(p.avatarLook)?.avatar ?? AvatarLook.generated(for: p.displayName),
                  flag: country?.flag ?? "",
                  country: country?.name ?? "",
                  tradeLine: hidden ? "" : p.subline(),
                  founderSince: GameCalendar.dateString(week: 0),
                  netWorth: nil,
                  currencyCode: nil,
                  level: hidden ? nil : p.level,
                  trophies: [])
    }
}
