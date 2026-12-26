import SwiftUI
import GameCore
import Countries
import Simulation

enum FriendRaceWords {
    static func link(waiting gold: Int) -> String {
        gold > 0 ? "Claim \(gold) gold" : "This week\u{2019}s race, win gold"
    }
}

struct FriendRaceBoard: View {
    var onFriends: (() -> Void)? = nil
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(MBEventCenter.self) private var events
    @State private var rules = false
    @State private var stake: RaceStake?
    @State private var lastStake: RaceStake?
    @State private var busy = false
    @State private var failed = false
    private let session = StoreSession.shared

    private var model: FriendPlayModel { FriendPlayModel.shared }

    var body: some View {
        let race: [RaceEntry] = model.race
        VStack(alignment: .leading, spacing: 0) {
            claim
            if race.count >= 2, let at = race.firstIndex(where: { (r: RaceEntry) -> Bool in r.isYou }) {
                VStack(alignment: .leading, spacing: 0) {
                    standing(race, at: at)
                    ForEach(Array(race.prefix(8).enumerated()), id: \.element.id) { (i: Int, r: RaceEntry) in row(r, place: i + 1) }
                    prize
                    stakeBlock
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("board-friend-race")
            } else if failed {
                failure
            } else if race.count == 1 {
                start
            } else {
                MBSkeletonCard(kind: .half).padding(.horizontal, MB.Space.stageSide)
            }
        }
        .animation(MBMotion.exit, value: model.lastReward)
        .task {
            await reload()
            await loadStakes()
        }
        .task(id: online.accountID) { await watchLive() }
    }

    @ViewBuilder private var claim: some View {
        if model.lastReward > 0, let place = model.lastPlace {
            HStack(spacing: MB.Space.m) {
                Text("Last week you came \(ordinal(place)).").mbText(.bodyStrong).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                Button("Claim \(model.lastReward) gold") { claimRace() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .small))
                    .accessibilityIdentifier("board-race-claim")
            }
            .padding(.horizontal, MB.Space.stageSide)
            .padding(.vertical, MB.Space.m)
            .transition(.opacity)
        }
    }

    private var start: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Add a friend to start a race.").mbText(.momentTitle)
            Text(FriendPlayWords.race).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if let onFriends {
                Button("Find friends", action: onFriends)
                    .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                    .accessibilityIdentifier("board-race-find-friends")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.vertical, MB.Space.m)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("board-race-start")
    }

    private var failure: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("The race could not be loaded.").mbText(.momentTitle).fixedSize(horizontal: false, vertical: true)
            Button("Try again") { Task { await reload() } }
                .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                .accessibilityIdentifier("board-race-retry")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.vertical, MB.Space.m)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("board-race-failed")
    }

    private func reload() async {
        guard let friends = try? await online.service.friends().friends else {
            guard !Task.isCancelled else { return }
            await model.submitWeek(engine: store.engine, service: online.service)
            failed = true
            return
        }
        await model.refresh(engine: store.engine, friends: friends, service: online.service)
        failed = model.race.isEmpty
    }

    private func watchLive() async {
        guard let id = online.accountID else { return }
        let ticket: LiveTicket = OnlineLive.shared.subscribe([.user(id), .world], screen: .other, owner: "friend-race") { (e: LiveEvent) in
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

    private func claimRace() {
        Task { @MainActor in
            let gold: Int = await FriendPlayModel.shared.claimRace()
            guard gold > 0 else { return }
            events.post(MBEvent(id: "race.claim", level: .toast, family: .reward, title: "", text: "+\(gold) gold for last week's race.",
                                feel: .rewardRise, sound: .reward))
        }
    }

    private func standing(_ race: [RaceEntry], at: Int) -> some View {
        let day: Int = GameStore.calendarDay()
        let left: Int = (FriendRace.week(ofDay: day) + 1) * 7 - day
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .lastTextBaseline, spacing: MB.Space.m) {
                Text("\(at + 1)").mbFace(72, 800, MB.ink, .figure)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("You are \(ordinal(at + 1)) of \(race.count)").mbText(.momentTitle)
                    RealTimeLabel(left == 1 ? "Less than \(RealTimeWords.days(1)) left" : RealTimeWords.daysLeft(left), identifier: "friend-race-left")
                }
            }
            .accessibilityElement(children: .combine)
            Text("Average growth per game week you play, counting at least \(FriendRace.fewestRaceWeeks) weeks. Pressing Next day more does not help.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            if at > 0 {
                let ahead: RaceEntry = race[at - 1]
                let gap: Double = max(0, ahead.growth - race[at].growth)
                MBProgressBar(fraction: ahead.growth > 0 ? max(0, race[at].growth) / ahead.growth : 0)
                Text(Figures.percent(gap, decimals: 1) + " more a week and you pass \(ahead.name).")
                    .mbText(.bodyStrong)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.vertical, MB.Space.m)
    }

    private func row(_ r: RaceEntry, place: Int) -> some View {
        HStack(spacing: MB.Space.m) {
            Text("\(place)").mbText(.cardFigure, color: r.isYou ? MB.brassInk : MB.ink)
            PlayerFace(identity: PlayerIdentity(id: r.id, name: r.name, isYou: r.isYou), size: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(r.isYou ? "You" : r.name).mbText(.bodyStrong, color: r.isYou ? MB.brassInk : MB.ink).lineLimit(1)
                if let grew = r.isYou ? model.saved.span.map({ "Grew \(Figures.counted($0, "week", "weeks"))" }) : r.grewLine {
                    Text(grew).mbText(.caption, color: r.isYou ? MB.brassInk : MB.inkSoft)
                }
            }
            Spacer(minLength: MB.Space.s)
            Text(Figures.percentChange(r.growth, decimals: 1)).mbText(.rowFigure, color: r.isYou ? MB.brassInk : MB.ink)
        }
        .padding(.horizontal, MB.Space.stageSide)
        .frame(minHeight: MB.Space.touch)
        .background { if r.isYou { Rectangle().fill(MBInk(MB.ink)) } }
        .accessibilityElement(children: .combine)
    }

    private var prize: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Prize: \(FriendRace.rewardGold.first ?? 0) gold").mbText(.momentTitle)
                    Text("The top three win gold").mbText(.caption)
                }
                Spacer(minLength: MB.Space.s)
                Button("Race rules") { rules.toggle() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                    .accessibilityIdentifier("board-race-rules")
            }
            if rules {
                Text(FriendPlayWords.raceRules)
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.vertical, MB.Space.m)
    }

    @ViewBuilder private var stakeBlock: some View {
        if let stake, session.isServerBacked {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(stake.title).mbText(.momentTitle).fixedSize(horizontal: false, vertical: true)
                Text(stake.standing).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if stake.canJoin {
                    Text(stake.rule).mbText(.caption, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("board-race-stake-rule")
                    Button("Stake \(stake.stake) gold") { Task { await join() } }
                        .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                        .disabled(busy)
                        .accessibilityIdentifier("board-race-stake")
                }
                if let last = lastStake, last.canSettle {
                    Button("Settle last week's \(last.gold) gold") { Task { await settle(last.week) } }
                        .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                        .disabled(busy)
                        .accessibilityIdentifier("board-race-stake-settle")
                }
                if let why = session.problem { Text(why).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(.horizontal, MB.Space.stageSide)
            .padding(.vertical, MB.Space.m)
        }
    }

    private func loadStakes() async {
        let week: Int = FriendRace.week(ofDay: GameStore.calendarDay())
        stake = try? await online.service.raceStake(week: week)
        lastStake = try? await online.service.raceStake(week: week - 1)
    }

    private func join() async {
        busy = true
        if await session.joinRaceStake() { MBHaptics.play(.pressMain) }
        busy = false
        await loadStakes()
    }

    private func settle(_ week: Int) async {
        busy = true
        let out = await session.claimRaceStake(week: week)
        if out.settled { store.show(out.gold > 0 ? "You won \(out.gold) gold." : "Last week's stake went to the winner.", tone: "n") }
        busy = false
        await loadStakes()
    }

    private func ordinal(_ n: Int) -> String {
        switch n {
        case 1: return "first"
        case 2: return "second"
        case 3: return "third"
        default: return "number \(n)"
        }
    }
}
