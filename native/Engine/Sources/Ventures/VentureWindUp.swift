import GameCore

public struct VentureAssetSale: Equatable, Sendable {
    public var asset: AssetRef
    public var buyer: OwnerRef
    public var price: Double

    public init(asset: AssetRef, buyer: OwnerRef, price: Double) {
        self.asset = asset
        self.buyer = buyer
        self.price = price
    }
}

public struct VentureInKindAssignment: Equatable, Sendable {
    public var asset: AssetRef
    public var to: OwnerRef
    public var value: Double

    public init(asset: AssetRef, to: OwnerRef, value: Double) {
        self.asset = asset
        self.to = to
        self.value = value
    }
}

public enum VentureWindUp {
    public static func settle(venture: Venture, sales: [VentureAssetSale], inKind: [VentureInKindAssignment]) -> Result<VentureOutcome, VentureError> {
        guard venture.status == .windingUp else { return .failure(.notWindingUp) }
        let listed = sales.map(\.asset) + inKind.map(\.asset)
        guard Set(listed).count == listed.count else { return .failure(.duplicateSettlementAsset) }
        guard Set(listed) == Set(venture.holdings.map(\.ref)) else { return .failure(.assetsNotAccountedFor) }
        guard inKind.allSatisfy({ venture.capTable.shares(of: $0.to) > 0 && $0.value >= 0 }), sales.allSatisfy({ $0.price >= 0 && $0.buyer != venture.owner }) else { return .failure(.invalidAmount) }

        var effects: [VentureEffect] = []
        var cashCents = VentureCents.cents(venture.cash)
        for sale in sales {
            let cents = VentureCents.cents(sale.price)
            cashCents += cents
            effects.append(.money(VentureMove(from: sale.buyer, to: venture.owner, amount: VentureCents.amount(cents), category: .assetSale)))
            effects.append(.assetsTransferred(VentureAssetTransfer(assets: [sale.asset], from: venture.owner, to: sale.buyer)))
        }

        let debtCents = VentureCents.cents(venture.debts)
        let paidDebt = min(debtCents, cashCents)
        if paidDebt > 0 {
            effects.append(.money(VentureMove(from: venture.owner, to: nil, amount: VentureCents.amount(paidDebt), category: .debtPayment)))
        }
        cashCents -= paidDebt
        let unpaid = debtCents - paidDebt
        if unpaid > 0, let board = venture.board {
            effects.append(.notice(VentureNotice(recipient: board, venture: venture.id, kind: .debtsUnpaid, amount: VentureCents.amount(unpaid))))
        }

        var inKindCents: [OwnerRef: Int] = [:]
        for assignment in inKind {
            inKindCents[assignment.to, default: 0] += VentureCents.cents(assignment.value)
            effects.append(.assetsTransferred(VentureAssetTransfer(assets: [assignment.asset], from: venture.owner, to: assignment.to)))
        }

        let holders = venture.capTable.holdings
        let pool = cashCents + inKindCents.values.reduce(0, +)
        let entitlements = VentureCents.split(total: pool, weights: holders.map(\.shares))
        var payouts: [(OwnerRef, Int)] = []
        for (holder, entitlement) in zip(holders, entitlements) {
            payouts.append((holder.owner, entitlement - (inKindCents[holder.owner] ?? 0)))
        }
        for (owner, cents) in payouts where cents < 0 {
            effects.append(.money(VentureMove(from: owner, to: venture.owner, amount: VentureCents.amount(-cents), category: .windUpPayout)))
        }
        for (owner, cents) in payouts where cents > 0 {
            effects.append(.money(VentureMove(from: venture.owner, to: owner, amount: VentureCents.amount(cents), category: .windUpPayout)))
        }
        effects += VentureDecisions.notifyHolders(of: venture, kind: .closed, amount: nil)

        var closed = venture
        closed.cash = 0
        closed.debts = VentureCents.amount(unpaid)
        closed.holdings = []
        closed.capTable = VentureCapTable()
        closed.status = .closed
        return .success(VentureOutcome(venture: closed, effects: effects))
    }
}
