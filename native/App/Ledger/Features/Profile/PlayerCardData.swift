import SwiftUI
import GameCore
import Simulation

struct PlayerCardFigure: Identifiable, Equatable {
    var title: String
    var value: String
    var id: String { title }
}

struct PlayerCardData {
    var name: String
    var username: String = ""
    var title: String = ""
    var levelText: String = ""
    var detail: String = ""
    var avatar: AvatarLook
    var worn: [String: String] = [:]
    var badgeIcons: [String] = []
    var badgeTexts: [String] = []
    var figures: [PlayerCardFigure] = []
    var privateNote: String? = nil
    var hallOfFame = false
    var exclusiveBadges: [String] = []
    var supporter = false
    var shelf: [String] = []
    var trophyCount = 0
    var collection: [String] = []
    var funder: String = ""
}

extension PlayerCardData {
    @MainActor init(profile p: PlayerProfile) {
        let shared = ProfileLookCode.decode(p.avatarLook)
        let hidden: Bool = p.relation != .you && p.privacy == .onlyMe
        var figures: [PlayerCardFigure] = []
        if let l = p.level { figures.append(PlayerCardFigure(title: "Level", value: "\(l)")) }
        if let n = p.companyCount { figures.append(PlayerCardFigure(title: "Companies", value: "\(n)")) }
        if let w = p.gameWeek { figures.append(PlayerCardFigure(title: "Week", value: "\(w + 1)")) }
        if let t = p.tradesCompleted, figures.count < 3 { figures.append(PlayerCardFigure(title: "Trades", value: "\(t)")) }
        let texts: [String] = p.badges.filter { (b: String) -> Bool in b != HallOfFameBadge.name && b != SupporterBadge.name && ProfileBadge(rawValue: b) == nil }
        self.init(name: p.displayName,
                  title: hidden ? "" : p.level.map { (l: Int) -> String in PlayerRanks.rank(level: l).title } ?? "",
                  levelText: hidden ? "" : p.level.map { (l: Int) -> String in "Level \(l)" } ?? "",
                  detail: hidden ? "" : p.subline(),
                  avatar: shared?.avatar ?? AvatarLook.generated(for: p.displayName),
                  worn: hidden ? [:] : (shared?.worn ?? [:]),
                  badgeIcons: hidden ? [] : (shared?.badges ?? []),
                  badgeTexts: hidden ? [] : Array(texts.prefix(2)),
                  figures: hidden ? [] : figures,
                  privateNote: hidden ? "This player keeps their profile private." : nil,
                  hallOfFame: p.badges.contains(HallOfFameBadge.name),
                  exclusiveBadges: ProfileBadge.exclusive(in: p.badges),
                  supporter: p.badges.contains(SupporterBadge.name),
                  shelf: hidden ? [] : (shared?.shelf ?? []),
                  trophyCount: hidden ? 0 : (shared?.trophies ?? 0),
                  collection: hidden ? [] : (shared?.collection ?? []))
    }
}
