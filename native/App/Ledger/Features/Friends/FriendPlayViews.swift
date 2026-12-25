import SwiftUI
import GameCore
import Simulation
import Countries

struct FriendPlayGroups: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(MBEventCenter.self) private var events
    var friends: [PlayerProfile]

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if model.loaded {
                challengeGroup
                goalGroup
            } else {
                MBSkeletonCard(kind: .half)
                MBSkeletonCard(kind: .half)
            }
        }
        .task(id: friends.map { (p: PlayerProfile) -> String in p.id }) { await reload() }
        .task(id: online.accountID) { await watchLive() }
    }

    private func reload() async {
        await FriendPlayModel.shared.refresh(engine: store.engine, friends: friends, service: online.service)
    }

    private func watchLive() async {
        guard let id = online.accountID else { return }
        let ticket: LiveTicket = OnlineLive.shared.subscribe([.user(id), .world], screen: .other, owner: "friend-play") { (e: LiveEvent) in
            guard e.kind == "friends" || e.topic == .world || e.isReset else { return }
            Task { await reload() }
        }
        defer { OnlineLive.shared.unsubscribe(ticket) }
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 120_000_000_000)
            guard !Task.isCancelled else { break }
            await reload()
        }
    }

    private var model: FriendPlayModel { FriendPlayModel.shared }

    @ViewBuilder private var challengeGroup: some View {
        if !model.challenges.isEmpty {
            OnlineGroup(title: "Challenges", footer: "A win pays 2 gold, at most twice a week.") {
                MBRowStack(inset: 0) {
                    ForEach(model.challenges) { (c: FriendChallenge) in challengeRow(c) }
                }
            }
            .accessibilityIdentifier("friends-challenges")
        }
    }

    private func challengeRow(_ c: FriendChallenge) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            PlayerRow(identity: challengeIdentity(c)) { EmptyView() }
            HStack(spacing: MB.Space.s) {
                if c.standing == .incoming {
                    Button("Accept") { act { try await online.service.answerChallenge(c.id, accept: true) } }
                        .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                        .accessibilityIdentifier("challenge-accept-\(c.id)")
                    Button("Decline") { act { try await online.service.answerChallenge(c.id, accept: false) } }
                        .buttonStyle(MBQuietButtonStyle(role: .cancel))
                } else if c.standing == .sent {
                    Button("Cancel") { act { try await online.service.cancelChallenge(c.id) } }
                        .buttonStyle(MBQuietButtonStyle(role: .cancel))
                } else if c.gold > 0 {
                    Button("Claim \(c.gold) gold") { claim(c) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                        .accessibilityIdentifier("challenge-claim-\(c.id)")
                }
            }
        }
        .padding(.bottom, MB.Space.xs)
    }

    private func challengeIdentity(_ c: FriendChallenge) -> PlayerIdentity {
        let friend: PlayerProfile? = friends.first { (f: PlayerProfile) -> Bool in f.id == c.friendID }
        let line: String = c.kind.title + " \u{00B7} " + ChallengeText.line(c)
        if let friend { return PlayerIdentity(profile: friend, subline: line) }
        return PlayerIdentity(id: c.friendID, name: c.friendName, isYou: false, subline: line)
    }

    private func act(_ call: @escaping () async throws -> Void) {
        Task { @MainActor in
            do { try await call() } catch { store.show(OnlineWords.friendly(error), tone: "warn") }
            await model.refreshChallenges(service: online.service)
        }
    }

    private func claim(_ c: FriendChallenge) {
        Task { @MainActor in
            let gold: Int = await FriendPlayModel.shared.claimChallenge(c.id, service: online.service)
            guard gold > 0 else { return }
            events.post(MBEvent(id: "challenge.claim.\(c.id)", level: .toast, family: .reward, title: "", text: "+\(gold) gold for your win.",
                                feel: .rewardRise, sound: .reward))
        }
    }

    @ViewBuilder private var goalGroup: some View {
        if let g = model.goal {
            let fraction: Double = min(1, g.total / max(1, g.target))
            let prize: String = GoldCosmetics.cosmetic(g.reward)?.item.title ?? ""
            let picture: Unlockable? = FriendPlayWords.prizePicture(g.reward)
            OnlineGroup(title: "Shared goal", footer: prize.isEmpty ? "You already own every reward on offer." : "Everyone who plays adds the units they sell in a game week. Reach the target together for \(prize).") {
                HStack(spacing: MB.Space.l) {
                    MBRingGauge(value: fraction, label: "Shared goal", tone: .brass, size: .s64, centre: "\(Figures.percent(fraction, decimals: 0))")
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        Text("Sell \(Int(saturating: g.target)) units a game week together").mbText(.body)
                        Text("\(Int(saturating: g.total)) of \(Int(saturating: g.target)) units").mbText(.caption).monospacedDigit()
                        if model.goalClaimable {
                            Button("Claim \(prize)") { claimGoal() }
                                .buttonStyle(MBPrimaryButtonStyle(size: .small))
                                .accessibilityIdentifier("friends-goal-claim")
                        }
                    }
                    Spacer(minLength: 0)
                    if let picture { RewardPicture(item: picture, size: 56) }
                }
            }
            .accessibilityIdentifier("friends-goal")
        }
    }

    private func claimGoal() {
        Task { @MainActor in
            guard let name = await FriendPlayModel.shared.claimGoal(service: online.service) else { return }
            events.post(MBEvent(id: "goal.claim", level: .toast, family: .reward, title: "", text: "You and your friends earned \(name).",
                                feel: .rewardRise, sound: .reward))
        }
    }
}

enum FriendPlayWords {
    static let race = "Whose money grows the most this week? The top three win gold."

    static func prizePicture(_ reward: String) -> Unlockable? {
        GoldCosmetics.cosmetic(reward).map { (c: GoldCosmetic) -> Unlockable in Unlockable(c) }
    }

    static var raceRules: String {
        "Whose money grows the most for each game week they play? Money bought with gold does not count. First place wins \(FriendRace.rewardGold[0]) gold, second \(FriendRace.rewardGold[1]) and third \(FriendRace.rewardGold[2]). A new race starts every week."
    }
}

enum ChallengeText {
    static func score(_ value: Double, _ goal: ChallengeGoal) -> String {
        goal == .growth ? Figures.percentChange(value, decimals: 1) : "\(Int(saturating: value))"
    }

    static func line(_ c: FriendChallenge) -> String {
        let scores: String = "you " + (c.yours.map { score($0, c.kind) } ?? "nothing yet") + ", them " + (c.theirs.map { score($0, c.kind) } ?? "nothing yet")
        switch c.standing {
        case .sent: return "waiting for an answer"
        case .incoming: return "challenges you"
        case .upcoming: return "starts next week"
        case .ahead: return "ahead: " + scores
        case .behind: return "behind: " + scores
        case .level: return "level: " + scores
        case .deciding: return "result within \(RealTimeWords.days(1))"
        case .won: return "you won: " + scores
        case .lost: return "you lost: " + scores
        case .draw: return "draw: " + scores
        case .closed: return "closed"
        }
    }
}

@MainActor enum GiftSender {
    static func send(_ item: ArtifactItem, to friend: PlayerProfile, online: OnlineSession) async -> Bool {
        guard FriendPlayModel.shared.canGift else {
            OnlineActions.shared.toast?(MBEvent.toast("You have already sent a gift today.", tone: .warn))
            return false
        }
        guard await StoreSession.shared.giveAway(item) else { return false }
        let service: any OnlineService = online.service
        let from: String = online.profile?.displayName ?? "A friend"
        let to: String = friend.id
        let spec = WriteSpec(op: "send_friend_gift", args: ["p_to": .string(to), "p_def_id": .string(item.defID), "p_serial": .number(Double(item.serial))],
                             label: "Gift to \(friend.displayName)", scope: "gift:\(to):\(item.id)", overlay: .remove, expect: nil,
                             call: { () async throws -> JSONValue in
                                 try await service.sendGift(to: to, item: item, fromName: from)
                                 return .null
                             })
        let result: WriteResult = await OnlineActions.shared.perform(spec, undo: { Task { await StoreSession.shared.receiveGift(item) } })
        if case .rolledBack = result { return false }
        FriendPlayModel.shared.markGift()
        return true
    }
}
