import Foundation
import GameCore
import Finance
import PlayerMarket

public enum MachinePayment: String, Sendable { case cash, finance, lease }

public struct MachineQuote: Equatable, Sendable {
    public var price: Double
    public var downPayment: Double
    public var loanAmount: Double
    public var financeMonthly: Double
    public var leaseMonthly: Double
    public var termMonths: Int
    public var buyout: Double
    public var financeRefusal: String?
    public var leaseRefusal: String?

    public init(price: Double, downPayment: Double, loanAmount: Double, financeMonthly: Double, leaseMonthly: Double, termMonths: Int, buyout: Double,
                financeRefusal: String?, leaseRefusal: String?) {
        self.price = price
        self.downPayment = downPayment
        self.loanAmount = loanAmount
        self.financeMonthly = financeMonthly
        self.leaseMonthly = leaseMonthly
        self.termMonths = termMonths
        self.buyout = buyout
        self.financeRefusal = financeRefusal
        self.leaseRefusal = leaseRefusal
    }
}

enum MachineFinanceRules {
    static let financeTermMonths = 36
    static let financeSpread = 0.01
    static let minimumLoanShare = 0.05
}

extension GameState {
    func machineQuote(listingID: Int) -> MachineQuote? {
        guard let listing = marketWorld.market.listing(listingID), listing.kind == .equipmentOrVehicle, listing.quantity == 1,
              let ref = listing.assets.first, listing.seller != playerOwner else { return nil }
        let price = listing.unitPrice
        let loan = (price * LoanSecurityRule.lendingShare / 1000).rounded(.down) * 1000
        let margin = Banking.creditMargin(credit) - 0.012 + MachineFinanceRules.financeSpread
        let monthly = loan > 0 ? Banking.payment(principal: loan, margin: margin, months: Double(MachineFinanceRules.financeTermMonths), state: self) : 0
        let isVehicle = ref.kind == .vehicle
        let leaseMonthly = MachineLeases.monthly(price: price, isVehicle: isVehicle)
        var financeRefusal: String?
        if let late = TaxBills.blockedReason(self) { financeRefusal = late }
        else if Banking.lendingPaused(self) { financeRefusal = Banking.loanBanText }
        else if Banking.creditBand(credit) == "E" { financeRefusal = "The bank will not lend to you at your credit." }
        else if loan < price * MachineFinanceRules.minimumLoanShare || loan <= 0 { financeRefusal = "This machine is too cheap to finance." }
        var leaseRefusal: String?
        if let late = TaxBills.blockedReason(self) { leaseRefusal = late }
        else if Banking.lendingPaused(self) { leaseRefusal = Banking.loanBanText }
        else if Banking.creditBand(credit) == "E" { leaseRefusal = "The lessor will not lease to you at your credit." }
        return MachineQuote(price: price, downPayment: price - loan, loanAmount: loan, financeMonthly: monthly, leaseMonthly: leaseMonthly,
                            termMonths: MachineFinanceRules.financeTermMonths, buyout: jsRound(price * MachineLeases.buyoutShare),
                            financeRefusal: financeRefusal, leaseRefusal: leaseRefusal)
    }

    mutating func buyMachine(listingID: Int, payment: MachinePayment, world: inout MarketWorld, catalog: MarketCatalog) -> Result<Void, MarketError> {
        guard payment != .cash else {
            return marketBuy(listingID: listingID, buyer: playerOwner, quantity: nil, buyerCountryCode: homeCountryCode, world: &world, catalog: catalog)
        }
        guard let quote = machineQuote(listingID: listingID), let listing = world.market.listing(listingID), let boughtRef = listing.assets.first else { return .failure(.listingNotFound) }
        if payment == .finance, let why = quote.financeRefusal { return .failure(.financing(why)) }
        if payment == .lease, let why = quote.leaseRefusal { return .failure(.financing(why)) }
        let backup = self
        let backupWorld = world
        let name = machineName(boughtRef, fallback: "machine")
        let loanID: Int?
        switch payment {
        case .finance:
            loanID = drawMachineLoan(amount: quote.loanAmount, months: quote.termMonths, name: name)
        case .lease:
            Payments.playerReceives(&self, quote.price, label: "Lessor pays the seller: \(name)")
            loanID = nil
        case .cash:
            loanID = nil
        }
        switch marketBuy(listingID: listingID, buyer: playerOwner, quantity: nil, buyerCountryCode: homeCountryCode, world: &world, catalog: catalog) {
        case .failure(let error):
            self = backup
            world = backupWorld
            return .failure(error)
        case .success:
            if let loanID {
                secureLoan(loanID, on: boughtRef)
                if lendableRoom(on: boughtRef) + securedBalance(on: boughtRef) < quote.loanAmount - 0.5 {
                    self = backup
                    world = backupWorld
                    return .failure(.financing("The machine is not worth enough to secure that loan."))
                }
            } else {
                markLeased(boughtRef, quote: quote, name: name)
                Payments.playerPays(&self, quote.leaseMonthly, label: "Machine lease, first month: \(name)")
            }
            return .success(())
        }
    }

    private func machineName(_ ref: AssetRef, fallback: String) -> String {
        guard let detail = holdings.record(ref)?.detail else { return fallback }
        return detail["name"]?.string ?? detail["nm"]?.string ?? fallback
    }

    private mutating func drawMachineLoan(amount: Double, months: Int, name: String) -> Int {
        var loan = Loan(raw: [:])
        loan.id = makeID()
        loan.kind = "secured"
        loan.name = "Machine finance: \(name)"
        loan.balance = amount
        loan.originalAmount = amount
        loan.margin = Banking.creditMargin(credit) - 0.012 + MachineFinanceRules.financeSpread
        loan.termMonths = months
        loan.startWeek = week
        loan.monthlyPayment = Banking.payment(principal: amount, margin: loan.margin, months: Double(months), state: self)
        loans.append(loan)
        Payments.playerReceives(&self, amount, label: "Machine finance drawn: \(name)")
        return loan.id
    }

    private mutating func markLeased(_ ref: AssetRef, quote: MachineQuote, name: String) {
        setBuildingDetail(ref, MachineLeaseDetail.monthly, .number(quote.leaseMonthly))
        setBuildingDetail(ref, MachineLeaseDetail.endWeek, .number(Double(week + LeaseTerms.weeks(months: quote.termMonths))))
        setBuildingDetail(ref, MachineLeaseDetail.price, .number(quote.price))
        setBuildingDetail(ref, MachineLeaseDetail.name, .string(name))
    }
}

extension GameEngine {
    public func machineQuote(listingID: Int) -> MachineQuote? { state.machineQuote(listingID: listingID) }

    @discardableResult
    public mutating func buyMachineFromMarket(listingID: Int, payment: MachinePayment) -> MarketActionResult {
        if let refusal = consumeServerApproval(listingID: listingID) { return refusal }
        return holdingBigPurchaseDuringGrace(refused: .refused(GraceRules.bigPurchaseRefusal)) { engine in
            var result = MarketActionResult.done(listingID: listingID)
            engine.update { s, d, _ in
                let catalog = MarketCatalog(state: s, data: d)
                var world = s.marketWorld
                s.ensureComputerPlayers(world: &world, catalog: catalog)
                if case .failure(let error) = s.buyMachine(listingID: listingID, payment: payment, world: &world, catalog: catalog) { result = .refused(error.refusalText) }
                s.marketWorld = world
            }
            return result
        }
    }

    @discardableResult
    public mutating func buyOutLeasedMachine(_ ref: AssetRef) -> Bool {
        var ok = false
        update { s, _, _ in ok = MachineLeases.buyOut(&s, ref) }
        return ok
    }

    @discardableResult
    public mutating func giveBackLeasedMachine(_ ref: AssetRef) -> Bool {
        var ok = false
        update { s, _, _ in ok = MachineLeases.giveBack(&s, ref) }
        return ok
    }
}
