import GameCore
import PlayerMarket

struct PlanContext {
    let profile: ComputerPlayerProfile
    let holdings: ComputerPlayerHoldings
    let market: CountryMarketView
    let recipes: [ProducerRecipe]
    var random: DeterministicRandom
    var cashLeft: Double
    var freeStock: [GoodID: Int] = [:]
    var offeredQuantity: [GoodID: Int] = [:]
    var incoming: [GoodID: Int]
    var listedAssets: Set<AssetRef> = []
    var boughtQuantity: [Int: Int] = [:]
    var actions: [PlannedAction] = []

    init(profile: ComputerPlayerProfile, holdings: ComputerPlayerHoldings, market: CountryMarketView, recipes: [ProducerRecipe], seed: Int) {
        self.profile = profile
        self.holdings = holdings
        self.market = market
        self.recipes = recipes
        self.cashLeft = holdings.cash
        self.incoming = holdings.incoming
        self.random = DeterministicRandom(seed: StableHash.seed([seed, market.today / 7], text: profile.id))
        for lot in holdings.stockLots where lot.quantity > 0 {
            freeStock[lot.good, default: 0] += lot.quantity
        }
    }

    var today: Int { market.today }
    var owner: OwnerRef { profile.owner }
    var temperament: Temperament { profile.temperament }

    func has(_ role: ComputerPlayerRole) -> Bool { profile.has(role) }

    func recipe(for good: GoodID) -> ProducerRecipe? { recipes.first { $0.output == good } }

    func targetUnits(for info: GoodMarketInfo) -> Int {
        max(1, info.weeklyDemand) * temperament.stockCoverWeeks
    }

    func onHandUnits(of good: GoodID) -> Int {
        (freeStock[good] ?? 0) + (offeredQuantity[good] ?? 0) + (incoming[good] ?? 0)
    }

    func reservedForProduction(_ good: GoodID) -> Int {
        guard has(.producer) else { return 0 }
        return recipes.reduce(0) { total, recipe in
            guard let input = recipe.inputs.first(where: { $0.good == good }),
                  let output = market.goods[recipe.output], recipe.outputPerBatch > 0 else { return total }
            let batches = (targetUnits(for: output) + recipe.outputPerBatch - 1) / recipe.outputPerBatch
            return total + input.quantity * batches
        }
    }

    func sellableUnits(of good: GoodID) -> Int {
        max(0, (freeStock[good] ?? 0) - reservedForProduction(good))
    }

    var spendableCash: Double {
        max(0, cashLeft - holdings.cash * temperament.cashReserveShare)
    }

    mutating func jitter() -> Double { random.range(-0.01, 0.01) }

    mutating func add(_ action: ComputerPlayerAction, _ reason: ComputerPlayerReason) {
        actions.append(PlannedAction(action: action, reason: reason))
    }

    mutating func listGoods(_ good: GoodID, quantity: Int, unitPrice: Double, reason: ComputerPlayerReason) {
        guard quantity > 0 else { return }
        freeStock[good, default: 0] -= quantity
        offeredQuantity[good, default: 0] += quantity
        add(.listGoods(good: good, quantity: quantity, unitPrice: unitPrice), reason)
    }
}
