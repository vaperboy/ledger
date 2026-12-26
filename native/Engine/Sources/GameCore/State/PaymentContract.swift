import Foundation

public enum PaymentContractTuning {
    public static let markup = 0.04
    public static let depositShare = 0.2
    public static let buildTermDays = 130
    public static let longTermDays = 365
    public static let graceDays = 3
    public static let lateFeeShare = 0.01
    public static let lateFeePeriodDays = 7
    public static let creditDropPeriodDays = 30
    public static let settledKept = 40
    public static let lateEventExpiryDays = 14
    public static let plotLegalShare = 0.04
    public static let plotPreparationShare = 0.06
    public static let premisesLegalShare = 0.03
    public static let franchiseSupportShare = 0.2
}

public enum ContractSubject: String, Codable, Sendable, CaseIterable {
    case plot, construction, premises, franchiseSite, expansion, home

    public var termDays: Int {
        switch self {
        case .plot, .construction: return PaymentContractTuning.buildTermDays
        case .premises, .franchiseSite, .expansion, .home: return PaymentContractTuning.longTermDays
        }
    }
}

public enum ContractState: String, Codable, Sendable {
    case active, late, settled
}

public struct ContractCostLine: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var label: String
    public var amount: Double

    public init(_ id: String, _ label: String, _ amount: Double) {
        self.id = id
        self.label = label
        self.amount = amount
    }
}

public struct PaymentContract: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var subject: ContractSubject
    public var title: String
    public var sellerName: String
    public var lines: [ContractCostLine]
    public var cashPrice: Double
    public var contractPrice: Double
    public var deposit: Double
    public var termDays: Int
    public var minimumDaily: Double
    public var dailyPayment: Double
    public var paid: Double
    public var startDay: Int
    public var state: ContractState
    public var overdue: Double
    public var lateFees: Double
    public var missedSince: Int?
    public var lateSince: Int?
    public var collectedDay: Int
    public var paidOnDay: Int?
    public var paidThatDay: Double
    public var assets: [AssetRef]
    public var companyID: Int?
    public var projectID: Int?
    public var workInProgress: Double

    public init(id: Int, subject: ContractSubject, title: String, sellerName: String, lines: [ContractCostLine], startDay: Int, dailyPayment: Double? = nil,
                assets: [AssetRef] = [], companyID: Int? = nil, projectID: Int? = nil, workInProgress: Double = 0, atOnce: Bool = false) {
        let cash = lines.reduce(0) { $0 + $1.amount }
        let price = atOnce ? cash : Self.contractPrice(cashPrice: cash)
        let down = atOnce ? cash : Self.deposit(contractPrice: price)
        let term = subject.termDays
        let least = Self.minimumDaily(contractPrice: price, deposit: down, termDays: term)
        self.id = id
        self.subject = subject
        self.title = title
        self.sellerName = sellerName
        self.lines = lines
        self.cashPrice = cash
        self.contractPrice = price
        self.deposit = down
        self.termDays = term
        self.minimumDaily = least
        self.dailyPayment = max(least, (dailyPayment ?? least).rounded(.up))
        self.paid = down
        self.startDay = startDay
        self.state = down >= price ? .settled : .active
        self.overdue = 0
        self.lateFees = 0
        self.collectedDay = startDay
        self.paidThatDay = 0
        self.assets = assets
        self.companyID = companyID
        self.projectID = projectID
        self.workInProgress = workInProgress
    }

    public static func contractPrice(cashPrice: Double) -> Double { jsRound(cashPrice * (1 + PaymentContractTuning.markup)) }
    public static func deposit(contractPrice: Double) -> Double { jsRound(contractPrice * PaymentContractTuning.depositShare) }
    public static func minimumDaily(contractPrice: Double, deposit: Double, termDays: Int) -> Double {
        ((contractPrice - deposit) / Double(max(termDays, 1))).rounded(.up)
    }

    public var isOpen: Bool { state != .settled }
    public var remaining: Double { max(0, contractPrice - paid) }
    public var owedNow: Double { overdue + lateFees }
    public var payoff: Double { remaining + lateFees }
    public var paidShare: Double { contractPrice > 0 ? min(1, paid / contractPrice) : 1 }
    public var daysLeft: Int { isOpen && dailyPayment > 0 ? Int(saturating: (remaining / dailyPayment).rounded(.up)) : 0 }
    public func principal(paid amount: Double) -> Double { contractPrice > 0 ? jsRound(min(amount, contractPrice) * cashPrice / contractPrice) : 0 }
    public var principalOwed: Double { isOpen ? max(0, cashPrice - principal(paid: paid)) : 0 }
}

public extension GameState {
    var contractDay: Int { week * 7 + day }

    var paymentContracts: [PaymentContract] {
        get { (rest[StateKey.paymentContracts] ?? .null).decoded(as: [PaymentContract].self) ?? [] }
        set {
            let settled = newValue.filter { !$0.isOpen }.suffix(PaymentContractTuning.settledKept).map(\.id)
            let kept = newValue.filter { $0.isOpen || settled.contains($0.id) }
            rest[StateKey.paymentContracts] = kept.isEmpty ? nil : JSONValue(encoding: kept)
        }
    }

    func paymentContract(_ id: Int) -> PaymentContract? { paymentContracts.first { $0.id == id } }

    func contractSignature(_ id: Int) -> String? { rest[StateKey.contractSignatures]?[String(id)].string }

    mutating func storeContractSignature(_ signature: String, contractID: Int) {
        let kept = Set(paymentContracts.map { String($0.id) } + loans.map { String($0.id) } + [String(contractID)])
        var all = (rest[StateKey.contractSignatures]?.object ?? [:]).filter { kept.contains($0.key) }
        all[String(contractID)] = .string(signature)
        rest[StateKey.contractSignatures] = .object(all)
    }

    mutating func storeContract(_ contract: PaymentContract) {
        var all = paymentContracts
        if let i = all.firstIndex(where: { $0.id == contract.id }) { all[i] = contract } else { all.append(contract) }
        paymentContracts = all
    }

    var hasLateContract: Bool { paymentContracts.contains { $0.state == .late } }

    func openContracts(on ref: AssetRef) -> [PaymentContract] { paymentContracts.filter { $0.isOpen && $0.assets.contains(ref) } }

    func openContracts(ofBusiness businessID: Int) -> [PaymentContract] {
        let premises = holdings.used(by: businessID).map(\.ref)
        return paymentContracts.filter { c in c.isOpen && (c.companyID == businessID || c.assets.contains { premises.contains($0) }) }
    }

    func isFrozen(_ ref: AssetRef) -> Bool { openContracts(on: ref).contains { $0.state == .late } }

    func isUnderContract(_ ref: AssetRef) -> Bool { !openContracts(on: ref).isEmpty }

    var contractDebt: Double { paymentContracts.reduce(0) { $0 + $1.principalOwed + ($1.isOpen ? $1.lateFees : 0) } }

    func contractDebt(ofBusiness businessID: Int) -> Double {
        openContracts(ofBusiness: businessID).reduce(0) { $0 + $1.principalOwed + $1.lateFees }
    }

    var contractWorkInProgress: Double { paymentContracts.reduce(0) { $0 + $1.workInProgress } }

    mutating func finishContractWork(projectID: Int, replacing old: AssetRef?, with new: AssetRef?) {
        var all = paymentContracts
        guard !all.isEmpty else { return }
        for i in all.indices {
            if all[i].projectID == projectID { all[i].workInProgress = 0 }
            if let old, let new { all[i].assets = all[i].assets.map { $0 == old ? new : $0 } }
        }
        paymentContracts = all
    }
}
