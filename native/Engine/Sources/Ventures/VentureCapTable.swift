import GameCore

public struct VentureHolding: Equatable, Codable, Sendable {
    public var owner: OwnerRef
    public var shares: Int

    public init(owner: OwnerRef, shares: Int) {
        self.owner = owner
        self.shares = shares
    }
}

public struct VentureCapTable: Equatable, Codable, Sendable {
    public private(set) var holdings: [VentureHolding]

    public init(holdings: [VentureHolding] = []) {
        self.holdings = holdings.filter { $0.shares > 0 }
    }

    public var totalShares: Int { holdings.reduce(0) { $0 + $1.shares } }

    public func shares(of owner: OwnerRef) -> Int {
        holdings.first { $0.owner == owner }?.shares ?? 0
    }

    public func fraction(of owner: OwnerRef) -> Double {
        let total = totalShares
        return total > 0 ? Double(shares(of: owner)) / Double(total) : 0
    }

    public var largestHolder: OwnerRef? {
        var best: VentureHolding?
        for holding in holdings where holding.shares > (best?.shares ?? 0) { best = holding }
        return best?.owner
    }

    public mutating func add(_ shares: Int, to owner: OwnerRef) {
        guard shares > 0 else { return }
        if let index = holdings.firstIndex(where: { $0.owner == owner }) {
            holdings[index].shares += shares
        } else {
            holdings.append(VentureHolding(owner: owner, shares: shares))
        }
    }

    @discardableResult
    public mutating func remove(_ shares: Int, from owner: OwnerRef) -> Bool {
        guard shares > 0, let index = holdings.firstIndex(where: { $0.owner == owner }), holdings[index].shares >= shares else { return false }
        holdings[index].shares -= shares
        if holdings[index].shares == 0 { holdings.remove(at: index) }
        return true
    }
}
