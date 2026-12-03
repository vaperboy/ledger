import Foundation
import GameCore
import Events
import Simulation

enum MBTalkRouter {
    @MainActor
    static func decisionOptions(for message: Message, in e: GameEngine) -> [MBChatOption] {
        let raw: [JSONValue] = message.options
        let look: MBDecisionLook = MBDecisionEvents.decisionLook(message, e) ?? .plain
        let layout: DecisionLayout = DecisionOrder.layout(message)
        let currency = e.homeCurrency
        let limit: Double = ConfirmThreshold.limit(step: ConfirmThreshold.step, currency: currency)
        return layout.order.filter { raw.indices.contains($0) }.map { (i: Int) -> MBChatOption in
            let label: String = raw[i]["l"].string
            let fx: JSONValue = raw[i]["fx"]
            let confirm: DecisionConfirmation = DecisionConfirm.confirmation(for: message, option: i)
            let income: Double = fx["cash"].double
            let consequence: String
            if let own = look.lines[i] {
                consequence = own
            } else if message.actionID == DayMoves.action {
                consequence = raw[i]["d"].string
            } else if let cost = confirm.amount {
                consequence = "Costs \(currency.display(cost))"
            } else if income > 0 {
                consequence = "Brings \(currency.display(income))"
            } else if let line = EffectPreview.lines(fx, currency: currency).first {
                consequence = line
            } else {
                consequence = e.displayText(raw[i]["d"].string, companyID: message.companyID)
            }
            let optionRole: MBChatOption.Role
            if label.trimmingCharacters(in: .whitespaces).lowercased() == "later" {
                optionRole = .postpone
            } else if i == layout.no {
                optionRole = .refusal
            } else if i == layout.yes {
                optionRole = .positive
            } else {
                optionRole = .neutral
            }
            return MBChatOption(id: "\(i)", title: label, consequence: consequence, role: optionRole, cost: confirm.amount,
                                holds: ConfirmRule.asks(irreversible: confirm.irreversible, amount: confirm.amount, limit: limit))
        }
    }
}
