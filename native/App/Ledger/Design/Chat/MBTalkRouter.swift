import Foundation
import GameCore
import Events
import Simulation

enum MBTalkRouter {
    @MainActor
    static func talk(for message: Message, in e: GameEngine) -> MBTalk? {
        let raw: [JSONValue] = message.options
        guard !raw.isEmpty else { return nil }
        let split: [String] = message.from.split(separator: ",", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
        let name: String = split.first ?? ""
        let role: String = split.count > 1 ? split[1] : ""
        let face: MBArtKey? = message.inboxFace(e).map { MBArtKey.face($0) }
        let look: MBDecisionLook = MBDecisionEvents.decisionLook(message, e) ?? .plain
        var party = MBTalkParty(name: name, role: role, face: face)
        switch look.lead {
        case .portraitWithCrest(let f, _)?: party.face = f ?? face
        case .crest(let c, _)?: party.face = nil; party.crest = c
        case .picture(let c)?: party.face = nil; party.crest = c
        case .glyph(let icon)?: party.face = nil; party.icon = icon
        default: break
        }
        let id = "decision.\(message.id)"
        let body: String = e.displayText(look.intro ?? message.body, companyID: message.companyID)
        let paragraphs: [String] = body.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let lines: [String] = paragraphs.count > 3 ? Array(paragraphs.prefix(2)) + [paragraphs.dropFirst(2).joined(separator: " ")] : paragraphs
        let messages: [MBChatMessage] = lines.enumerated().map { (i: Int, text: String) -> MBChatMessage in
            MBChatMessage(id: "\(id).\(i)", kind: .theirs, sender: party, text: text.tidyMoney, day: e.state.day)
        }
        let layout: DecisionLayout = DecisionOrder.layout(message)
        let currency = e.homeCurrency
        let limit: Double = ConfirmThreshold.limit(step: ConfirmThreshold.step, currency: currency)
        let options: [MBChatOption] = layout.order.filter { raw.indices.contains($0) }.map { (i: Int) -> MBChatOption in
            let label: String = raw[i]["l"].string
            let fx: JSONValue = raw[i]["fx"]
            let confirm: DecisionConfirmation = DecisionConfirm.confirmation(for: message, option: i)
            let income: Double = fx["cash"].double
            let consequence: String
            if let own = look.lines[i] {
                consequence = own.tidyMoney
            } else if let cost = confirm.amount {
                consequence = "Costs \(currency.display(cost).tidyMoney)"
            } else if income > 0 {
                consequence = "Brings \(currency.display(income).tidyMoney)"
            } else {
                consequence = EffectPreview.lines(fx, currency: currency).first?.tidyMoney ?? ""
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
        let link: DecisionLink? = DecisionLinks.link(message, option: layout.yes ?? 0, state: e.state)
        return MBTalk(id: id, kind: .decision, party: party, title: e.displayText(message.title, companyID: message.companyID) + (look.caption.map { "\n" + $0 } ?? ""),
                      status: .needsAnswer, messages: messages, options: options, allowsFreeText: false,
                      expiry: message.expiresWeek.flatMap { week in
                          let d = GameCalendar.date(week: week)
                          return DateComponents(calendar: .init(identifier: .gregorian), year: d.year, month: d.month + 1, day: d.day).date
                      }, messageID: message.id, route: link?.route)
    }

    static func step(for answer: DecisionAnswer, in talk: MBTalk) -> MBTalkStep {
        let base: String = "\(talk.id).r\(talk.messages.count)"
        let day: Int = talk.messages.last?.day ?? 0
        var messages: [MBChatMessage] = [
            MBChatMessage(id: base, kind: .theirs, sender: talk.party, text: (answer.lines.first ?? "").tidyMoney, day: day)
        ]
        if answer.cashChange != 0 {
            let figure = MBChatFigure(label: "Cash", value: answer.cashChange, tone: answer.cashChange > 0 ? .gain : .loss)
            messages.append(MBChatMessage(id: base + ".cash", kind: .figures, figures: [figure], day: day))
        }
        return MBTalkStep(messages: messages, options: [], status: .resolved)
    }
}
