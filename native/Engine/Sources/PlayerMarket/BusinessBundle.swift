import GameCore

public struct BusinessShare: Equatable, Codable, Sendable {
    public var companyID: Int
    public var percent: Int

    public init(companyID: Int, percent: Int) {
        self.companyID = companyID
        self.percent = percent
    }
}

public struct BusinessBundle: Equatable, Codable, Sendable {
    public var buildings: [AssetRef]
    public var equipment: [AssetRef]
    public var staffContracts: [AssetRef]
    public var leaseIDs: [Int]
    public var loanIDs: [Int]
    public var share: BusinessShare?

    public init(buildings: [AssetRef] = [], equipment: [AssetRef] = [], staffContracts: [AssetRef] = [], leaseIDs: [Int] = [], loanIDs: [Int] = [], share: BusinessShare? = nil) {
        self.buildings = buildings
        self.equipment = equipment
        self.staffContracts = staffContracts
        self.leaseIDs = leaseIDs
        self.loanIDs = loanIDs
        self.share = share
    }

    public var movingAssets: [AssetRef] { buildings + equipment + staffContracts }

    public static func share(companyID: Int, percent: Int) -> BusinessBundle {
        BusinessBundle(share: BusinessShare(companyID: companyID, percent: percent))
    }
}
