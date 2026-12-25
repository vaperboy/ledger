import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Investments
import Property

public struct MoneyWay: Equatable, Sendable, Identifiable {
    public enum Kind: Equatable, Sendable { case sellBuilding, letBuilding, sellMachine, sellVehicle, sellStock, stopMarketing, sellInvestments }
    public enum Target: Equatable, Sendable {
        case building(Int)
        case company(Int)
        case marketing(Int)
        case marketplace
        case investments
    }

    public var id: String
    public var kind: Kind
    public var name: String
    public var amount: Double
    public var target: Target
    public var building: BuildingKind?
}

public struct MoneySale: Equatable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var value: Double
    public var raises: Double
}

public struct MoneyLoanEase: Equatable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var offer: Banking.EaseOffer
}

public struct MoneyTrouble: Equatable, Sendable {
    public var shortage: Double
    public var weeksLeft: Int?
    public var graceWeeks: Int
    public var deadlineWeek: Int?
    public var sellingDown: Bool
    public var lastWeek: Bool
    public var ways: [MoneyWay]
    public var sellFirst: [MoneySale]
    public var loans: [MoneyLoanEase]
}

public extension GameEngine {
    var moneyTroubleUnseen: Bool { state.gameOver == nil && MoneyWarning.unseen(state) && moneyTroubleOpen }

    var moneyTroubleOpen: Bool {
        if debtStanding.phase != .fine { return true }
        return MoneyWarning.recentWeek(state) != nil && netWorth.total < homeCurrency.scaledPrice(10000)
    }

    mutating func markMoneyTroubleSeen() { update { s, _, _ in MoneyWarning.markSeen(&s) } }

    func loanEaseOffer(loanID: Int) -> Result<Banking.EaseOffer, Banking.EaseRefusal> {
        if contractStatus(loanID) != nil { return .failure(.noLoan) }
        return Banking.easeOffer(loanID: loanID, state: state, context: context)
    }

    @discardableResult
    mutating func easeLoanPayments(loanID: Int) -> Result<Banking.EaseOffer, Banking.EaseRefusal> {
        guard contractStatus(loanID) == nil else { return .failure(.noLoan) }
        var result: Result<Banking.EaseOffer, Banking.EaseRefusal> = .failure(.noLoan)
        update { s, _, ctx in result = Banking.ease(loanID: loanID, state: &s, context: ctx) }
        return result
    }

    func moneyTrouble() -> MoneyTrouble? {
        guard moneyTroubleOpen else { return nil }
        let standing = debtStanding
        var weeksLeft: Int?
        var until: Int?
        if case .grace(let left, let week) = standing.phase {
            weeksLeft = left
            until = week
        }
        let loans: [MoneyLoanEase] = state.loans.compactMap { l in
            guard case .success(let offer) = loanEaseOffer(loanID: l.id) else { return nil }
            return MoneyLoanEase(id: l.id, name: l.name, offer: offer)
        }
        let sellFirst: [MoneySale] = ForcedSaleCandidates.all(state).prefix(4).enumerated().map { entry in
            MoneySale(id: entry.offset, name: entry.element.name, value: entry.element.value, raises: jsRound(entry.element.value * ForcedSale.priceShare))
        }
        return MoneyTrouble(shortage: max(0, -state.cash), weeksLeft: weeksLeft, graceWeeks: Banking.graceWeeks, deadlineWeek: until,
                            sellingDown: standing.phase == .sellingDown, lastWeek: standing.phase == .fine,
                            ways: moneyWays(), sellFirst: sellFirst, loans: loans)
    }

    func nextPaymentTrouble() -> MoneyTrouble? {
        let short = paymentShortfall()
        guard state.gameOver == nil, short >= 1 else { return nil }
        let loans: [MoneyLoanEase] = state.loans.compactMap { l in
            guard case .success(let offer) = loanEaseOffer(loanID: l.id) else { return nil }
            return MoneyLoanEase(id: l.id, name: l.name, offer: offer)
        }
        return MoneyTrouble(shortage: short, weeksLeft: nil, graceWeeks: Banking.graceWeeks, deadlineWeek: nil,
                            sellingDown: false, lastWeek: false, ways: moneyWays(), sellFirst: [], loans: loans)
    }

    private func moneyWays() -> [MoneyWay] {
        var out: [MoneyWay] = []
        let rules = BuildRules(state: state, data: data)
        let buildings: [Int: Building] = Dictionary(state.buildingsOwned().map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for record in state.holdings.idle(of: state.playerOwner) where !state.isUnderContract(record.ref) {
            let id = record.ref.id
            switch record.ref.kind {
            case .building:
                guard let building = buildings[id] else { continue }
                let read = rules.buildingRead(building, state: state, data: data)
                let place = read.district
                let rent = read.fairRentPerUnit * Double(read.units)
                if read.usage == .empty, read.rentable, rent >= 1 {
                    out.append(MoneyWay(id: "let.\(id)", kind: .letBuilding, name: place, amount: rent, target: .building(id), building: read.kind))
                }
                if record.securityValue >= 1 {
                    out.append(MoneyWay(id: "sell.building.\(id)", kind: .sellBuilding, name: place, amount: record.securityValue, target: .building(id), building: read.kind))
                }
            case .equipment, .vehicle:
                guard record.securityValue >= 1 else { continue }
                let vehicle = record.ref.kind == .vehicle
                out.append(MoneyWay(id: "sell.\(record.ref.kind.rawValue).\(id)", kind: vehicle ? .sellVehicle : .sellMachine,
                                    name: vehicle ? "Unused vehicle" : "Unused machine", amount: record.securityValue, target: .marketplace))
            case .stockLot:
                let value = ForcedSaleCandidates.stockLotValue(record)
                guard value >= 1 else { continue }
                out.append(MoneyWay(id: "sell.stock.\(id)", kind: .sellStock, name: "Unused stock", amount: value, target: .marketplace))
            default:
                continue
            }
        }
        for co in state.companies where co.status.isLive {
            let weekly = co.value("mkt").object.values.reduce(0) { $0 + $1["b"].double }
            guard weekly >= 1 else { continue }
            out.append(MoneyWay(id: "marketing.\(co.id)", kind: .stopMarketing, name: co.name, amount: weekly, target: .marketing(co.id)))
        }
        let invested = bankAccounts().rows.first { $0.kind == .investments }?.balance ?? 0
        if invested >= 1 {
            out.append(MoneyWay(id: "investments", kind: .sellInvestments, name: "Your investments", amount: invested, target: .investments))
        }
        return out.sorted { $0.amount != $1.amount ? $0.amount > $1.amount : $0.id < $1.id }
    }
}
