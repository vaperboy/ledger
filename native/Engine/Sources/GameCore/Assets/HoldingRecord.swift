public struct HoldingRecord: Equatable, Sendable {
    public var ref: AssetRef
    public var owner: OwnerRef
    public var usedBy: Int?
    public var detail: [String: JSONValue]

    public init(ref: AssetRef, owner: OwnerRef, usedBy: Int? = nil, detail: [String: JSONValue] = [:]) {
        self.ref = ref
        self.owner = owner
        self.usedBy = usedBy
        self.detail = detail
    }

    public var isIdle: Bool { usedBy == nil }
}
