import GameCore
import Property
import PlayerMarket

public struct StockLot: Equatable, Sendable {
    public var good: GoodID
    public var quantity: Int
    public var unitCost: Double

    public init(good: GoodID, quantity: Int, unitCost: Double) {
        self.good = good
        self.quantity = quantity
        self.unitCost = unitCost
    }
}

public struct OwnedEquipment: Equatable, Sendable {
    public var asset: AssetRef
    public var value: Double
    public var isIdle: Bool

    public init(asset: AssetRef, value: Double, isIdle: Bool = true) {
        self.asset = asset
        self.value = value
        self.isIdle = isIdle
    }
}

public enum BuildingOccupancy: String, Codable, Sendable {
    case empty, leased, ownUse
}

public struct OwnedBuilding: Equatable, Sendable {
    public var asset: AssetRef
    public var kind: BuildingKind
    public var estimatedMonthlyRent: Double
    public var occupancy: BuildingOccupancy

    public init(asset: AssetRef, kind: BuildingKind, estimatedMonthlyRent: Double, occupancy: BuildingOccupancy) {
        self.asset = asset
        self.kind = kind
        self.estimatedMonthlyRent = estimatedMonthlyRent
        self.occupancy = occupancy
    }
}

public struct RunningBusiness: Equatable, Sendable {
    public var id: Int
    public var price: Double
    public var marketPrice: Double
    public var costFloor: Double

    public init(id: Int, price: Double, marketPrice: Double, costFloor: Double) {
        self.id = id
        self.price = price
        self.marketPrice = marketPrice
        self.costFloor = costFloor
    }
}

public struct ComputerPlayerHoldings: Equatable, Sendable {
    public var cash: Double
    public var stockLots: [StockLot]
    public var equipment: [OwnedEquipment]
    public var buildings: [OwnedBuilding]
    public var businesses: [RunningBusiness]
    public var leases: [Lease]
    public var incoming: [GoodID: Int]
    public var premisesWanted: Bool

    public init(cash: Double, stockLots: [StockLot] = [], equipment: [OwnedEquipment] = [], buildings: [OwnedBuilding] = [], businesses: [RunningBusiness] = [], leases: [Lease] = [], incoming: [GoodID: Int] = [:], premisesWanted: Bool = false) {
        self.cash = cash
        self.stockLots = stockLots
        self.equipment = equipment
        self.buildings = buildings
        self.businesses = businesses
        self.leases = leases
        self.incoming = incoming
        self.premisesWanted = premisesWanted
    }
}
