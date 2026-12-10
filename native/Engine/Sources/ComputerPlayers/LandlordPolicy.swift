import PlayerMarket

enum LandlordPolicy {
    static func run(_ context: inout PlanContext) {
        guard context.has(.landlord) else { return }
        evictAfterEvictionRights(&context)
        listEmptyBuildings(&context)
    }

    private static func evictAfterEvictionRights(_ context: inout PlanContext) {
        let leases = context.holdings.leases
            .filter { $0.landlord == context.owner && $0.canBeEvicted }
            .sorted { $0.id < $1.id }
        for lease in leases {
            context.add(.evictTenant(leaseID: lease.id), .evictionRightsReached)
        }
    }

    private static func listEmptyBuildings(_ context: inout PlanContext) {
        let buildings = context.holdings.buildings.sorted { $0.asset.id < $1.asset.id }
        for building in buildings where building.occupancy == .empty && !context.listedAssets.contains(building.asset) {
            guard let reference = context.market.reference(forAsset: building.asset, kind: .buildingForRent) else { continue }
            let rent = PriceSetting.nudged(value: building.estimatedMonthlyRent, reference: reference, temperament: context.temperament, jitter: context.jitter())
            context.listedAssets.insert(building.asset)
            context.add(.listBuildingForRent(asset: building.asset, monthlyRent: rent, termMonths: context.temperament.leaseTermMonths), .emptyBuildingToLet)
        }
    }
}
