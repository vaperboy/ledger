import Foundation
import GameCore
import Businesses
import Events

public struct NextDayPromise: Equatable, Sendable {
    public enum Kind: String, Equatable, Sendable { case payday, bills, loan, tax, delivery, decision, monthEnd }

    public var kind: Kind
    public var text: String

    public init(kind: Kind, text: String) {
        self.kind = kind
        self.text = text
    }
}

public extension GameEngine {
    func nextDayPromise() -> NextDayPromise? {
        guard !state.isGameOver else { return nil }
        let rolls: Bool = state.day >= 6
        let week: Int = rolls ? state.week + 1 : state.week
        let day: Int = rolls ? 0 : state.day + 1
        let due: [Obligation] = financeOverview().upcoming.filter { (o: Obligation) -> Bool in o.daysAway == 1 }
        if let p = paymentPromise(due, kind: .payroll) { return p }
        if let p = paymentPromise(due, kind: .bills) { return p }
        if let p = paymentPromise(due, kind: .loan) { return p }
        if let p = paymentPromise(due, kind: .tax) { return p }
        if weekdayRuns(week: week) {
            if let p = deliveryPromise() { return p }
            if let p = decisionPromise(week: week, day: day) { return p }
        }
        if GameCalendar.isMonthEnd(week: week, day: day) { return NextDayPromise(kind: .monthEnd, text: "the month ends") }
        return nil
    }

    private func weekdayRuns(week: Int) -> Bool {
        guard let from = state.rest[StateKey.weekWorkedOutUntil], !from.isNull else { return true }
        return week >= from.int
    }

    private func paymentPromise(_ due: [Obligation], kind: ObligationKind) -> NextDayPromise? {
        let rows: [Obligation] = due.filter { (o: Obligation) -> Bool in o.kind == kind }
        let total: Double = rows.reduce(0) { $0 + $1.amount }
        guard total > 1 else { return nil }
        if kind != .tax, data.balance.firstYear.noOverdraftActive(state), total > state.cash { return nil }
        let amount: String = homeCurrency.amount(Self.roughly(total))
        switch kind {
        case .payroll: return NextDayPromise(kind: .payday, text: "payday, about \(amount)")
        case .bills: return NextDayPromise(kind: .bills, text: "rent and supplier bills, about \(amount)")
        case .loan: return NextDayPromise(kind: .loan, text: "your loan payment, about \(amount)")
        case .tax: return NextDayPromise(kind: .tax, text: "your tax bill is due, about \(amount)")
        }
    }

    private func deliveryPromise() -> NextDayPromise? {
        let rows: [MarketDeliveryRow] = marketDeliveries().filter { (r: MarketDeliveryRow) -> Bool in r.daysLeft <= 1 }
        guard let first = rows.first else { return nil }
        if rows.count > 1 { return NextDayPromise(kind: .delivery, text: "\(rows.count) deliveries arrive") }
        let text: String = first.quantity > 1 ? "\(first.quantity) \(first.title) arrive" : "\(first.title) arrives"
        return NextDayPromise(kind: .delivery, text: text)
    }

    private func decisionPromise(week: Int, day: Int) -> NextDayPromise? {
        guard day == Self.decisionExpiryDay else { return nil }
        let held: Bool = Headquarters.rightHand(state) != nil
        let closing: [Message] = state.pendingEvents.map(\.message).filter { (m: Message) -> Bool in
            guard m.isOwnerAddressed, let expires = m.expiresWeek else { return false }
            return week >= expires + (held && m.int("rh") == 0 ? 1 : 0)
        }.sorted { (a: Message, b: Message) -> Bool in a.id < b.id }
        guard let first = closing.first else { return nil }
        return NextDayPromise(kind: .decision, text: "this choice closes: \(first.title)")
    }

    static var decisionExpiryDay: Int { 3 }

    static func roughly(_ value: Double) -> Double {
        guard value >= 100 else { return value.rounded() }
        let step: Double = pow(10, (log10(value)).rounded(.down) - 1)
        return (value / step).rounded() * step
    }
}
