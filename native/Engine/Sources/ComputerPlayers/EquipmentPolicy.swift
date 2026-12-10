import PlayerMarket

enum EquipmentPolicy {
    static func run(_ context: inout PlanContext) {
        guard context.has(.equipmentDealer) else { return }
        let items = context.holdings.equipment.sorted { ($0.asset.kind.rawValue, $0.asset.id) < ($1.asset.kind.rawValue, $1.asset.id) }
        for item in items where item.isIdle && !context.listedAssets.contains(item.asset) {
            guard let reference = context.market.reference(forAsset: item.asset, kind: .equipmentOrVehicle) else { continue }
            let price = PriceSetting.nudged(value: item.value, reference: reference, temperament: context.temperament, jitter: context.jitter())
            context.listedAssets.insert(item.asset)
            context.add(.listEquipment(asset: item.asset, unitPrice: price), .equipmentForSale)
        }
    }
}
