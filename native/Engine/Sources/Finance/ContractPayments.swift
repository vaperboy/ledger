import Foundation
import GameCore

public enum ContractPayments {
    public static let lateAction = "contractlate"

    public enum Outcome: Equatable, Sendable {
        case paid(Double), notEnoughCash, noContract, alreadySettled, nothingToPay
    }

    public static func payDeposit(_ s: inout GameState, contract c: PaymentContract) {
        book(&s, contract: c, amount: c.deposit, before: 0, label: "Contract deposit: \(c.title)")
    }

    public static func collectDay(_ s: inout GameState) {
        let today = s.contractDay
        let paused = Set(s.companies.filter(\.isHeldForSale).flatMap { s.openContracts(ofBusiness: $0.id).map(\.id) })
        for var c in s.paymentContracts where c.isOpen && c.collectedDay < today {
            c.collectedDay = today
            if paused.contains(c.id) {
                s.storeContract(c)
                continue
            }
            let dueToday = min(c.dailyPayment, max(0, c.remaining - c.overdue))
            let wanted = c.lateFees + c.overdue + dueToday
            let amount = min(wanted, max(0, s.cash.rounded(.down)))
            let fees = min(amount, c.lateFees)
            let arrears = min(amount - fees, c.overdue)
            let current = min(amount - fees - arrears, dueToday)
            let before = c.paid
            c.lateFees -= fees
            c.overdue += dueToday - current - arrears
            c.paid += arrears + current
            if fees + arrears + current > 0 {
                note(&c, amount: fees + arrears + current, today: today)
                book(&s, contract: c, amount: fees + arrears + current, before: before, label: "Contract payment: \(c.title)")
            }
            settle(&s, &c)
            age(&s, &c, today: today)
            s.storeContract(c)
        }
    }

    @discardableResult
    public static func pay(_ s: inout GameState, contractID: Int, amount: Double) -> Outcome {
        guard var c = s.paymentContract(contractID) else { return .noContract }
        guard c.isOpen else { return .alreadySettled }
        guard amount.isFinite else { return .nothingToPay }
        let sum = min(amount.rounded(.up), c.payoff)
        guard sum > 0 else { return .nothingToPay }
        guard s.cash >= sum else { return .notEnoughCash }
        let fees = min(sum, c.lateFees)
        let before = c.paid
        c.lateFees -= fees
        c.paid += sum - fees
        c.overdue = max(0, c.overdue - (sum - fees))
        note(&c, amount: sum, today: s.contractDay)
        book(&s, contract: c, amount: sum, before: before, label: "Contract payment: \(c.title)")
        settle(&s, &c)
        s.storeContract(c)
        return .paid(sum)
    }

    @discardableResult
    public static func payInFull(_ s: inout GameState, contractID: Int) -> Outcome {
        guard let c = s.paymentContract(contractID) else { return .noContract }
        return pay(&s, contractID: contractID, amount: c.payoff)
    }

    public static func setDailyPayment(_ s: inout GameState, contractID: Int, amount: Double) -> Bool {
        guard var c = s.paymentContract(contractID), c.isOpen, amount.isFinite, amount >= c.minimumDaily else { return false }
        c.dailyPayment = amount.rounded(.up)
        s.storeContract(c)
        return true
    }

    public static func answer(_ s: inout GameState, message: Message, option: Int) -> Bool {
        guard option == 0, let c = s.paymentContract(message.value("data")["id"].int), c.isOpen, c.owedNow > 0 else { return true }
        if case .paid = pay(&s, contractID: c.id, amount: c.owedNow) { return true }
        return false
    }

    private static func note(_ c: inout PaymentContract, amount: Double, today: Int) {
        c.paidThatDay = (c.paidOnDay == today ? c.paidThatDay : 0) + amount
        c.paidOnDay = today
    }

    private static func book(_ s: inout GameState, contract c: PaymentContract, amount: Double, before: Double, label: String) {
        guard amount > 0 else { return }
        let cost = max(0, amount - (c.principal(paid: c.paid) - c.principal(paid: before)))
        if let id = c.companyID, s.company(id)?.status.isLive == true {
            Payments.companyPays(&s, companyID: id, amount: amount, category: nil, label: label)
        } else {
            Payments.playerPays(&s, amount, label: label)
        }
        s.stats.interestPaid += cost
    }

    private static func settle(_ s: inout GameState, _ c: inout PaymentContract) {
        guard c.overdue <= 0, c.lateFees <= 0 else { return }
        c.overdue = 0
        c.lateFees = 0
        c.missedSince = nil
        c.lateSince = nil
        c.state = c.remaining <= 0 ? .settled : .active
        closeLateNotices(&s, contractID: c.id)
    }

    private static func age(_ s: inout GameState, _ c: inout PaymentContract, today: Int) {
        guard c.isOpen, c.owedNow > 0 else { return }
        let missed = c.missedSince ?? today
        c.missedSince = missed
        guard let since = c.lateSince else {
            guard today - missed >= PaymentContractTuning.graceDays else { return }
            c.state = .late
            c.lateSince = today
            dropCredit(&s)
            raiseLate(&s, c)
            return
        }
        let days = today - since
        guard days > 0 else { return }
        if days % PaymentContractTuning.lateFeePeriodDays == 0 { c.lateFees += jsRound(c.overdue * PaymentContractTuning.lateFeeShare) }
        if days % PaymentContractTuning.creditDropPeriodDays == 0 { dropCredit(&s) }
    }

    private static func dropCredit(_ s: inout GameState) {
        s.credit = min(max(s.credit - Payments.missedInstalmentCreditDrop, 0), 100)
    }

    private static func raiseLate(_ s: inout GameState, _ c: PaymentContract) {
        s.postEvent(from: c.sellerName, title: "Payment late: \(c.title)",
                    body: "The payments on \(c.title) are late. It is frozen until the overdue amount and late fees are paid: no building, upgrading, selling or renting it out, and no new contracts.",
                    tone: "bad", options: [.option("Pay what is overdue"), .option("Not now")], action: lateAction,
                    data: .object(["id": .number(Double(c.id))]), expiryDays: PaymentContractTuning.lateEventExpiryDays, event: lateAction)
    }

    private static func closeLateNotices(_ s: inout GameState, contractID: Int) {
        for i in s.messages.indices where s.messages[i].status == "open" && s.messages[i].actionID == lateAction && s.messages[i].value("data")["id"].int == contractID {
            s.messages[i].set("status", "done")
        }
    }
}
