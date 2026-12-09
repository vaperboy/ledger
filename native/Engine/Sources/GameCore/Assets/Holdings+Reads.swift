extension Holdings {
    public func held(by owner: OwnerRef) -> [HoldingRecord] {
        records.filter { $0.owner == owner }
    }

    public func held(by owner: OwnerRef, kind: AssetKind) -> [HoldingRecord] {
        records.filter { $0.owner == owner && $0.ref.kind == kind }
    }

    public func used(by businessID: Int) -> [HoldingRecord] {
        records.filter { $0.usedBy == businessID }
    }

    public func used(by businessID: Int, kind: AssetKind) -> [HoldingRecord] {
        records.filter { $0.usedBy == businessID && $0.ref.kind == kind }
    }

    public func idle(of owner: OwnerRef) -> [HoldingRecord] {
        records.filter { $0.owner == owner && $0.isIdle }
    }

    public func idle(of owner: OwnerRef, kind: AssetKind) -> [HoldingRecord] {
        records.filter { $0.owner == owner && $0.isIdle && $0.ref.kind == kind }
    }

    public func assetValue(of owner: OwnerRef, valuation: (HoldingRecord) -> Double) -> Double {
        held(by: owner).reduce(0) { $0 + valuation($1) }
    }

    public func netWorth(of owner: OwnerRef, cash: Double, debts: Double, valuation: (HoldingRecord) -> Double) -> Double {
        assetValue(of: owner, valuation: valuation) + cash - debts
    }
}
