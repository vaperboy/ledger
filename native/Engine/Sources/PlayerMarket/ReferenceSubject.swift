import GameCore

public enum ReferenceSubject: Hashable, Codable, Sendable {
    case good(GoodID)
    case model(String)
    case kind(ListingKind)

    public var serverKey: String {
        switch self {
        case .good(let good): "good:\(good.rawValue)"
        case .model(let key): "model:\(key)"
        case .kind(let kind): "kind:\(kind.rawValue)"
        }
    }
}
