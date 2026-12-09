public struct Holdings: Equatable, Sendable {
    public private(set) var records: [HoldingRecord] = []

    public init() {}

    public init(records: [HoldingRecord]) {
        self.records = records
    }

    public var isEmpty: Bool { records.isEmpty }

    public func record(_ ref: AssetRef) -> HoldingRecord? {
        records.first { $0.ref == ref }
    }

    public func contains(_ ref: AssetRef) -> Bool {
        record(ref) != nil
    }

    public mutating func add(_ record: HoldingRecord) throws {
        guard !contains(record.ref) else { throw HoldingsError.alreadyHeld(record.ref) }
        records.append(record)
    }

    @discardableResult
    public mutating func remove(_ ref: AssetRef) throws -> HoldingRecord {
        guard let index = records.firstIndex(where: { $0.ref == ref }) else { throw HoldingsError.unknownAsset(ref) }
        return records.remove(at: index)
    }

    public mutating func transfer(_ ref: AssetRef, to owner: OwnerRef) throws {
        try update(ref) {
            $0.owner = owner
            $0.usedBy = nil
        }
    }

    public mutating func assign(_ ref: AssetRef, toBusiness businessID: Int) throws {
        try update(ref) { $0.usedBy = businessID }
    }

    public mutating func unassign(_ ref: AssetRef) throws {
        try update(ref) { $0.usedBy = nil }
    }

    public mutating func setDetail(_ ref: AssetRef, _ detail: [String: JSONValue]) throws {
        try update(ref) { $0.detail = detail }
    }

    private mutating func update(_ ref: AssetRef, _ change: (inout HoldingRecord) -> Void) throws {
        guard let index = records.firstIndex(where: { $0.ref == ref }) else { throw HoldingsError.unknownAsset(ref) }
        change(&records[index])
    }
}
