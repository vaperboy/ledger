public enum AssetKind: String, Codable, Sendable, CaseIterable {
    case plot, building, equipment, vehicle, stockLot, employmentContract
}

public struct AssetRef: Hashable, Codable, Sendable {
    public var kind: AssetKind
    public var id: Int
    public init(kind: AssetKind, id: Int) {
        self.kind = kind
        self.id = id
    }
}

public enum OwnerRef: Hashable, Codable, Sendable {
    case player(String)
    case venture(Int)
}
