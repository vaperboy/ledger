import SwiftUI
import GameCore
import Countries
import Simulation

struct FriendRaceBoard: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var rules = false

    private var model: FriendPlayModel { FriendPlayModel.shared }

    var body: some View {
        let race: [RaceEntry] = model.race
        Group {
            if race.count >= 2, let at = race.firstIndex(where: { (r: RaceEntry) -> Bool in r.isYou }) {
                VStack(alignment: .leading, spacing: 0) {
                    standing(race, at: at)
                    ForEach(Array(race.prefix(8).enumerated()), id: \.element.id) { (i: Int, r: RaceEntry) in row(r, place: i + 1) }
                    prize
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("board-friend-race")
            }
        }
        .task {
            let friends: [PlayerProfile] = (try? await online.service.friends())?.friends ?? []
            await model.refresh(engine: store.engine, friends: friends, service: online.service)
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
                    Text(left == 1 ? "Ends tonight" : "\(left) days left").mbText(.caption)
                }
            }
            .accessibilityElement(children: .combine)
            Text("Average growth per game week you play. Pressing Next day more does not help.")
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
            Text(r.isYou ? "You" : r.name).mbText(.bodyStrong, color: r.isYou ? MB.brassInk : MB.ink).lineLimit(1)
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
                Text("Friends race on net worth growth per game week played this week. First place wins \(FriendRace.rewardGold[0]) gold, second \(FriendRace.rewardGold[1]) and third \(FriendRace.rewardGold[2]). A new race starts every week.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.vertical, MB.Space.m)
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
