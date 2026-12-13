public enum LoanSecurityRule {
    public static let lendingShare = 0.7
    public static let securableKinds: [AssetKind] = [.building, .equipment, .vehicle]
}

extension HoldingRecord {
    public var isSecurable: Bool {
        guard LoanSecurityRule.securableKinds.contains(ref.kind) else { return false }
        return detail["stock"] == nil && !isLeased && securityValue > 0
    }

    public var securityValue: Double {
        switch ref.kind {
        case .building: return (detail["value"]?.double ?? 0).finiteOrZero
        case .equipment: return (detail["mbv"]?.double ?? 0).finiteOrZero
        case .vehicle: return (detail["bv"]?.double ?? 0).finiteOrZero
        default: return 0
        }
    }

    public var isInsured: Bool { detail["insured"]?.bool ?? false }

    public var meetsSecurityConditions: Bool { ref.kind != .building || isInsured }
}

extension GameState {
    public var securableHoldings: [HoldingRecord] {
        holdings.held(by: playerOwner).filter(\.isSecurable)
    }

    public func securedBalance(on ref: AssetRef) -> Double {
        loans.filter { $0.security == ref }.reduce(0) { $0 + $1.balance }
    }

    public func lendableRoom(on ref: AssetRef) -> Double {
        guard let record = holdings.record(ref), record.owner == playerOwner, record.isSecurable, record.meetsSecurityConditions else { return 0 }
        return max(0, record.securityValue * LoanSecurityRule.lendingShare - securedBalance(on: ref))
    }

    public var totalLendableRoom: Double {
        securableHoldings.reduce(0) { $0 + lendableRoom(on: $1.ref) }
    }
}

extension GameState {
    public func loans(onAssetsOf businessID: Int) -> [Loan] {
        loans.filter { loan in loan.int("pb") == businessID || loan.security.flatMap { holdings.record($0)?.usedBy } == businessID }
    }

    public func debt(onAssetsOf businessID: Int) -> Double {
        loans(onAssetsOf: businessID).reduce(0) { $0 + $1.balance }
    }
}

extension GameState {
    public mutating func secureLoan(_ loanID: Int, on ref: AssetRef) {
        guard let i = loans.firstIndex(where: { $0.id == loanID }) else { return }
        loans[i].security = ref
    }
}

extension GameState {
    public func canDropInsurance(on ref: AssetRef) -> Bool {
        securedBalance(on: ref) < 1
    }

    @discardableResult
    public mutating func setInsurance(on ref: AssetRef, insured: Bool) -> Bool {
        guard let record = holdings.record(ref), record.owner == playerOwner else { return false }
        guard insured || canDropInsurance(on: ref) else { return false }
        var detail = record.detail
        detail["insured"] = .bool(insured)
        return (try? holdings.setDetail(ref, detail)) != nil
    }
}
