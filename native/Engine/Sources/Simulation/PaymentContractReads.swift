import Foundation
import GameCore
import Finance
import Businesses

public enum ContractRefusal: Error, Equatable, Sendable {
    case lateContract
    case assetFrozen
    case unpaidContract
    case notEnoughCash
    case graceHold
    case belowMinimumDaily
    case noSuchContract
    case alreadySettled
    case nothingToPay
    case listedForSale
    case notAgreed
    case levelLocked
    case premisesUnavailable
    case refused(String)
    case build(BuildRefusal)
    case abroad(Abroad.Failure)
    case company(CompanySetup.StartError)

    public var message: String {
        switch self {
        case .lateContract: return "A contract payment is late. Pay what is overdue before signing a new contract."
        case .assetFrozen: return "A payment on this is late. It is frozen until you pay what is overdue."
        case .unpaidContract: return "This is still being paid for. Pay the contract off in full before selling it."
        case .notEnoughCash: return "Not enough money in your account."
        case .graceHold: return GraceRules.bigPurchaseRefusal
        case .belowMinimumDaily: return "The daily payment cannot be lower than the minimum."
        case .noSuchContract: return "That contract does not exist."
        case .alreadySettled: return "That contract is already paid off."
        case .nothingToPay: return "There is nothing to pay."
        case .listedForSale: return "It is listed for sale. Withdraw the listing first."
        case .notAgreed: return "Agree the franchise terms first."
        case .levelLocked: return "This is not open at your level yet."
        case .premisesUnavailable: return "These premises are not available on these terms."
        case .refused(let why): return why
        case .build(let why): return why.message
        case .abroad(let why):
            switch why {
            case .brandTooWeak: return "The brand is not strong enough to go abroad yet."
            case .banned(let reason): return reason
            case .cannotStart(let e): return ContractRefusal.company(e).message
            default: return "You cannot expand there."
            }
        case .company(let why):
            switch why {
            case .notEnoughCash: return "Not enough money in your account."
            case .banned(let reason): return reason
            default: return "You cannot start this business here."
            }
        }
    }
}

public enum ContractFinancing: String, Hashable, Sendable, CaseIterable {
    case sellerContract, bankMortgage
}

public struct ContractQuote: Equatable, Sendable {
    public var subject: ContractSubject
    public var financing: ContractFinancing
    public var title: String
    public var sellerName: String
    public var lines: [ContractCostLine]
    public var cashPrice: Double
    public var contractPrice: Double
    public var deposit: Double
    public var termDays: Int
    public var minimumDaily: Double
    public var paidNow: [ContractCostLine]
    public var buildDays: Int?
    public var capacity: Int?
    public var capacityUnit: String?
    public var crew: Int?
    public var signBlock: ContractRefusal?

    public var markup: Double { contractPrice - cashPrice }
    public var dueAtSigning: Double { deposit + paidNow.reduce(0) { $0 + $1.amount } }
}

public struct FoundingOrder: Hashable, Sendable {
    public var tradeID: String
    public var cityID: String
    public var size: Double?
    public var name: String?
    public var pick: NewCompanyPlan.Pick
    public var choices: SetupChoices

    public init(tradeID: String, cityID: String, size: Double?, name: String?, pick: NewCompanyPlan.Pick, choices: SetupChoices = SetupChoices()) {
        self.tradeID = tradeID; self.cityID = cityID; self.size = size; self.name = name; self.pick = pick; self.choices = choices
    }

    func financed(_ financing: ContractFinancing) -> FoundingOrder {
        var out = self
        out.pick.buy = true
        out.pick.financing = financing
        return out
    }
}

public struct FoundingSigned: Equatable {
    public var outcome: NewCompanyOutcome
    public var contractID: Int
}

public struct ContractStatus: Equatable, Sendable, Identifiable {
    public var id: Int
    public var subject: ContractSubject
    public var financing: ContractFinancing
    public var title: String
    public var sellerName: String
    public var lines: [ContractCostLine]
    public var contractPrice: Double
    public var deposit: Double
    public var termDays: Int
    public var startDay: Int
    public var paid: Double
    public var remaining: Double
    public var percentPaid: Double
    public var daysLeft: Int
    public var minimumDaily: Double
    public var dailyPayment: Double
    public var overdue: Double
    public var lateFees: Double
    public var payoff: Double
    public var state: ContractState
    public var frozenReason: ContractRefusal?

    init(_ c: PaymentContract) {
        id = c.id
        subject = c.subject
        financing = .sellerContract
        title = c.title
        sellerName = c.sellerName
        lines = c.lines
        contractPrice = c.contractPrice
        deposit = c.deposit
        termDays = c.termDays
        startDay = c.startDay
        paid = c.paid
        remaining = c.remaining
        percentPaid = c.paidShare * 100
        daysLeft = c.daysLeft
        minimumDaily = c.minimumDaily
        dailyPayment = c.dailyPayment
        overdue = c.overdue
        lateFees = c.lateFees
        payoff = c.payoff
        state = c.state
        frozenReason = c.state == .late ? .assetFrozen : nil
    }

    init?(mortgage l: Loan, state s: GameState, context: FinanceContext) {
        guard let original = l.raw["orig"]?.double, let down = l.raw["dep"]?.double else { return nil }
        let inst = Banking.instalment(of: l, state: s, context: context)
        id = l.id
        subject = .premises
        financing = .bankMortgage
        title = l.name
        sellerName = "Bank"
        lines = [ContractCostLine("property", "Premises", original + down)]
        contractPrice = jsRound(original + down)
        deposit = jsRound(down)
        termDays = l.termMonths * MortgageTerms.daysPerMonth
        startDay = l.startWeek * 7
        paid = jsRound(max(0, original - l.balance) + down)
        remaining = l.balance
        percentPaid = contractPrice > 0 ? min(100, paid / contractPrice * 100) : 100
        daysLeft = inst.monthsLeft * MortgageTerms.daysPerMonth
        minimumDaily = (inst.payment / Double(MortgageTerms.daysPerMonth)).rounded(.up)
        dailyPayment = minimumDaily
        overdue = 0
        lateFees = 0
        payoff = l.balance + Banking.accruedInterest(of: l, state: s, context: context)
        state = .active
        frozenReason = nil
    }
}

enum MortgageTerms {
    static let daysPerMonth = 30
    static let months = 180
}

public extension GameEngine {
    var contractStatuses: [ContractStatus] {
        state.paymentContracts.map { ContractStatus($0) } + state.loans.compactMap { ContractStatus(mortgage: $0, state: state, context: context) }
    }

    func contractStatus(_ id: Int) -> ContractStatus? { contractStatuses.first { $0.id == id } }

    var newContractRefusal: ContractRefusal? { state.hasLateContract ? .lateContract : taxBlock }

    func frozenReason(_ asset: AssetRef) -> ContractRefusal? { state.isFrozen(asset) ? .assetFrozen : nil }

    func frozenReason(companyID: Int) -> ContractRefusal? {
        state.openContracts(ofBusiness: companyID).contains { $0.state == .late } ? .assetFrozen : nil
    }

    mutating func storeContractSignature(_ signature: String, contractID: Int) {
        update { s, _, _ in s.storeContractSignature(signature, contractID: contractID) }
    }

    @discardableResult
    mutating func payContract(_ id: Int, amount: Double) -> Result<Double, ContractRefusal> {
        var outcome = ContractPayments.Outcome.noContract
        update { s, _, _ in outcome = ContractPayments.pay(&s, contractID: id, amount: amount) }
        return Self.result(outcome)
    }

    @discardableResult
    mutating func payContractInFull(_ id: Int) -> Result<Double, ContractRefusal> {
        var outcome = ContractPayments.Outcome.noContract
        update { s, _, _ in outcome = ContractPayments.payInFull(&s, contractID: id) }
        return Self.result(outcome)
    }

    @discardableResult
    mutating func setContractDailyPayment(_ id: Int, amount: Double) -> ContractRefusal? {
        guard let c = state.paymentContract(id) else { return .noSuchContract }
        guard c.isOpen else { return .alreadySettled }
        var done = false
        update { s, _, _ in done = ContractPayments.setDailyPayment(&s, contractID: id, amount: amount) }
        return done ? nil : .belowMinimumDaily
    }

    private static func result(_ outcome: ContractPayments.Outcome) -> Result<Double, ContractRefusal> {
        switch outcome {
        case .paid(let amount): return .success(amount)
        case .notEnoughCash: return .failure(.notEnoughCash)
        case .noContract: return .failure(.noSuchContract)
        case .alreadySettled: return .failure(.alreadySettled)
        case .nothingToPay: return .failure(.nothingToPay)
        }
    }
}
