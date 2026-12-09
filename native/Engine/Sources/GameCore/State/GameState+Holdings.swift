extension GameState {
    public var playerOwner: OwnerRef { .player(player.name) }

    @discardableResult
    public mutating func addHolding(_ kind: AssetKind, owner: OwnerRef, usedBy: Int? = nil, detail: [String: JSONValue] = [:]) -> AssetRef {
        let ref = AssetRef(kind: kind, id: makeID())
        try? holdings.add(HoldingRecord(ref: ref, owner: owner, usedBy: usedBy, detail: detail))
        return ref
    }

    public func playerNetWorth(valuation: (HoldingRecord) -> Double, otherDebts: Double = 0) -> Double {
        let loanDebts = loans.reduce(0) { $0 + $1.balance }
        return holdings.netWorth(of: playerOwner, cash: cash, debts: loanDebts + otherDebts, valuation: valuation)
    }
}
