import SwiftUI
import GameCore
import Events
import Businesses
import Simulation

struct RankingRecordsSummary: ScreenSummary {
    struct Retired: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var dateText: String
    }

    static let key = "rankings.records"

    var rankTitle: String
    var inHall: Bool
    var retired: [Retired]

    static func make(_ e: GameEngine) -> RankingRecordsSummary {
        let list: [(name: String, text: String, week: Int)] = Array(e.retirementHall.suffix(3).reversed())
        return RankingRecordsSummary(
            rankTitle: e.playerRank.title,
            inHall: e.inHallOfFame,
            retired: list.enumerated().map { (i: Int, p: (name: String, text: String, week: Int)) -> Retired in
                Retired(id: i, name: p.name, dateText: GameCalendar.dateString(week: p.week))
            }
        )
    }
}

struct RankingRecords: View {
    @Environment(GameStore.self) var store

    private static let titleKey = "rankings.lastRankTitle"

    private var summary: RankingRecordsSummary? {
        store.summary(RankingRecordsSummary.key) { (e: GameEngine) -> RankingRecordsSummary in RankingRecordsSummary.make(e) }
    }

    var body: some View {
        VStack(spacing: 0) {
            if let s = summary {
                career(s)
                if !s.retired.isEmpty { retired(s) }
            }
        }
        .frame(maxWidth: .infinity)
        .onDisappear {
            if let s = summary { UserDefaults.standard.set(s.rankTitle, forKey: Self.titleKey) }
        }
        .accessibilityIdentifier("rankings-records")
    }

    private func career(_ s: RankingRecordsSummary) -> some View {
        let isNew: Bool = s.rankTitle != UserDefaults.standard.string(forKey: Self.titleKey)
        return VStack(spacing: 0) {
            RankRule().padding(.top, MB.Space.page)
            RankHeading(title: "Hall of Fame")
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: MB.Space.xs) {
                    if isNew { MBNewDot() }
                    Text(s.rankTitle).mbText(.momentTitle)
                }
                Text(s.inHall ? "You are in the Hall of Fame" : "Not in the Hall of Fame yet").mbText(.caption, color: MB.inkSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, MB.Space.stageSide)
            .accessibilityElement(children: .combine)
        }
    }

    private func retired(_ s: RankingRecordsSummary) -> some View {
        VStack(spacing: 0) {
            RankHeading(title: "Retired from your companies")
            ForEach(s.retired) { (r: RankingRecordsSummary.Retired) in
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.m) {
                    Text(r.name).mbText(.bodyStrong).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MB.Space.s)
                    Text(r.dateText).mbText(.caption, color: MB.inkSoft)
                }
                .frame(minHeight: MB.Space.row)
                .padding(.horizontal, MB.Space.stageSide)
                .accessibilityElement(children: .combine)
            }
        }
    }
}
