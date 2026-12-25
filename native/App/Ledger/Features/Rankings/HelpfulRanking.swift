import SwiftUI
import GameCore
import LateGame
import OnlineLogic
import Simulation

struct HelpfulBoard: View {
    @Environment(OnlineSession.self) private var online
    @State private var read: HelpfulRead?
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let problem {
                MBEmptyState.error(title: problem, retry: { Task { await load() } })
            } else if let read {
                if let mine = read.mine { standing(mine, read: read) }
                if read.rows.isEmpty { MBEmptyState.nothingYet(title: "Nobody has helped a new player yet") }
                LazyVStack(spacing: 0) {
                    ForEach(read.rows) { (r: HelpfulRow) in row(r) }
                }
                rules
            } else {
                RankRowsSkeleton()
                    .padding(.horizontal, -MB.Space.stageSide)
            }
        }
        .task { await load() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rankings-helpful")
    }

    private func load() async {
        do {
            read = try await online.service.helpfulRanking()
            problem = nil
        } catch {
            problem = (error as? OnlineError)?.errorDescription
        }
    }

    private func standing(_ mine: HelpfulRead.Mine, read: HelpfulRead) -> some View {
        let above: HelpfulRow? = read.rows.last { $0.points > mine.points }
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text("\(mine.place)").mbFace(72, 800, MB.ink, .figure)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("You helped \(mine.helped) new \(mine.helped == 1 ? "player" : "players")").mbText(.name)
                    if let moved = FriendRace.movedThisMonth(mine.moved) { Text(moved).mbText(.caption, color: MB.inkSoft) }
                }
            }
            if let above {
                let gap: Int = above.points - mine.points + 1
                Text("\(gap) more points and you pass \(above.name).").mbText(.caption, color: MB.inkSoft)
                MBProgressBar(fraction: Double(mine.points) / Double(max(1, mine.points + gap)), height: 7)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func row(_ r: HelpfulRow) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: MB.Space.s) {
                Text("\(r.place)").mbText(.dashFigure, color: r.mine ? MB.ground : MB.ink).frame(minWidth: 36, alignment: .leading)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(r.mine ? "You" : r.name).mbText(.name, color: r.mine ? MB.ground : MB.ink)
                    Text("Helped \(r.helped) new \(r.helped == 1 ? "player" : "players")").mbText(.caption, color: r.mine ? MB.ground : MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                if let moved = r.moved, moved != 0 {
                    HStack(spacing: MB.Space.xxs) {
                        MBIconView(moved > 0 ? .chartUp : .chartDown, size: 14, color: r.mine ? MB.ground : MB.ink)
                        Text("\(abs(moved))").mbText(.caption, color: r.mine ? MB.ground : MB.ink)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(FriendRace.movedThisMonth(moved) ?? "")
                }
                Text("\(r.points)").mbText(.dashFigure, color: r.mine ? MB.ground : MB.ink)
            }
            .padding(.vertical, MB.Space.s)
            .padding(.horizontal, MB.Space.s)
            .background(r.mine ? AnyShapeStyle(MBInk(MB.ink)) : AnyShapeStyle(Color.clear))
            MBHairline()
        }
        .accessibilityElement(children: .combine)
    }

    private var rules: some View {
        let help = LateTuning.bundled.help
        return VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text("How to get points, last \(help.windowDays) days").mbText(.name)
            BuildLine(label: "Free stand to a new company", value: "\(help.standPoints)")
            BuildLine(label: "Sponsor a new company", value: "\(help.sponsorPoints)")
            BuildLine(label: "Buy from a new player, \(help.buyMinimum.formatted()) kr or more", value: "\(help.buyPoints)")
            Text("At most \(help.pairMonth) a month for each player. None for friends.").mbText(.caption, color: MB.inkSoft)
        }
    }
}
