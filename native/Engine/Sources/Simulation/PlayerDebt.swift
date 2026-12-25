import Foundation
import Countries
import GameCore
import Finance
import Businesses
import Investments
import Events

public enum PlayerDebt {
    public static let graceTitle = "Overdraft limit exceeded"
    public static let finalWarningTitle = "Final warning: the bank sells in 1 week"
    public static let redWarningTitle = "Your account is in the red"
    public static let graceReminderPrefix = "Still over the limit: the bank sells in "
    public static let forcedSaleTitle = "The bank sold some of your things"
    public static let backOnTrackTitle = "Back above your overdraft limit"

    public static func cannotPay(_ s: GameState) -> Bool { s.cash < -s.overdraftLimit }

    static func day(_ s: inout GameState) {
        guard cannotPay(s), !Banking.graceStarted(s), !s.isGameOver else { return }
        startGrace(&s)
    }

    static func weekly(_ s: inout GameState, data: GameData, context: FinanceContext) {
        PersonalFinance.withholdNow(&s, context: context)
        TaxSettlement.refresh(&s, data: data, context: context)
        CreditorPressure.weekly(&s, data: data)
        if cannotPay(s) || (Banking.graceStarted(s) && s.cash < 0) {
            handleDebt(&s, data: data, context: context)
        } else {
            if s.cash >= 0 { clearDebtState(&s, context: context) }
            warnWhenInTheRed(&s)
        }
        PlayerGameOver.check(&s, data: data, context: context)
    }

    private static func handleDebt(_ s: inout GameState, data: GameData, context: FinanceContext) {
        if let until = Banking.graceUntil(s) {
            warnEachGraceWeek(&s, until: until)
        } else if Banking.graceEnded(s) {
            sellDown(&s, data: data, context: context)
        } else {
            startGrace(&s)
        }
    }

    private static func startGrace(_ s: inout GameState) {
        Banking.startGrace(&s)
        MoneyWarning.raise(&s)
        let until = GameCalendar.dateString(week: s.week + Banking.graceWeeks)
        s.addMessage(from: "Bank", title: graceTitle,
                     body: "Your account is below its limit. You have until \(until) to bring it back up. Until then the bank gives no new loans and you cannot make big purchases. "
                         + "After that the bank sells your things to cover what you owe: unused stock, machines and empty buildings first, running businesses last. Put money in or sell something yourself.",
                     tone: "bad")
    }

    private static func warnWhenInTheRed(_ s: inout GameState) {
        var flags = s.rest[StateKey.flags] ?? .object([:])
        if s.cash >= 0 {
            guard !flags["redWarn"].isNull else { return }
            flags["redWarn"] = .null
            s.rest[StateKey.flags] = flags
            return
        }
        guard flags["redWarn"].isNull else { return }
        flags["redWarn"] = .number(1)
        s.rest[StateKey.flags] = flags
        s.addMessage(from: "Bank", title: redWarningTitle,
                     body: "Your account is below zero and the overdraft costs interest. If it goes below your limit you get 4 weeks to fix it, then the bank sells your things and you can go bankrupt. Sell something, pay in money or cut costs now.",
                     tone: "bad")
    }

    private static func warnEachGraceWeek(_ s: inout GameState, until: Int) {
        let left = until - s.week
        guard left >= 1, s.rest[StateKey.flags]?["graceWarn"].int != s.week else { return }
        var flags = s.rest[StateKey.flags] ?? .object([:])
        flags["graceWarn"] = .number(Double(s.week))
        s.rest[StateKey.flags] = flags
        if left == 1 {
            s.addMessage(from: "Bank", title: finalWarningTitle,
                         body: "Your account is still below its limit. Bring it back up before \(GameCalendar.dateString(week: until)) or the bank starts selling your things.", tone: "bad")
        } else {
            s.addMessage(from: "Bank", title: graceReminderPrefix + "\(Figures.counted(left, "week", "weeks"))",
                         body: "Your account is still below its limit. Bring it back up before \(GameCalendar.dateString(week: until)) or the bank starts selling your things.", tone: "bad")
        }
    }

    private static func clearDebtState(_ s: inout GameState, context: FinanceContext) {
        guard Banking.graceStarted(s) else { return }
        Banking.endGrace(&s)
        s.addMessage(from: "Bank", title: backOnTrackTitle, body: "Your account is above its limit again. The bank lends again and big purchases are open.", tone: "good")
    }

    private static func sellDown(_ s: inout GameState, data: GameData, context: FinanceContext) {
        Brokerage.liquidate(&s, need: 0, currency: context.homeCurrency(s))
        FinanceManager.cashIn(&s, need: 0)
        let outcome = ForcedSale.run(&s)
        if !outcome.soldNames.isEmpty { announce(outcome, &s, context: context) }
        if !outcome.auctionNames.isEmpty {
            s.addMessage(from: "Bank", title: "Put up for auction", body: "The bank put \(outcome.auctionNames.joined(separator: ", ")) up for public auction. Your loans are paid first and you get what is left.", tone: "bad")
        }
        if s.cash >= 0 { Banking.endGrace(&s) }
    }

    private static func announce(_ outcome: ForcedSaleOutcome, _ s: inout GameState, context: FinanceContext) {
        let currency = context.homeCurrency(s)
        let list = outcome.soldNames.joined(separator: ", ")
        let ending = s.cash >= 0 ? "That covered what you owed." : "You still owe \(currency.amount(-s.cash))."
        s.addMessage(from: "Bank", title: forcedSaleTitle,
                     body: "You could not pay what you owe. The bank sold \(list) at 75% of their value and took \(currency.amount(outcome.raised)). \(ending)",
                     tone: "bad")
    }
}
