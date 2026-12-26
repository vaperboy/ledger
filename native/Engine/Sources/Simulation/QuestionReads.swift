import Foundation
import GameCore
import Events
import Businesses
import Employees

public struct PayRequest: Equatable, Sendable {
    public struct Choice: Equatable, Sendable, Identifiable {
        public enum Kind: Equatable, Sendable { case give, wait(weeks: Int), refuse }
        public var option: Int
        public var kind: Kind
        public var id: Int { option }
    }

    public var messageID: Int
    public var personID: Int
    public var name: String
    public var firstName: String
    public var role: String
    public var companyID: Int
    public var managerName: String?
    public var current: Double
    public var proposed: Double
    public var choices: [Choice]

    public var more: Double { proposed - current }
}

public extension GameEngine {
    @discardableResult mutating func sampleStaffAsksForPay() -> Bool {
        guard let co = state.companies.first(where: { $0.status == .open && !state.staff(of: $0).isEmpty }), let worker = state.staff(of: co).first else { return false }
        update { s, d, _ in
            guard let i = s.companyIndex(co.id) else { return }
            ContractTalk.employeeAsks(&s, companyIndex: i, staffID: worker.id, topic: .payRise, data: d)
        }
        return state.messages.contains { $0.actionID == "staffx" && $0.status == "open" }
    }

    func payRequest(messageID: Int) -> PayRequest? {
        guard let m = state.messages.first(where: { (x: Message) -> Bool in x.id == messageID }), m.status == "open",
              let co = state.company(m.companyID) else { return nil }
        let d: JSONValue = m.value("data")
        let world = World(state: state, data: data)
        let personID: Int
        let current: Double
        let proposed: Double
        var negotiated = false
        var role = ""
        switch m.actionID {
        case "staffx":
            let kind: String = d["t"].string
            guard kind == "raise" || kind == "payask", let staff = state.staff(of: co).first(where: { $0.id == d["sid"].int }) else { return nil }
            personID = staff.id
            current = staff.monthlyWage
            role = data.catalog.tables.roles[staff.role]?.name ?? staff.role
            let percent: Double = kind == "raise" ? max(0, d["w"].double / staff.monthlyWage - 1)
                : ContractTalk.openTalk(state, personID: staff.id)?.proposal.amount ?? d["ask"].double
            proposed = StaffTalks.raisedWage(staff, percent: percent, company: co, world: world)
            negotiated = kind == "raise"
        case "mgrraise":
            guard let managerID = co.managerID else { return nil }
            personID = managerID
            current = state.managerWage(ofBusiness: co.id)
            proposed = current + d["ask"].double
            role = "Manager"
        default:
            return nil
        }
        guard let person = state.people[personID] else { return nil }
        let choices: [PayRequest.Choice] = m.options.indices.map { (i: Int) -> PayRequest.Choice in
            if i == 0 { return PayRequest.Choice(option: i, kind: .give) }
            if i == m.options.count - 1 { return PayRequest.Choice(option: i, kind: .refuse) }
            return PayRequest.Choice(option: i, kind: .wait(weeks: ContractTalk.delayWeeks))
        }
        return PayRequest(messageID: m.id, personID: personID, name: person.name, firstName: person.name.split(separator: " ").first.map(String.init) ?? person.name, role: role,
                          companyID: co.id, managerName: negotiated ? co.managerID.flatMap { state.people[$0]?.name } : nil,
                          current: current, proposed: proposed, choices: choices)
    }

    func noAnswerLine(messageID: Int) -> String? {
        guard let item = state.pendingEvents.first(where: { $0.message.id == messageID }), item.message.status == "open" else { return nil }
        let line: String = EventQueueRunner.outcome(for: item.event).line
        for prefix in ["Nobody answered in time, so ", "Nobody answered, so "] where line.hasPrefix(prefix) {
            return String(line.dropFirst(prefix.count))
        }
        return line.isEmpty ? nil : line
    }

    func noAnswer(messageID: Int) -> NoAnswer? {
        guard let item = state.pendingEvents.first(where: { $0.message.id == messageID }), item.message.status == "open" else { return nil }
        let due = DueEvent(message: item.message, entry: item.event, outcome: EventQueueRunner.outcome(for: item.event))
        if let index = EventQueueRunner.ignoredOption(state, due: due) { return .picks(item.message.options[index]["label"].string) }
        return .happens(NoAnswer.plain[item.event.eventID] ?? NoAnswer.nothing)
    }
}

public enum NoAnswer: Equatable, Sendable {
    case picks(String)
    case happens(String)

    static let nothing = "nothing is done."

    static let plain: [String: String] = [
        "contractlate": "the payment stays frozen and late fees go on.",
        "sue16": "the court rules for the customer.",
        "pay29s": "the wages stay unpaid.",
        "taxdue": "the tax office takes the money itself.",
        "own27": "the shareholders take it as a no.",
        "own27.divq": "no dividend is paid this quarter.",
        "own27.rofr": "the shareholder sells to the outside buyer.",
        "tg58talk": "the targets stay as they are.",
        "tg58bud": "last year's budgets stay in force.",
        "cpx56": "nothing is done.",
        "wfoc": "the week runs as before.",
        "dmove": "the chance passes.",
        "st28ann": "the team notices that nobody marked the day.",
        "st28ret": "the team notices that nobody said goodbye.",
        "st28life": "the news goes without a reply.",
        "oil24": "the discovery licence is lost.",
        "pr28int": "the paper runs the story without your words.",
        "ucoffer": "the offer is gone.",
        "ctv": "the offer is gone.",
        "acct": "the account is left waiting.",
        "inbox.question": "nothing is done.",
        "x_claim": "the court gives judgment against you for part of the claim.",
    ]
}
