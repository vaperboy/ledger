import GameCore

public struct Building: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var owner: OwnerRef
    public var kind: BuildingKind
    public var plot: Plot
    public var floors: Int
    public var luxury: Int
    public var extraRooms: Int
    public var buildCost: Double
    public var condition: Double
    public var insured: Bool
    public var use: BuildingUse

    public init(id: Int, owner: OwnerRef, kind: BuildingKind, plot: Plot, floors: Int, luxury: Int = 1, extraRooms: Int = 0, buildCost: Double, condition: Double = 100, insured: Bool = false, use: BuildingUse = .empty) {
        self.id = id
        self.owner = owner
        self.kind = kind
        self.plot = plot
        self.floors = floors
        self.luxury = luxury
        self.extraRooms = extraRooms
        self.buildCost = buildCost
        self.condition = condition
        self.insured = insured
        self.use = use
    }

    public var assetRef: AssetRef { AssetRef(kind: .building, id: id) }

    public func capacity(tuning: PropertyTuning = .bundled) -> Int {
        plot.scaled(tuning.spec(for: kind).capacity.capacity(floors: floors, extraRooms: extraRooms), kind, tuning: tuning)
    }

    public func capacityUnit(tuning: PropertyTuning = .bundled) -> CapacityUnit {
        tuning.spec(for: kind).capacity.unit
    }

    public var isEmpty: Bool { use == .empty }

    public mutating func setUse(_ newUse: BuildingUse, tuning: PropertyTuning = .bundled) -> Bool {
        guard BuildingUse.isAllowed(newUse, for: kind, tuning: tuning) else { return false }
        use = newUse
        return true
    }
}
