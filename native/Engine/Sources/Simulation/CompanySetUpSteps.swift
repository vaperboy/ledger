import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct SetUpStep: Equatable, Sendable, Identifiable {
    public enum Kind: String, Equatable, Sendable { case place, equipment, sell, goods, team, other }
    public var id: String
    public var kind: Kind
    public var needed = true
    public var done: Bool
    public var cost: Double = 0
    public var names: [String] = []
    public var equipmentID: String? = nil
    public var squareMetres: Double = 0
    public var monthlyRent: Double = 0
}

public struct StartLoanOffer: Equatable, Sendable {
    public var amount: Double
    public var monthlyPayment: Double
    public var months: Int
    public var annualRate: Double
    public var totalBack: Double { monthlyPayment * Double(months) }
}

public struct CompanySetUp: Equatable, Sendable {
    public var companyID: Int
    public var steps: [SetUpStep]
    public var guided: Bool
    public var cash: Double
    public var monthlyRent: Double
    public var monthlyLoan: Double
    public var offer: StartLoanOffer?
    public var grant: Double?
    public var needed: [SetUpStep] { steps.filter(\.needed) }
    public var doneCount: Int { needed.filter(\.done).count }
    public var next: SetUpStep? { needed.first { !$0.done } }
    public var canOpen: Bool { next == nil }
    public func isBlocked(_ step: SetUpStep) -> Bool {
        step.kind == .goods && needed.contains { $0.kind == .sell && !$0.done }
    }
}

public extension GameEngine {
    func companySetUp(companyID: Int) -> CompanySetUp? {
        readMemo.value(stateStamp, "companySetUp|\(companyID)") { companySetUpFresh(companyID: companyID) }
    }

    private func companySetUpFresh(companyID: Int) -> CompanySetUp? {
        guard let co = state.company(companyID), co.status == .setup, let bd = data.catalog[co.type] else { return nil }
        let w = World(state: state, data: data)
        let items = OpeningChecklist.items(co, bd, w)
        let premises = state.premises(of: co)
        let laterPapers = OpeningChecklist.premisesPapers(co, bd, w)
        var steps: [SetUpStep] = []

        let place = items.first { $0.id == "prem" }
        if let place {
            let missingPapers = laterPapers.filter { co.value(CompanyKey.documents)[$0]["st"].string != "ok" }
            var cost = missingPapers.reduce(0) { $0 + Documents.cost($1, company: co, bd, w) }
            if !place.isDone { cost += standardPlaceCost(co, bd, w) ?? place.cost }
            steps.append(SetUpStep(id: "place", kind: .place, done: place.isDone && missingPapers.isEmpty, cost: cost,
                                   squareMetres: premises.squareMetres, monthlyRent: premises.rentPerM2Year * premises.squareMetres / 12))
        }

        let gear = items.filter { $0.id.hasPrefix("eq:") || $0.id == "line" }
        if !gear.isEmpty {
            let missing = gear.filter { !$0.isDone }
            steps.append(SetUpStep(id: "equipment", kind: .equipment, done: missing.isEmpty, cost: missing.reduce(0) { $0 + $1.cost },
                                   names: gear.map(\.title), equipmentID: missing.first { $0.id.hasPrefix("eq:") }.map { String($0.id.dropFirst(3)) }))
        }

        let choices = salesItemChoices(companyID: companyID)
        if !choices.isEmpty {
            let offered = choices.filter(\.isOffered)
            steps.append(SetUpStep(id: "sell", kind: .sell, done: !offered.isEmpty, names: (offered.isEmpty ? choices : offered).map(\.name)))
        }

        if let stock = items.first(where: { $0.id == "stock" }) {
            steps.append(SetUpStep(id: "goods", kind: .goods, done: stock.isDone, cost: stock.cost))
        }

        for item in items where !item.id.hasPrefix("eq:") && !["prem", "line", "stock", "team"].contains(item.id) {
            if item.id.hasPrefix("doc:") {
                let doc = String(item.id.dropFirst(4))
                if item.isDone || (place != nil && laterPapers.contains(doc)) { continue }
            }
            steps.append(SetUpStep(id: item.id, kind: .other, done: item.isDone, cost: item.cost, names: [item.title]))
        }

        if let team = items.first(where: { $0.id == "team" }) {
            let need = CompanySetup.minimumTeam(co, bd)
            let count = need?.count ?? 0
            if count > 0 {
                let role = need.flatMap { data.catalog.tables.roles[$0.role]?.name } ?? ""
                steps.append(SetUpStep(id: "team", kind: .team, done: team.isDone, names: [role]))
            } else if place != nil {
                steps.append(SetUpStep(id: "team", kind: .team, needed: false, done: false))
            }
        }

        let first = LifeStories.firstCompanyID(state) == companyID
        let loan = state.loans(onAssetsOf: companyID).reduce(0.0) { $0 + $1.monthlyPayment }
            + state.loans.filter { $0.name == OpeningLoan.label }.reduce(0.0) { $0 + $1.monthlyPayment }
        var out = CompanySetUp(companyID: companyID, steps: steps, guided: first, cash: state.cash,
                               monthlyRent: premises.rentPerM2Year * premises.squareMetres / 12, monthlyLoan: loan, offer: nil, grant: nil)
        if first {
            out.offer = startLoanOffer(remaining: out.needed.filter { !$0.done }.reduce(0) { $0 + $1.cost })
            out.grant = startGrantCap
        }
        return out
    }

    private func standardPlaceCost(_ co: Company, _ bd: Trade, _ w: World) -> Double? {
        let costs = CompanySetup.listings(for: co, bd, w).compactMap { l in CompanySetup.premisesTerms(co, l, catalog: w.catalog, world: w).map { $0.deposit + $0.fitOut } }
        return costs.isEmpty ? nil : costs[min(2, costs.count - 1)]
    }

    private var firstSavings: Double { state.rest[StateKey.startingStory]?["own"].double ?? state.cash }

    var startGrantCap: Double { StartGrant.roundUp(firstSavings * data.balance.firstYear.startGrantCapShare) }

    private func startLoanOffer(remaining: Double) -> StartLoanOffer? {
        guard remaining > state.cash else { return nil }
        let keep = firstSavings * data.balance.firstYear.startKeepShare
        let room = LifeStories.loanCap(savings: firstSavings, data: data) - (state.rest[StateKey.startingStory]?["loan"].double ?? 0)
        let amount = min(StartGrant.roundUp(keep - (state.cash - remaining)), room.rounded(.down))
        guard amount > 0 else { return nil }
        let months = OpeningLoan.months
        return StartLoanOffer(amount: amount, monthlyPayment: Banking.payment(principal: amount, margin: OpeningLoan.margin, months: Double(months), state: state),
                              months: months, annualRate: state.economy.policyRate + OpeningLoan.margin)
    }

    @discardableResult
    mutating func takeStartLoan(companyID: Int) -> Bool {
        guard let offer = companySetUp(companyID: companyID)?.offer else { return false }
        update { s, _, _ in
            OpeningLoan.open(&s, companyID: companyID, amount: offer.amount)
            let borrowed = s.rest[StateKey.startingStory]?["loan"].double ?? 0
            s.rest[StateKey.startingStory]?["loan"] = .number(borrowed + offer.amount)
        }
        return true
    }

    @discardableResult
    mutating func openDoors(companyID: Int) -> OpeningChecklist.OpenResult {
        guard let setUp = companySetUp(companyID: companyID), setUp.canOpen else { return .missing }
        let first = setUp.guided
        var result = OpeningChecklist.OpenResult.missing
        update { s, data, context in
            guard let i = s.companyIndex(companyID) else { return }
            result = OpeningChecklist.open(&s, companyIndex: i, data: data)
            if result == .ok && first { LifeStories.payStartGrant(&s, companyID: companyID, data: data, context: context) }
        }
        if result == .ok { settleTutorial() }
        return result
    }
}

public extension GameEngine {
    var awaitsFirstOpening: Bool {
        let live = state.companies.filter { $0.status.isLive }
        return !live.isEmpty && live.allSatisfy { $0.status == .setup && $0.openedWeek == nil }
    }

    func setUpReminder(companyID: Int) -> (detail: String, button: String)? {
        guard let setUp = companySetUp(companyID: companyID) else { return nil }
        guard let next = setUp.next else { return ("Everything is ready. Open the doors.", "Open the doors") }
        let missing: [String] = setUp.needed.filter { !$0.done }.map { step in
            switch step.kind {
            case .place: return step.squareMetres > 0 ? "the fire check of your room" : "a place"
            case .equipment: return "equipment"
            case .sell: return "something to sell"
            case .goods: return "the first goods"
            case .team: return "a worker"
            case .other: return step.names.first?.lowercased() ?? "one more thing"
            }
        }
        let list = missing.count > 1 ? missing.dropLast().joined(separator: ", ") + " and " + (missing.last ?? "") : missing.first ?? ""
        let button: String
        switch next.kind {
        case .place: button = next.squareMetres > 0 ? "Pay the fire check" : "Find a place"
        case .equipment: button = "Buy equipment"
        case .sell: button = "Choose what to sell"
        case .goods: button = "Order goods"
        case .team: button = "Hire"
        case .other: button = "Continue"
        }
        return ("Still to do: \(list).", button)
    }
}
