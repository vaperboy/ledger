import Foundation
import GameCore

struct PlayerIdentity: Equatable, Sendable, Identifiable {
    enum Face: Equatable, Sendable {
        case profile(PlayerProfile)
        case named(String)
        case seeded(colour: Int, seed: String, look: String?)
    }

    var id: String
    var name: String
    var isYou: Bool
    var face: Face
    var lookCode: String?
    var online = false
    var worthText: String?
    var rank: Int?
    var subline: String?

    var shownName: String { isYou ? "You" : name }

    init(profile p: PlayerProfile, online: Bool = false, worthText: String? = nil, rank: Int? = nil, subline: String? = nil) {
        id = p.id
        name = p.displayName
        isYou = p.relation == .you
        face = .profile(p)
        lookCode = p.avatarLook
        self.online = online
        self.worthText = worthText
        self.rank = rank
        self.subline = subline
    }

    init(id: String, name: String, isYou: Bool, face: Face? = nil, lookCode: String? = nil, worthText: String? = nil, rank: Int? = nil, subline: String? = nil) {
        self.id = id
        self.name = name
        self.isYou = isYou
        self.face = face ?? .named(name)
        self.lookCode = lookCode
        self.worthText = worthText
        self.rank = rank
        self.subline = subline
    }

    init(owner o: PlayerCompetitor.Owner) {
        self.init(id: o.id, name: o.displayName, isYou: false,
                  face: .seeded(colour: o.avatarColour, seed: o.displayName, look: o.avatarLook), lookCode: o.avatarLook)
    }
}
