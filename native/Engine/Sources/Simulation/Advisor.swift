import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct Suggestion: Identifiable, Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        case openMessage(Int)
        case openCompany(Int, section: String? = nil)
        case openLoans
        case openInvest
        case openTax
        case newCompany
    }
    public enum Tone: String, Sendable { case good, warn, bad, neutral }

    public var id: String
    public var symbol: String
    public var title: String
    public var detail: String
    public var tone: Tone
    public var action: Action
    public var actionLabel: String
}

public extension GameEngine {
    func suggestions(limit: Int = 5) -> [Suggestion] {
        var out: [Suggestion] = []
        let cur = homeCurrency
        let s = state

        for m in openDecisions.filter({ (x: Message) -> Bool in DecisionPopups.channel(x, s) == .home }).prefix(3) {
            var detail = localized(m.body, companyID: m.companyID)
            if let exp = m.expiresWeek { let left = exp - s.week; detail += left > 0 ? " · expires in \(left) wk" : " · expires this week" }
            out.append(Suggestion(id: "msg\(m.id)", symbol: "envelope.badge", title: localized(m.title, companyID: m.companyID), detail: detail, tone: m.tone == "bad" ? .bad : .warn,
                                  action: .openMessage(m.id), actionLabel: "Decide"))
        }
        if s.cash < 0 {
            out.append(Suggestion(id: "overdraft", symbol: "exclamationmark.triangle", title: "Your account is overdrawn",
                                  detail: "\(cur.amount(-s.cash)) overdrawn. Put money in, borrow, or take a dividend or salary from a company.", tone: .bad, action: .openLoans, actionLabel: "Open bank"))
        }
        for co in s.liveCompanies {
            if s.cash < 0 {
                out.append(Suggestion(id: "negcash\(co.id)", symbol: "banknote", title: "\(co.name) is out of cash",
                                      detail: "It cannot pay its bills. Put money in or it will fall behind.", tone: .bad, action: .openCompany(co.id, section: "finances"), actionLabel: "Open"))
            } else if co.status == .setup {
                out.append(Suggestion(id: "setup\(co.id)", symbol: "checklist", title: "Finish setting up \(co.name)",
                                      detail: "It cannot trade until documents, premises and equipment are in place.", tone: .warn, action: .openCompany(co.id, section: "setup"), actionLabel: "Continue"))
            }
        }
        let tax = taxAccount
        let liquid = max(0, s.cash)
        let billNow = tax.billed + tax.penalty + tax.interest
        if billNow > 0 {
            let late = tax.state == .late || tax.state == .finalNotice
            out.append(Suggestion(id: "tax", symbol: "doc.text", title: late ? "Tax bill is late" : "Tax bill to pay",
                                  detail: "\(cur.amount(billNow)) · \(tax.dueText). Pay it in Bank.", tone: late ? .bad : .warn, action: .openTax, actionLabel: "See tax"))
        } else if tax.accrued > liquid {
            out.append(Suggestion(id: "taxshort", symbol: "doc.text", title: "Tax adding up is more than your cash",
                                  detail: "\(cur.amount(tax.accrued)) has added up and becomes a bill at the end of the quarter; your account holds \(cur.amount(liquid)).",
                                  tone: .bad, action: .openTax, actionLabel: "See tax"))
        } else if tax.accrued > 0 {
            out.append(Suggestion(id: "taxest", symbol: "doc.text", title: "Tax adding up",
                                  detail: "\(cur.amount(tax.accrued)) so far. It becomes a bill at the end of the quarter; you can pay it early in Bank.", tone: .neutral, action: .openTax, actionLabel: "See tax"))
        }
        if s.companies.isEmpty {
            out.append(Suggestion(id: "first", symbol: "building.2", title: "Start your first business",
                                  detail: "Pick a trade you can afford; the next screen shows the full start-up cost before you commit.", tone: .good, action: .newCompany, actionLabel: "Choose a trade"))
        }
        let idle = s.cash - 0
        if idle > cur.scaledPrice(150_000), s.loans.contains(where: { $0.balance > 0 && $0.kind != "start" }) {
            out.append(Suggestion(id: "idle", symbol: "percent", title: "Idle cash while you owe money",
                                  detail: "Paying part of a loan back would cut your interest.", tone: .neutral, action: .openLoans, actionLabel: "Open bank"))
        }
        return Array(out.prefix(limit))
    }
}
