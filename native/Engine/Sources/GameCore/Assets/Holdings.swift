public struct Holdings: Equatable, Sendable {
    public private(set) var records: [HoldingRecord] = []
    private var positions: [AssetRef: Int] = [:]
    private var usersByBusiness: [Int: [Int]] = [:]
    private var positionsByOwner: [OwnerRef: [Int]] = [:]

    public init() {}

    public init(records: [HoldingRecord]) {
        self.records = records
        reindex()
    }

    public var isEmpty: Bool { records.isEmpty }

    public func record(_ ref: AssetRef) -> HoldingRecord? {
        positions[ref].map { records[$0] }
    }

    public func contains(_ ref: AssetRef) -> Bool {
        positions[ref] != nil
    }

    func ownedRecords(by owner: OwnerRef) -> [HoldingRecord] {
        (positionsByOwner[owner] ?? []).map { records[$0] }
    }

    func usedRecords(by businessID: Int) -> [HoldingRecord] {
        (usersByBusiness[businessID] ?? []).map { records[$0] }
    }

    public mutating func add(_ record: HoldingRecord) throws {
        guard !contains(record.ref) else { throw HoldingsError.alreadyHeld(record.ref) }
        records.append(record)
        positions[record.ref] = records.count - 1
        positionsByOwner[record.owner, default: []].append(records.count - 1)
        if let business = record.usedBy { usersByBusiness[business, default: []].append(records.count - 1) }
    }

    @discardableResult
    public mutating func remove(_ ref: AssetRef) throws -> HoldingRecord {
        guard let index = positions[ref] else { throw HoldingsError.unknownAsset(ref) }
        let removed = records.remove(at: index)
        reindex()
        return removed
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
        guard let index = positions[ref] else { throw HoldingsError.unknownAsset(ref) }
        let before = records[index].usedBy
        let owner = records[index].owner
        change(&records[index])
        if records[index].usedBy != before || records[index].owner != owner { reindex() }
    }

    private mutating func reindex() {
        positions.removeAll(keepingCapacity: true)
        usersByBusiness.removeAll(keepingCapacity: true)
        positionsByOwner.removeAll(keepingCapacity: true)
        for (i, r) in records.enumerated() {
            positions[r.ref] = i
            positionsByOwner[r.owner, default: []].append(i)
            if let business = r.usedBy { usersByBusiness[business, default: []].append(i) }
        }
    }
}
