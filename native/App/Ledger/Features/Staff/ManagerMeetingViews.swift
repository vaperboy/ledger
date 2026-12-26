import SwiftUI
import GameCore
import Businesses
import Simulation

@MainActor enum ManagerMeeting {
    static let gap = 3

    static func ideas(_ e: GameEngine, _ companyID: Int) -> [Message] {
        e.state.messages.filter { (m: Message) -> Bool in m.companyID == companyID && m.status == "open" && m.actionID == "mprop" }
    }

    static func detail(_ e: GameEngine, _ companyID: Int) -> String {
        let waiting: Int = ideas(e, companyID).count
        if waiting > 0 { return waiting.countText("idea") + " to answer" }
        let weeks: Int = e.weeksSinceMeeting(companyID: companyID)
        if e.managersDueMeeting.contains(where: { $0.id == companyID }) { return "Overdue. Work is slipping" }
        return weeks < gap ? "Again in " + (gap - weeks).weeksText : "Ask for ideas and lift the mood"
    }

    static func hold(_ store: GameStore, _ companyID: Int, _ name: String) -> Bool {
        if let e = store.engine, !ideas(e, companyID).isEmpty { return true }
        let held: Int?? = store.act { (e: inout GameEngine) -> Int? in e.meetForProposals(companyID: companyID) }
        guard case .some(.some(let count)) = held else {
            let weeks: Int = store.engine?.weeksSinceMeeting(companyID: companyID) ?? 0
            store.show("You met recently. Try again in \(max(1, gap - weeks).weeksText).", tone: "warn")
            return false
        }
        if count == 0 { store.show("\(name) sees nothing worth changing right now.", tone: "n") }
        return count > 0
    }
}

struct ManagerMeetingIdeas: View {
    @Environment(GameStore.self) var store
    var companyID: Int

    var body: some View {
        let ideas: [Message] = store.engine.map { ManagerMeeting.ideas($0, companyID) } ?? []
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if ideas.isEmpty { Text("That is all for now.").mbText(.body, color: MB.inkSoft) }
            ForEach(ideas, id: \.id) { (m: Message) in
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text(m.title).mbText(.name).fixedSize(horizontal: false, vertical: true)
                    Text(m.body).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(m.options.enumerated()), id: \.offset) { (i: Int, option: JSONValue) in
                        Button(option["l"].string) { withAnimation(MBMotion.enter) { _ = store.answer(messageID: m.id, option: i) } }
                            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                            .accessibilityIdentifier("manager-idea-\(m.id)-\(i)")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

struct ManagerPremisesDuty: View {
    @Environment(GameStore.self) var store
    var companyID: Int

    var body: some View {
        let kept: Bool = store.engine?.state.company(companyID).map { ManagerModel.dutyKept($0, "prem") } ?? true
        let first: String = managerFirstName
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Finding bigger premises").mbText(.name)
            MBSegmented(selection: Binding<Bool>(get: { kept }, set: { (manager: Bool) in set(manager, was: kept) }), items: [true, false],
                        title: { $0 ? first : "Yours" }, label: "Finding bigger premises",
                        identifier: { $0 ? "manager-duty-premises-theirs" : "manager-duty-premises-yours" })
        }
    }

    private var managerFirstName: String {
        let name: String? = store.engine.flatMap { e in e.state.company(companyID)?.managerID.flatMap { e.state.people[$0]?.name } }
        return name.map { HireWords.first($0) } ?? "The manager"
    }

    private func set(_ manager: Bool, was: Bool) {
        guard manager != was else { return }
        let id: Int = companyID
        store.act { (e: inout GameEngine) in e.setManagerDuty(companyID: id, duty: "prem", manager: manager) }
        store.show(manager ? "\(managerFirstName) looks for space when you run out." : "Premises are yours to find.", tone: "n")
    }
}
