import GameCore
import PlayerMarket

enum SellerPolicy {
    static func run(_ context: inout PlanContext) {
        guard context.has(.goodsSeller) || context.has(.producer) else { return }
        let missingInCountry = Set(context.market.missingEssentialGoods)
        for info in goodsToConsider(context) {
            let target = context.targetUnits(for: info)
            let hasOffer = (context.offeredQuantity[info.good] ?? 0) > 0
            let free = context.sellableUnits(of: info.good)
            if !hasOffer && free > 0 {
                let price = PriceSetting.fair(reference: info.referencePrice, temperament: context.temperament, jitter: context.jitter())
                let reason: ComputerPlayerReason = info.isEssential
                    ? (missingInCountry.contains(info.good) ? .essentialGoodMissingInCountry : .essentialGoodOffer)
                    : .stockForSale
                context.listGoods(info.good, quantity: min(free, target), unitPrice: price, reason: reason)
            }
            let leftover = context.sellableUnits(of: info.good)
            if leftover > max(1, target / 2) {
                let rival = context.market.lowestRivalPrice(for: info.good, excluding: context.owner)
                let price = PriceSetting.undercut(reference: info.referencePrice, rivalLowest: rival, temperament: context.temperament, jitter: context.jitter())
                context.listGoods(info.good, quantity: leftover, unitPrice: price, reason: .surplusUndercut)
            }
        }
    }

    private static func goodsToConsider(_ context: PlanContext) -> [GoodMarketInfo] {
        context.market.sortedGoods.filter { info in
            info.isEssential || context.sellableUnits(of: info.good) > 0
        }
    }
}
