import SwiftUI
import GameCore
import Simulation
import Events

struct ProfileSummary: ScreenSummary, @unchecked Sendable {
    var card: PlayerCardData
    var founder: MBFounderCard.Summary
    var backdrop: FounderBackdrop?
    var strip: [Unlockable]
    var level: PlayerLevel.Info
    var rank: String
    var xpLine: String
    var trophyCount: Int
    var trophyTotal: Int
    var pieceCount: Int
    var newPieces: Int
    var netWorth: Double
    var recent: [ArtifactItem]

    static func == (a: ProfileSummary, b: ProfileSummary) -> Bool {
        a.founder == b.founder && a.card.name == b.card.name && a.card.avatar == b.card.avatar && a.card.worn == b.card.worn && a.card.exclusiveBadges == b.card.exclusiveBadges
            && a.card.figures == b.card.figures && a.card.supporter == b.card.supporter && a.card.hallOfFame == b.card.hallOfFame
            && a.backdrop == b.backdrop && a.strip.count == b.strip.count && a.level == b.level && a.rank == b.rank && a.xpLine == b.xpLine
            && a.trophyCount == b.trophyCount && a.trophyTotal == b.trophyTotal && a.pieceCount == b.pieceCount && a.newPieces == b.newPieces
            && a.netWorth == b.netWorth && a.recent == b.recent
    }

    @MainActor static func make(_ e: GameEngine, store: GameStore, online: OnlineSession, local: ProfileLocal, season: SeasonModel, cabinet: Cabinet) -> ProfileSummary {
        let card: PlayerCardData = PlayerCardData.mine(e, store: store, badges: ProfileBadge.ids(isAdmin: online.isAdmin, isBeta: online.isBetaTester))
        let info: PlayerLevel.Info = e.playerLevel
        var strip: [Unlockable] = []
        for id in local.showcase {
            if let item = cabinet.items.first(where: { (i: ArtifactItem) -> Bool in i.id == id }) { strip.append(.piece(item)) }
        }
        let got: [Trophies.Entry] = TrophyList.unlocked(e)
        for t in got where strip.count < 6 { strip.append(.other(t.name)) }
        let xp: String = info.xpForNext > 0 ? "\(max(0, info.xpForNext - info.xpIntoLevel)) XP to level \(info.level + 1)" : "Every level reached"
        return ProfileSummary(card: card,
                              founder: PlayerCardData.founderSummary(e, store: store),
                              backdrop: FounderBackdrop(worn: card.worn),
                              strip: Array(strip.prefix(6)),
                              level: info,
                              rank: e.careerStatus.rank.title,
                              xpLine: xp,
                              trophyCount: got.count,
                              trophyTotal: Trophies.entries(e.state).count,
                              pieceCount: cabinet.items.count,
                              newPieces: CabinetSeen.newCount(cabinet),
                              netWorth: e.netWorth.total,
                              recent: Array(cabinet.items.suffix(3)))
    }
}
