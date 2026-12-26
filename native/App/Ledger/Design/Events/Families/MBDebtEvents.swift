import Foundation
import Countries
import Finance
import GameCore
import Events
import Simulation

@MainActor
enum MBDebtEvents {
    static func build(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent? {
        guard case .message(let m) = src else { return nil }
        switch row {
        case .loanTrouble, .lendersWantCash, .overdraftExceeded, .forcedSale,
             .yearEndTax, .accountFrozen, .payrollShort:
            return alarm(row, m, ctx)
        case .loanOnTrack:
            var e = MBEventKit.base(row, id: "msg-\(m.id)", ctx)
            e.title = ctx.engine.displayText(m.title, companyID: m.companyID)
            e.text = ctx.engine.displayText(m.body, companyID: m.companyID)
            e.tone = .good
            e.feel = .outcomeGood
            e.sound = .outcomeGood
            return e
        case .creditRatingCut:
            var e = MBEventKit.base(row, id: "msg-\(m.id)", ctx)
            e.title = ctx.engine.displayText(m.title, companyID: m.companyID)
            e.text = MBEventKit.firstSentence(ctx.engine.displayText(m.body, companyID: m.companyID))
            e.tone = .bad
            e.lead = .glyph(.bank)
            e.pill = MBEventPill(text: "Rating \(Int(ctx.engine.state.credit))", up: false)
            e.feel = .outcomeBad
            e.sound = .outcomeBad
            return e
        default:
            return nil
        }
    }

    private static func alarm(_ row: EventRow, _ m: Message, _ ctx: MBEventContext) -> MBEvent {
        var e = MBEventKit.base(row, id: "msg-\(m.id)", ctx)
        let title = ctx.engine.displayText(m.title, companyID: m.companyID)
        let body = ctx.engine.displayText(m.body, companyID: m.companyID)
        e.title = title
        e.text = body
        e.messageID = m.id
        e.tone = .bad
        let currency = MBEventKit.currency(ctx, companyID: m.companyID)
        let amount = MBEventKit.amount(in: body, currency: currency)
        if let amount {
            e.amount = amount
            e.currencyCode = MBEventKit.code(currency)
        }
        if m.companyID != 0 {
            e.companyID = m.companyID
            e.crest = MBEventKit.companyCrest(ctx, m.companyID)
        }
        var content = MBAlarmContent(glyph: glyph(row))
        content.paragraph = body
        content.cost = amount
        let id = m.companyID
        var choices: [MBEventChoice]
        switch row {
        case .loanTrouble, .lendersWantCash:
            choices = [bank("Open the bank", .primary, .loans)]
            if id != 0 { choices.append(MBEventChoice(title: "Open the company", style: .secondary, action: .company(id, nil))) }
        case .overdraftExceeded:
            let state = ctx.engine.state
            let left: Int = max(1, (Banking.graceUntil(state) ?? state.week + Banking.graceWeeks) - state.week)
            let short: Double = max(0, -state.overdraftLimit - state.cash)
            content.cost = nil
            content.figures = overdraftFigures(short: short, left: left, currency: ctx.engine.homeCurrency)
            content.weeks = MBAlarmContent.Weeks(total: Banking.graceWeeks, left: min(left, Banking.graceWeeks))
            if title == PlayerDebt.finalWarningTitle { content.seal = "Last warning" }
            e.title = title == PlayerDebt.redWarningTitle ? title : "The bank sells in " + Figures.counted(left, "week", "weeks")
            e.seal = content.seal
            content.rows = sellingOrder
            choices = [bank("Open the bank", .primary, .loans)]
            if id != 0 { choices.append(MBEventChoice(title: "Open the company", style: .secondary, action: .company(id, nil))) }
        case .forcedSale:
            content.rows = sellingOrder
            choices = [bank("Open the bank", .primary, .loans), MBEventChoice(title: "Understood", style: .secondary, action: .dismiss)]
        case .yearEndTax:
            choices = [bank("Open the bank", .primary, .loans), bank("Set money aside", .secondary, .statements)]
        case .accountFrozen:
            choices = []
        default:
            choices = [
                bank("Open the bank", .primary, .loans),
                MBEventChoice(title: "Open the business", style: .secondary, action: .company(id, .results))
            ]
        }
        let question = m.status == "open" && !m.options.isEmpty
        if question && (row == .accountFrozen || row == .yearEndTax || row == .payrollShort) {
            choices = MBEventKit.choices(of: m, ctx)
        }
        e.choices = choices
        e.lead = .glyph(content.glyph)
        e.alarm = content
        return e
    }

    static func overdraftFigures(short: Double, left: Int, currency: Currency) -> [MBAlarmContent.Figure] {
        let time = MBAlarmContent.Figure(label: "Time left", value: Figures.counted(left, "week", "weeks"))
        guard short >= 1 else { return [time] }
        return [MBAlarmContent.Figure(label: "You are short", value: currency.amount(short), hot: true), time]
    }

    static let sellingOrder: [MBAlarmContent.Row] = [
        MBAlarmContent.Row(label: "The bank sells first", value: "Things you do not use"),
        MBAlarmContent.Row(label: "It sells last", value: "Your businesses")
    ]

    private static func glyph(_ row: EventRow) -> MBIcon {
        switch row {
        case .overdraftExceeded: return .hourglass
        case .forcedSale: return .forSale
        case .yearEndTax: return .gavel
        case .payrollShort: return .coinOut
        default: return .bank
        }
    }

    private static func bank(_ title: String, _ style: MBEventChoice.Style, _ tab: BankTab) -> MBEventChoice {
        MBEventChoice(title: title, style: style, action: .bank(tab))
    }

    private static func sample(_ row: EventRow, name: String, title: String, text: String, amount: Double? = nil, configure: (@Sendable (inout MBAlarmContent) -> Void)? = nil, choices: [MBEventChoice] = []) -> MBEventSample {
        MBEventSample(row: row, name: name) {
            let spec = MBEventCatalog.spec(row)
            var e = MBEvent(id: "sample-" + name, level: spec.level, family: spec.family, title: title, text: text)
            e.row = row
            e.feel = spec.feel
            e.sound = spec.sound
            e.painting = spec.painting.flatMap { MBEventCatalog.paintingExists($0) ? $0 : nil }
            e.tone = .bad
            e.companyID = 1
            e.crest = .file("trade.cafe")
            e.lead = .glyph(glyph(row))
            if let amount {
                e.amount = amount
                e.currencyCode = "GBP"
            }
            var content = MBAlarmContent(glyph: glyph(row))
            content.paragraph = text
            content.cost = amount
            configure?(&content)
            e.choices = choices
            e.alarm = content
            return e
        }
    }

    static let samples: [MBEventSample] = [
        sample(.loanTrouble, name: "loanTrouble", title: "Loan payment missed", text: "Albion Ltd missed a repayment of £2,400 to the bank.", amount: 2400,
               choices: [bank("Open the bank", .primary, .loans), MBEventChoice(title: "Open the company", style: .secondary, action: .company(1, nil))]),
        sample(.lendersWantCash, name: "lendersWantCash", title: "Lenders want their cash", text: "Your lenders are calling in £18,000.", amount: 18000,
               choices: [bank("Open the bank", .primary, .loans), MBEventChoice(title: "Open the company", style: .secondary, action: .company(1, nil))]),
        MBEventSample(row: .loanOnTrack, name: "loanOnTrack") {
            let spec = MBEventCatalog.spec(.loanOnTrack)
            var e = MBEvent(id: "sample-loanOnTrack", level: spec.level, family: spec.family, title: "Loan back on track", text: "Albion Ltd is paying on time again.")
            e.row = .loanOnTrack
            e.tone = .good
            e.feel = .outcomeGood
            e.sound = .outcomeGood
            e.lead = .glyph(spec.glyph ?? spec.family.glyph)
            return e
        },
        sample(.overdraftExceeded, name: "overdraftExceeded", title: "Overdraft limit exceeded", text: "Your account is over its overdraft limit by £3,200.", amount: 3200,
               configure: {
                   $0.cost = nil
                   $0.figures = [MBAlarmContent.Figure(label: "You are short", value: "£3,200", hot: true), MBAlarmContent.Figure(label: "Time left", value: "4 weeks")]
                   $0.weeks = MBAlarmContent.Weeks(total: 4, left: 4)
               },
               choices: [bank("Open the bank", .primary, .loans)]),
        sample(.forcedSale, name: "forcedSale", title: PlayerDebt.forcedSaleTitle, text: "You could not pay what you owe. The bank sold unused stock at 75% of its value.",
               choices: [bank("Open the bank", .primary, .loans), MBEventChoice(title: "Understood", style: .secondary, action: .dismiss)]),
        MBEventSample(row: .creditRatingCut, name: "creditRatingCut") {
            let spec = MBEventCatalog.spec(.creditRatingCut)
            var e = MBEvent(id: "sample-creditRatingCut", level: spec.level, family: spec.family, title: "Credit rating cut", text: "Late payments have lowered your rating.")
            e.row = .creditRatingCut
            e.tone = .bad
            e.lead = .glyph(.bank)
            e.pill = MBEventPill(text: "Rating 540", up: false)
            e.feel = .outcomeBad
            e.sound = .outcomeBad
            return e
        },
        sample(.yearEndTax, name: "yearEndTax", title: "Year-end tax bill", text: "Albion Ltd owes £9,500 in tax.", amount: 9500,
               choices: [bank("Open the bank", .primary, .loans), bank("Set money aside", .secondary, .statements)]),
        sample(.accountFrozen, name: "accountFrozen", title: "Account frozen", text: "The bank has frozen your account until the balance is back above zero.",
               choices: [MBEventChoice(title: "Pay the arrears", id: 0, style: .primary, action: .answer(messageID: 0, option: 0)), MBEventChoice(title: "Wait it out", id: 1, style: .secondary, action: .answer(messageID: 0, option: 1))]),
        sample(.payrollShort, name: "payrollShort", title: "Payroll is short", text: "Albion Ltd is short £4,100 for wages.", amount: 4100,
               choices: [bank("Open the bank", .primary, .loans), MBEventChoice(title: "Open the business", style: .secondary, action: .company(1, .results))]),
        sample(.gameOver, name: "gameOver", title: "Game over", text: "Albion Ltd has run out of road.")
    ]
}
