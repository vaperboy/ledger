import Foundation

enum ProfileVisibility {
    static func apply(_ profile: PlayerProfile, relation: FriendRelation) -> PlayerProfile {
        var v: PlayerProfile = profile
        v.relation = relation
        if relation == .you { return v }
        let friend: Bool = relation == .friend
        func nameOnly() {
            v.level = nil; v.badges = []; v.companyCount = nil; v.companies = nil; v.gameWeek = nil; v.tradesCompleted = nil; v.lastSeen = nil
        }
        if relation == .blocked { nameOnly(); return v }
        switch profile.privacy {
        case .everyone:
            if !friend { v.companies = nil }
        case .friends:
            if !friend { v.companyCount = nil; v.companies = nil; v.tradesCompleted = nil }
        case .onlyMe:
            nameOnly()
        }
        return v
    }

    static func showsBoardFigure(_ privacy: PrivacyLevel) -> Bool { privacy != .onlyMe }
}

enum BoardProfiles {
    static func privacy(playerID id: String) -> PrivacyLevel {
        OnlineDirectoryCache.players.first { (p: PlayerProfile) -> Bool in p.id == id }?.privacy ?? .everyone
    }
}
