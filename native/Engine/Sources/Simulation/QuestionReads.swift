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
}
