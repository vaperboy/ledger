import GameCore

public enum ReferenceSubject: Hashable, Codable, Sendable {
    case good(GoodID)
    case kind(ListingKind)
}
