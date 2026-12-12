import SwiftUI
import GameCore
import Businesses
import Simulation

struct ManagerHomeSummary: ScreenSummary {
    var name: String?
    var face: String?
    var title: String
    var sentence: String
    var caution: Bool

    static func make(_ e: GameEngine, companyID: Int) -> ManagerHomeSummary? {
        guard let co = e.state.company(companyID) else { return nil }
        let title: String = e.tradeInfo(companyID: companyID).map { ManagerModel.title($0) } ?? "Manager"
        guard let mid = co.managerID, let person = e.state.people[mid] else {
            let alone: Bool = OwnerHours.works(co)
            return ManagerHomeSummary(name: nil, face: nil, title: title,
                                      sentence: alone ? "You run it yourself. Hire a manager to step back." : "No one runs it day to day. Hire a manager.",
                                      caution: !alone)
        }
        if !co.value("mgrNotice").isNull {
            return ManagerHomeSummary(name: person.name, face: person.faceKey, title: title, sentence: "Is leaving. Find a successor.", caution: true)
        }
        return ManagerHomeSummary(name: person.name, face: person.faceKey, title: title,
                                  sentence: "Runs it day to day: hiring, stock and prices, inside the budget you set.", caution: false)
    }
}

struct ManagerHomeRow: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var open = false
    @State private var candidates: [Int] = []

    var body: some View {
        let id: Int = companyID
        let summary: ManagerHomeSummary? = store.summary("managerHome.\(id)") { (e: GameEngine) -> ManagerHomeSummary? in ManagerHomeSummary.make(e, companyID: id) } ?? nil
        Group {
            if let summary {
                Button { MBHaptics.play(.tick); open = true } label: {
                    ThinPersonRow(name: summary.name, title: summary.title, note: summary.sentence, noteTint: summary.caution ? MB.caution : MB.inkFaint,
                                  cue: summary.name == nil ? "Hire" : nil, chevron: summary.name != nil, roleKey: summary.title, face: summary.face)
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("manager-row")
            }
        }
        .mbSheet(isPresented: $open, title: "Manager", detent: .full) {
            ManagerSheet(companyID: id, candidates: $candidates)
                .environment(store)
        }
    }
}
