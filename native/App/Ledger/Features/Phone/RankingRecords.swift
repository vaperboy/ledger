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
    @State private var summary: RankingRecordsSummary?

    private static let titleKey = "rankings.lastRankTitle"

    var body: some View {
        VStack(spacing: MB.Space.gutter) {
            if let s = summary {
                career(s)
                if !s.retired.isEmpty { retired(s) }
            }
        }
        .frame(maxWidth: .infinity)
        .task(id: store.engine?.state.week) {
            if let e = store.engine { summary = RankingRecordsSummary.make(e) }
        }
        .onDisappear {
            if let s = summary { UserDefaults.standard.set(s.rankTitle, forKey: Self.titleKey) }
        }
        .accessibilityIdentifier("rankings-records")
    }

    private func career(_ s: RankingRecordsSummary) -> some View {
        let isNew: Bool = s.rankTitle != UserDefaults.standard.string(forKey: Self.titleKey)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Hall of Fame").mbText(.cardTitle)
            MBRow(title: s.rankTitle, subtitle: s.inHall ? "You are in the Hall of Fame" : "Not in the Hall of Fame yet", isNew: isNew) {
                MBIconView(.trophy, size: 20, color: MB.brass)
                    .frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
                    .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(MB.well))
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func retired(_ s: RankingRecordsSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Retired from your companies").mbText(.cardTitle)
            MBRowStack(inset: 0) {
                ForEach(s.retired) { (r: RankingRecordsSummary.Retired) in
                    MBRow(title: r.name) {
                        Text(r.dateText).mbText(.caption, color: MB.inkSoft)
                    }
                }
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}
