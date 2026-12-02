import SwiftUI
import GameCore
import Simulation

struct PlayerCardFigure: Identifiable, Equatable {
    var title: String
    var value: String
    var id: String { title }
}

/// Everything the player card shows. Built from your own data or from a shared online profile.
struct PlayerCardData {
    var name: String
    var username: String = ""
    var title: String = ""
    var levelText: String = ""
    var detail: String = ""
    var avatar: AvatarLook
    /// Worn items by kind: backdrop, richListFlair, theme, profileCard (item or card id).
    var worn: [String: String] = [:]
    /// Kept so stored and shared profiles still decode; the card does not show badges.
    var badgeIcons: [String] = []
    var badgeTexts: [String] = []
    var figures: [PlayerCardFigure] = []
    /// Shown in place of level, badges and figures when the player keeps them private.
    var privateNote: String? = nil
    var hallOfFame = false
    /// Badges that cannot be bought (badge.creator, badge.beta), shown beside the name.
    var exclusiveBadges: [String] = []
    /// The open Supporter badge: the player bought something or watched many ads. Set by the server only.
    var supporter = false
}

extension PlayerCardData {
    /// Another player's card from the shared profile; private profiles keep their details hidden.
    init(profile p: PlayerProfile) {
        let shared = ProfileLookCode.decode(p.avatarLook)
        let hidden: Bool = p.relation != .you && p.privacy == .onlyMe
        var figures: [PlayerCardFigure] = []
        if let l = p.level { figures.append(PlayerCardFigure(title: "Level", value: "\(l)")) }
        if let n = p.companyCount { figures.append(PlayerCardFigure(title: "Companies", value: "\(n)")) }
        if let w = p.gameWeek { figures.append(PlayerCardFigure(title: "Week", value: "\(w + 1)")) }
        if let t = p.tradesCompleted, figures.count < 3 { figures.append(PlayerCardFigure(title: "Trades", value: "\(t)")) }
        let texts: [String] = p.badges.filter { (b: String) -> Bool in b != HallOfFameBadge.name && b != SupporterBadge.name && ProfileBadge(rawValue: b) == nil }
        self.init(name: p.displayName,
                  levelText: p.level.map { (l: Int) -> String in "Level \(l)" } ?? "",
                  detail: hidden ? "" : p.subline(),
                  avatar: shared?.avatar ?? AvatarLook.generated(for: p.displayName),
                  worn: hidden ? [:] : (shared?.worn ?? [:]),
                  badgeIcons: hidden ? [] : (shared?.badges ?? []),
                  badgeTexts: hidden ? [] : Array(texts.prefix(2)),
                  figures: hidden ? [] : figures,
                  privateNote: hidden ? "This player keeps their profile private." : nil,
                  hallOfFame: p.badges.contains(HallOfFameBadge.name),
                  exclusiveBadges: ProfileBadge.exclusive(in: p.badges),
                  supporter: p.badges.contains(SupporterBadge.name))
    }
}
