public struct CityChange: Codable, Equatable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable {
        case opened, closed, taken, sold, forSale, freed, building, popup, centre, restoring, restored
    }

    public var placeID: String
    public var kind: Kind
    public var address: String
    public var distance: Int
    public var at: Double
    public var company: String?
    public var trade: String?
    public var owner: String?

    public var id: String { "\(placeID).\(kind.rawValue)" }

    public var line: String {
        switch kind {
        case .opened: return "\(company ?? owner ?? "A company") opened at \(address)"
        case .closed: return "A company closed at \(address)"
        case .taken: return "\(owner ?? "Someone") took \(address)"
        case .sold: return "\(address) was sold"
        case .forSale: return "\(address) is for sale"
        case .freed: return "\(address) is free"
        case .building: return "Work at \(address)"
        case .popup: return "A pop-up at \(address)"
        case .centre: return "A shopping centre at \(address)"
        case .restoring: return "Restoring work at \(address)"
        case .restored: return "\(address) is restored"
        }
    }

    public static func short(_ changes: [CityChange], limit: Int = 5) -> [CityChange] {
        var seen: Set<String> = []
        return changes.sorted { ($0.distance, -$0.at, $0.id) < ($1.distance, -$1.at, $1.id) }
            .filter { seen.insert($0.placeID).inserted }
            .prefix(max(0, limit)).map { $0 }
    }
}

public struct CityOpeningNear: Codable, Equatable, Sendable, Identifiable {
    public var placeID: String
    public var address: String
    public var company: String
    public var trade: String?
    public var owner: String?
    public var openedAt: Double
    public var visited: Bool
    public var gift: String?
    public var endsAt: Double? = nil

    public var id: String { placeID }
}

public struct CityRivalry: Codable, Equatable, Sendable, Identifiable {
    public enum Status: String, Codable, Sendable {
        case asked, running, done, declined
    }

    public var id: String
    public var status: Status
    public var trade: String
    public var mine: String
    public var theirs: String
    public var them: String?
    public var myGuests: Int
    public var theirGuests: Int
    public var asked: Bool
    public var endsAt: Double?
    public var won: Bool?
    public var stickerUntil: Double?
    public var askedAt: Double? = nil
    public var myDays: [Int]? = nil
    public var theirDays: [Int]? = nil
    public var myCompany: String? = nil
    public var theirCompany: String? = nil
    public var myPrice: Int? = nil

    public func hasSticker(now: Double) -> Bool { stickerUntil.map { now < $0 } == true }

    public static func stickers(_ rivalries: [CityRivalry], now: Double) -> Set<String> {
        Set(rivalries.filter { $0.hasSticker(now: now) }.map(\.mine))
    }
}
