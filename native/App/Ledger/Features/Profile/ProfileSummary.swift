import SwiftUI
import GameCore
import Simulation
import Events

struct ProfileSummary: ScreenSummary, @unchecked Sendable {
    var card: PlayerCardData
    var founder: MBFounderCard.Summary
    var backdrop: FounderBackdrop?
    var level: PlayerLevel.Info
    var rank: String
    var xpLine: String
    var trophyCount: Int
    var trophyTotal: Int
    var netWorth: Double

    static func == (a: ProfileSummary, b: ProfileSummary) -> Bool {
        a.founder == b.founder && a.card.name == b.card.name && a.card.avatar == b.card.avatar && a.card.worn == b.card.worn && a.card.exclusiveBadges == b.card.exclusiveBadges
            && a.card.figures == b.card.figures && a.card.supporter == b.card.supporter && a.card.hallOfFame == b.card.hallOfFame
            && a.backdrop == b.backdrop && a.level == b.level && a.rank == b.rank && a.xpLine == b.xpLine
            && a.trophyCount == b.trophyCount && a.trophyTotal == b.trophyTotal && a.netWorth == b.netWorth
    }

    @MainActor static func make(_ e: GameEngine, store: GameStore, online: OnlineSession, local: ProfileLocal, season: SeasonModel) -> ProfileSummary {
        let card: PlayerCardData = PlayerCardData.mine(e, store: store, badges: ProfileBadge.ids(isAdmin: online.isAdmin, isBeta: online.isBetaTester))
        let info: PlayerLevel.Info = e.playerLevel
        let got: [Trophies.Entry] = TrophyList.unlocked(e)
        let xp: String = info.xpForNext > 0 ? "\(max(0, info.xpForNext - info.xpIntoLevel)) XP to level \(info.level + 1)" : "Every level reached"
        return ProfileSummary(card: card,
                              founder: PlayerCardData.founderSummary(e, store: store),
                              backdrop: FounderBackdrop(worn: card.worn),
                              level: info,
                              rank: e.playerRank.title,
                              xpLine: xp,
                              trophyCount: got.count,
                              trophyTotal: Trophies.entries(e.state).count,
                              netWorth: e.netWorth.total)
    }
}
