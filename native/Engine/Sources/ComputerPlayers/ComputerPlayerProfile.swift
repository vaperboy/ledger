import GameCore

public struct ComputerPlayerProfile: Equatable, Codable, Sendable, Identifiable {
    public var id: String
    public var homeCountryCode: String
    public var roles: [ComputerPlayerRole]
    public var temperament: Temperament

    public init(id: String, homeCountryCode: String, roles: [ComputerPlayerRole], temperament: Temperament) {
        self.id = id
        self.homeCountryCode = homeCountryCode
        self.roles = roles
        self.temperament = temperament
    }

    public var owner: OwnerRef { .player(id) }

    public func has(_ role: ComputerPlayerRole) -> Bool { roles.contains(role) }
}
