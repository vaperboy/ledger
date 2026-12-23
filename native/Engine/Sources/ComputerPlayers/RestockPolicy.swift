import GameCore
import PlayerMarket

enum RestockPolicy {
    static let importCeiling = 1.5

    static func run(_ context: inout PlanContext) {
        guard context.has(.goodsSeller) || context.has(.producer) else { return }
        for info in goodsToStock(context) {
            let need = context.targetUnits(for: info) - context.onHandUnits(of: info.good)
            guard need > 0 else { continue }
            if context.has(.producer), let recipe = context.recipe(for: info.good) {
                restockByProduction(recipe, need: need, info: info, in: &context)
            } else {
                buyBelowReference(info.good, quantity: need, reason: .restockBelowReference, in: &context)
            }
        }
    }

    private static func goodsToStock(_ context: PlanContext) -> [GoodMarketInfo] {
        context.market.sortedGoods.filter { info in
            info.isEssential || (context.has(.producer) && context.recipe(for: info.good) != nil && info.weeklyDemand > 0)
        }
    }

    private static func restockByProduction(_ recipe: ProducerRecipe, need: Int, info: GoodMarketInfo, in context: inout PlanContext) {
        let wanted = (need + recipe.outputPerBatch - 1) / recipe.outputPerBatch
        let batches = min(wanted, affordableBatches(recipe, in: context))
        if batches > 0 {
            for input in recipe.inputs {
                context.freeStock[input.good, default: 0] -= input.quantity * batches
            }
            context.cashLeft -= recipe.overheadCostPerBatch * Double(batches)
            context.incoming[recipe.output, default: 0] += batches * recipe.outputPerBatch
            context.add(.startProduction(output: recipe.output, batches: batches), .producedForStock)
        }
        let remainingBatches = wanted - batches
        guard remainingBatches > 0 else { return }
        let boughtInputs = buyMissingInputs(recipe, batches: remainingBatches, in: &context)
        if !boughtInputs && batches == 0 {
            buyBelowReference(info.good, quantity: need, reason: .restockBelowReference, in: &context)
        }
    }

    private static func affordableBatches(_ recipe: ProducerRecipe, in context: PlanContext) -> Int {
        var limit = Int.max
        for input in recipe.inputs where input.quantity > 0 {
            limit = min(limit, (context.freeStock[input.good] ?? 0) / input.quantity)
        }
        if recipe.overheadCostPerBatch > 0 {
            limit = min(limit, Int(context.spendableCash / recipe.overheadCostPerBatch))
        }
        return limit == Int.max ? 0 : max(0, limit)
    }

    private static func buyMissingInputs(_ recipe: ProducerRecipe, batches: Int, in context: inout PlanContext) -> Bool {
        var bought = false
        for input in recipe.inputs {
            let missing = input.quantity * batches - (context.freeStock[input.good] ?? 0) - (context.incoming[input.good] ?? 0)
            guard missing > 0 else { continue }
            if buyBelowReference(input.good, quantity: missing, reason: .restockInput, in: &context) { bought = true }
        }
        return bought
    }

    @discardableResult
    static func buyBelowReference(_ good: GoodID, quantity: Int, reason: ComputerPlayerReason, in context: inout PlanContext) -> Bool {
        guard let info = context.market.goods[good] else { return false }
        let ceiling = info.referencePrice * (reason == .restockInput ? max(importCeiling, context.temperament.restockCeiling) : context.temperament.restockCeiling)
        let candidates = context.market.liveListings
            .filter { $0.kind == .goods && $0.good == good && $0.seller != context.owner && $0.unitPrice <= ceiling }
            .sorted { ($0.unitPrice, $0.id) < ($1.unitPrice, $1.id) }
        var remaining = quantity
        var boughtAny = false
        for listing in candidates where remaining > 0 {
            let available = listing.quantity - (context.boughtQuantity[listing.id] ?? 0)
            let affordable = Int(context.spendableCash / listing.unitPrice)
            let amount = min(remaining, available, affordable)
            guard amount > 0 else { continue }
            context.boughtQuantity[listing.id, default: 0] += amount
            context.cashLeft -= CentRounding.cents(listing.unitPrice * Double(amount))
            context.incoming[good, default: 0] += amount
            context.add(.buyListing(listingID: listing.id, quantity: amount), reason)
            remaining -= amount
            boughtAny = true
        }
        return boughtAny
    }
}
