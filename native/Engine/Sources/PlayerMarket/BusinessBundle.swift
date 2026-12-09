import GameCore

public struct BusinessBundle: Equatable, Codable, Sendable {
    public var buildings: [AssetRef]
    public var equipment: [AssetRef]
    public var staffContracts: [AssetRef]
    public var leaseIDs: [Int]
    public var loanIDs: [Int]

    public init(buildings: [AssetRef] = [], equipment: [AssetRef] = [], staffContracts: [AssetRef] = [], leaseIDs: [Int] = [], loanIDs: [Int] = []) {
        self.buildings = buildings
        self.equipment = equipment
        self.staffContracts = staffContracts
        self.leaseIDs = leaseIDs
        self.loanIDs = loanIDs
    }

    public var movingAssets: [AssetRef] { buildings + equipment + staffContracts }
}
