import Foundation
import GameCore
import Employees
import Finance
import Businesses

public struct FirstRunQuote: Equatable, Sendable {
    public var savings: Double
    public var loan: Double
    public var loanCap: Double
    public var monthlyPayment: Double
    public var grant: Double
    public var cashAfter: Double
    public var refusal: String?
    public var monthly: MonthlyFixedCostEstimate?
    public var isAffordable: Bool { refusal == nil }
    public var paidFromSavings: Double { max(0, savings - cashAfter) }
}

public extension GameEngine {
    func firstRunQuote(tradeID: String, cityID: String, size: Double?, pick: NewCompanyPlan.Pick?, choices: SetupChoices) -> FirstRunQuote? {
        guard LifeStories.firstRunPending(state) else { return nil }
        let savings: Double = state.rest[StateKey.startingStory]?["own"].double ?? state.cash
        let cap: Double = LifeStories.loanCap(savings: savings, data: data)
        var next: GameState = state
        guard var assembly = LifeStories.assemble(&next, data: data, context: context, tradeID: tradeID, cityID: cityID, name: "", savings: savings, size: size, pick: pick, choices: choices) else { return nil }
        if pick?.buy == true || pick?.place != nil, assembly.premises != .ok {
            return FirstRunQuote(savings: savings, loan: assembly.loan, loanCap: cap, monthlyPayment: 0, grant: 0, cashAfter: Payments.liquid(next),
                                 refusal: ContractRefusal.premisesUnavailable.message)
        }
        if assembly.loan > cap {
            let cur = homeCurrency
            return FirstRunQuote(savings: savings, loan: assembly.loan, loanCap: cap, monthlyPayment: 0, grant: 0, cashAfter: Payments.liquid(next),
                                 refusal: "The bank lends at most \(cur.amount(cap)) to a new business and this setup needs \(cur.amount(assembly.loan)). You are \(cur.amount(assembly.loan - cap)) short. Rent instead, or choose a smaller place, less stock or a smaller size.")
        }
        LifeStories.finance(&next, assembly: &assembly, data: data, context: context, savings: savings)
        return FirstRunQuote(savings: savings, loan: assembly.loan, loanCap: cap, monthlyPayment: assembly.monthly, grant: assembly.grant, cashAfter: Payments.liquid(next), refusal: nil,
                             monthly: monthlyCosts(next, companyID: assembly.companyID, loanPayment: assembly.monthly))
    }

    private func monthlyCosts(_ s: GameState, companyID: Int, loanPayment: Double) -> MonthlyFixedCostEstimate? {
        guard let co = s.company(companyID), let bd = data.catalog[co.type] else { return nil }
        let w = World(state: s, data: data)
        let perMonth = 52.0 / 12
        let members = s.payrollMembers(of: co)
        let lines: [FinanceLine] = [
            FinanceLine(id: "rent", label: "Rent", amount: s.totalWeeklyRent(of: co) * perMonth),
            FinanceLine(id: "running", label: "Running costs", amount: CompanyCosts.fixedOverhead(co, bd, w) * perMonth),
            FinanceLine(id: "accounting", label: "Filings and bookkeeping", amount: CompanyCosts.filings(co, w) * perMonth),
            FinanceLine(id: "wages", label: "Wages", amount: context.weeklyPayroll(co, s) * perMonth),
            FinanceLine(id: "premises", label: "Premises payments",
                        amount: s.paymentContracts.filter { $0.companyID == companyID && $0.isOpen }.reduce(0) { $0 + $1.dailyPayment } * Double(MortgageTerms.daysPerMonth)),
            FinanceLine(id: "loan", label: "Opening loan repayment", amount: loanPayment),
        ].filter { $0.amount > 0 }
        return MonthlyFixedCostEstimate(lines: lines, total: lines.reduce(0) { $0 + $1.amount }, staffCount: members.count)
    }
}
