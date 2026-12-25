import SwiftUI
import GameCore
import Businesses
import Simulation

struct ManagerHomeSummary: ScreenSummary {
    var name: String?
    var face: String?
    var sentence: String
    var caution: Bool
    var wage: String? = nil
    var yourHours: Int? = nil

    static func make(_ e: GameEngine, companyID: Int) -> ManagerHomeSummary? {
        guard let co = e.state.company(companyID) else { return nil }
        guard let mid = co.managerID, let person = e.state.people[mid] else {
            let alone: Bool = OwnerHours.works(co)
            if CompanyRunner.of(co, e).short == "Run by you" {
                return ManagerHomeSummary(name: nil, face: nil, sentence: "", caution: false, yourHours: Int(saturating: co.ownerHours.rounded()))
            }
            return ManagerHomeSummary(name: nil, face: nil,
                                      sentence: alone ? "You run it yourself. Hire a manager to step back." : "No one runs it day to day. Hire a manager.",
                                      caution: !alone)
        }
        if !co.value("mgrNotice").isNull {
            return ManagerHomeSummary(name: person.name, face: person.faceKey, sentence: "Is leaving. Find a successor.", caution: true)
        }
        let desk: ManagerDesk? = e.managerDesk(companyID: companyID)
        let waiting: Int = desk?.asks.count ?? 0
        let said: String = desk.map { ManagerPage.headline(onTrack: $0.onTrack, questions: waiting) } ?? "Runs it day to day."
        let monthly: Double = e.state.managerWage(ofBusiness: co.id)
        return ManagerHomeSummary(name: person.name, face: person.faceKey, sentence: said, caution: waiting > 0,
                                  wage: monthly > 0 ? e.currency(for: co).compact(monthly) : nil)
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
                    if let hours = summary.yourHours {
                        ThinPersonRow(name: "Run by you", title: hours.countText("hour") + " of your week", cue: "Find a manager", chevron: false, isYou: true)
                    } else {
                        ThinPersonRow(name: summary.name, title: "Manager", note: summary.sentence, noteTint: summary.caution ? MB.caution : MB.inkFaint,
                                      wage: summary.wage, wageNote: "a month",
                                      cue: summary.name == nil ? "Hire" : nil, chevron: summary.name != nil, roleKey: "Manager", face: summary.face)
                    }
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("manager-row")
            }
        }
        .navigationDestination(isPresented: $open) {
            ManagerPage(companyID: id, candidates: $candidates)
        }
    }
}
