import Foundation
import GameCore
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
        if assembly.loan > cap {
            let cur = homeCurrency
            return FirstRunQuote(savings: savings, loan: assembly.loan, loanCap: cap, monthlyPayment: 0, grant: 0, cashAfter: Payments.liquid(next),
                                 refusal: "The bank lends at most \(cur.amount(cap)) to a new business and this setup needs \(cur.amount(assembly.loan)). Choose a smaller place, less stock or a smaller size.")
        }
        LifeStories.finance(&next, assembly: &assembly, data: data, context: context, savings: savings)
        return FirstRunQuote(savings: savings, loan: assembly.loan, loanCap: cap, monthlyPayment: assembly.monthly, grant: assembly.grant, cashAfter: Payments.liquid(next), refusal: nil)
    }
}
