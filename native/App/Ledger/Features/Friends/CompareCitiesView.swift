import SwiftUI
import GameCore
import Countries
import Simulation
import Businesses

struct CompareCitiesView: View {
    var friend: PlayerProfile
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var mine: PlayerProfile?
    @State private var theirs: PlayerProfile?
    @State private var theirWorth: Double?
    @State private var theirGrowth: Double?
    @State private var failure: String?

    var body: some View {
        MBScroll {
            if let failure {
                MBEmptyState.error(title: failure, retry: { Task { await load() } })
            } else if let mine, let theirs {
                figures(mine, theirs)
                businesses("Your businesses", mine.companies)
                businesses("\(theirs.displayName)'s businesses", theirs.companies)
            } else {
                MBSkeletonCard(kind: .hero)
            }
        }
        .peoplePage(title: "Compare") { PeopleHeader(title: "Compare", subtitle: friend.displayName) }
        .task(id: friend.id) { await load() }
    }

    private var myWorth: Double? { store.engine?.leaderboardSubmission(playerID: "me").netWorth }

    private var myGrowth: Double? {
        let saved = FriendPlayModel.shared.saved
        return saved.raceWeek == FriendRace.week(ofDay: GameStore.calendarDay()) ? saved.average : nil
    }

    private func figures(_ me: PlayerProfile, _ other: PlayerProfile) -> some View {
        OnlineGroup(title: "Side by side", footer: "You are on the left. Net worth shows only for players on public rankings.") {
            VStack(spacing: MB.Space.s) {
                PlayerRow(identity: PlayerIdentity(profile: me)) { EmptyView() }
                PlayerRow(identity: PlayerIdentity(profile: other)) { EmptyView() }
                MBHairline()
                line("Net worth", myWorth, theirWorth, missing: "Private") { store.compact($0) }
                line("This week", myGrowth, theirGrowth, missing: "Not yet") { Figures.percentChange($0, decimals: 1) }
                line("Businesses", me.companies.map { Double($0.count) }, other.companies.map { Double($0.count) }, missing: "Private") { "\(Int(saturating: $0))" }
                line("Game week", me.gameWeek.map { Double($0 + 1) }, other.gameWeek.map { Double($0 + 1) }, missing: "Private") { "\(Int(saturating: $0))" }
            }
        }
    }

    private func line(_ title: String, _ a: Double?, _ b: Double?, missing: String, _ text: (Double) -> String) -> some View {
        let lead: CompareLead = CompareLead.of(a, b)
        return HStack(spacing: MB.Space.s) {
            CompareValue(text: a.map { text($0) } ?? missing, leads: lead == .mine)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(title).mbText(.caption, color: MB.inkSoft)
            CompareValue(text: b.map { text($0) } ?? missing, leads: lead == .theirs)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.vertical, MB.Space.xs)
        .accessibilityElement(children: .combine)
    }

    private func businesses(_ title: String, _ list: [OnlineCompany]?) -> some View {
        OnlineGroup(title: title) {
            if let list, !list.isEmpty {
                OnlineCompanyList(companies: list)
            } else {
                Text(list == nil ? "Private." : "No businesses yet.").mbText(.body, color: MB.inkSoft)
            }
        }
    }

    private func load() async {
        guard let me = online.accountID else { failure = "Go online to compare."; return }
        failure = nil
        let service: any OnlineService = online.service
        do {
            let own: PlayerProfile = try await service.profile(id: me)
            let other: PlayerProfile = try await service.profile(id: friend.id)
            await FriendPlayModel.shared.submitWeek(engine: store.engine, service: service)
            let day: Int = GameStore.calendarDay()
            let race: [RaceEntry] = (try? await service.raceEntries(week: FriendRace.week(ofDay: day), day: day, friends: [other])) ?? []
            let board: [LeaderboardSubmission] = await LeaderboardBackend.make().submissions(scope: .global)
            theirGrowth = race.first { (r: RaceEntry) -> Bool in r.id.lowercased() == friend.id.lowercased() }?.growth
            theirWorth = board.first { (r: LeaderboardSubmission) -> Bool in r.playerID.lowercased() == friend.id.lowercased() }?.netWorth
            mine = own
            theirs = other
        } catch {
            failure = OnlineWords.friendly(error)
        }
    }
}

private struct CompareValue: View {
    let text: String
    let leads: Bool

    var body: some View {
        Text(text)
            .mbText(.rowFigure, color: leads ? ProfileTone.amber.ink : MB.ink)
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, leads ? MB.Space.s : 0)
            .padding(.vertical, MB.Space.xxs)
            .background {
                if leads { Capsule().fill(ProfileTone.amber.fill) }
            }
    }
}
