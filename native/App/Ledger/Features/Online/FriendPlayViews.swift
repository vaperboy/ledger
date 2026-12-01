import SwiftUI
import Simulation

struct FriendPlayGroups: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(MBEventCenter.self) private var events
    var friends: [PlayerProfile]

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if model.loaded {
                raceGroup
                goalGroup
            } else {
                MBSkeletonCard(kind: .half)
                MBSkeletonCard(kind: .half)
            }
        }
        .task(id: friends.map { (p: PlayerProfile) -> String in p.id }) { await reload() }
    }

    private func reload() async {
        await FriendPlayModel.shared.refresh(engine: store.engine, friends: friends, service: online.service)
    }

    private var model: FriendPlayModel { FriendPlayModel.shared }

    private func percent(_ g: Double) -> String { String(format: "%+.1f%%", g * 100) }

    private func direction(_ g: Double) -> MBPill.Direction { g > 0 ? .up : (g < 0 ? .down : .flat) }

    private func avatar(_ r: RaceEntry) -> PlayerAvatar {
        if r.isYou, let me = online.profile { return PlayerAvatar(player: me, size: 44) }
        if let p = friends.first(where: { (f: PlayerProfile) -> Bool in f.id == r.id }) { return PlayerAvatar(player: p, size: 44) }
        return PlayerAvatar(initials: String(r.name.prefix(1)).uppercased(), colour: 0, icon: nil, isYou: r.isYou, size: 44)
    }

    private var raceGroup: some View {
        OnlineGroup(title: "Weekly race", footer: "Friends race on how much their net worth grows this week. The top three win gold.") {
            if model.race.count < 2 {
                Text("Add a friend to start a race.").mbText(.body)
            } else {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    RacePodium(entries: Array(model.race.prefix(3)), avatar: { (r: RaceEntry) -> PlayerAvatar in avatar(r) })
                    ForEach(Array(model.race.prefix(8).enumerated().dropFirst(3)), id: \.element.id) { (i: Int, r: RaceEntry) in
                        MBRow(title: r.isYou ? "You" : r.name, leading: {
                            Text("\(i + 1)").mbText(.rowFigure, color: MB.inkFaint).monospacedDigit().frame(width: 24, alignment: .leading)
                        }, trailing: {
                            MBPill(text: percent(r.growth), direction: direction(r.growth))
                        })
                    }
                }
                .animation(MBMotion.enter, value: model.race.map { (r: RaceEntry) -> String in r.id })
            }
            if model.lastReward > 0, let place = model.lastPlace {
                HStack {
                    Text("Last week you came \(place).").mbText(.body)
                    Spacer(minLength: MB.Space.s)
                    Button("Claim \(model.lastReward) gold") { claimRace() }
                        .buttonStyle(MBPrimaryButtonStyle(size: .small))
                        .accessibilityIdentifier("friends-race-claim")
                }
                .padding(.top, MB.Space.m)
                .transition(.opacity)
            }
        }
        .animation(MBMotion.exit, value: model.lastReward)
        .accessibilityIdentifier("friends-race")
    }

    @ViewBuilder private var goalGroup: some View {
        if let g = model.goal {
            let fraction: Double = min(1, g.total / max(1, g.target))
            let prize: String = GoldCosmetics.cosmetic(g.reward)?.item.title ?? ""
            OnlineGroup(title: "Shared goal", footer: prize.isEmpty ? "You already own every reward on offer." : "Everyone who plays adds the units they sold. Reach the target together for \(prize).") {
                HStack(spacing: MB.Space.l) {
                    MBRingGauge(value: fraction, label: "Shared goal", tone: .brass, size: .s64, centreText: "\(Int(fraction * 100))%")
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        Text("Sell \(Int(saturating: g.target)) units together this week").mbText(.body)
                        Text("\(Int(saturating: g.total)) of \(Int(saturating: g.target)) units").mbText(.caption).monospacedDigit()
                        if model.goalClaimable {
                            Button("Claim \(prize)") { claimGoal() }
                                .buttonStyle(MBPrimaryButtonStyle(size: .small))
                                .accessibilityIdentifier("friends-goal-claim")
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .accessibilityIdentifier("friends-goal")
        }
    }

    private func claimRace() {
        Task { @MainActor in
            let gold: Int = await FriendPlayModel.shared.claimRace()
            guard gold > 0 else { return }
            events.post(MBEvent(id: "race.claim", level: .toast, family: .reward, title: "", text: "+\(gold) gold for last week's race.",
                                feel: .rewardRise, sound: .reward))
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

struct RacePodium: View {
    var entries: [RaceEntry]
    var avatar: (RaceEntry) -> PlayerAvatar

    private static let heights: [Int: CGFloat] = [1: 72, 2: 56, 3: 44]

    var body: some View {
        let order: [Int] = [2, 1, 3].filter { $0 <= entries.count }
        HStack(alignment: .bottom, spacing: MB.Space.s) {
            ForEach(order, id: \.self) { (place: Int) in
                let r: RaceEntry = entries[place - 1]
                VStack(spacing: MB.Space.xs) {
                    avatar(r)
                    Text(r.isYou ? "You" : r.name).mbText(.caption).lineLimit(1)
                    MBPill(text: String(format: "%+.1f%%", r.growth * 100), direction: r.growth > 0 ? .up : (r.growth < 0 ? .down : .flat))
                    Text("\(place)").mbText(.cardFigure, color: place == 1 ? MB.brassHi : nil)
                        .frame(maxWidth: .infinity)
                        .frame(height: Self.heights[place] ?? 44)
                        .mbWell()
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
        .animation(MBMotion.enter, value: entries.map { (r: RaceEntry) -> String in r.id })
    }
}

enum GiftOptions {
    static func options(from items: [ArtifactItem]) -> [MBChatOption] {
        items.map { (item: ArtifactItem) -> MBChatOption in
            MBChatOption(id: "gift:" + item.id, title: ArtifactCatalog.def(item.defID)?.name ?? "Piece", consequence: ArtifactCatalog.label(item))
        }
    }
}

@MainActor enum GiftSender {
    static func send(_ item: ArtifactItem, to friend: PlayerProfile, online: OnlineSession, store: GameStore) async -> String? {
        guard FriendPlayModel.shared.canGift else { return "You have already sent a gift today." }
        guard await StoreSession.shared.giveAway(item) else { return StoreSession.shared.problem }
        do {
            try await online.service.sendGift(to: friend.id, item: item, fromName: online.profile?.displayName ?? "A friend")
            FriendPlayModel.shared.markGift()
            return nil
        } catch {
            await StoreSession.shared.receiveGift(item)
            return (error as? LocalizedError)?.errorDescription ?? "The gift could not be sent. It is back in your cabinet."
        }
    }
}
