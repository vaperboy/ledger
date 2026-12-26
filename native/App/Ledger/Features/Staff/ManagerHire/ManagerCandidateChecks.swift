import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

struct ManagerCandidateChecks: View {
    @Environment(GameStore.self) var store
    var person: Person
    var companyID: Int
    var currency: Currency
    @State private var trialSeen: [String] = []
    @State private var said: [String: Double] = [:]

    private func comparison(_ key: String) -> String {
        let claimed: Double = person.value("q")[key].double
        let real: Double = person.value("stats")[key].double
        if real < claimed - 12 { return "weaker than the CV says" }
        if real > claimed + 12 { return "stronger than the CV says" }
        return "as the CV says"
    }

    private func answer(_ key: String) -> Double? {
        if let v = said[key] { return v }
        let recorded = person.value("q")[key]
        return recorded.isNull ? nil : recorded.double
    }

    private var questionsLeft: Int { max(0, 3 - ManagerModel.skillKeys.filter { answer($0.key) != nil }.count) }

    private func words(_ v: Double) -> String { v >= 80 ? "very strong" : v >= 65 ? "strong" : v >= 50 ? "solid" : v >= 35 ? "modest" : "weak" }

    private func ask(_ key: String) {
        let r: Double? = store.act { $0.interviewManager(personID: person.id, skill: key) } ?? nil
        if let r { said[key] = r; MBHaptics.play(.tick) } else { MBHaptics.play(.refuse); store.show("No questions left for this candidate.", tone: "warn") }
    }

    private func runTrialWeek() {
        let r: [WorkLog.Observation]? = store.act { $0.startTrialWeek(personID: person.id, companyID: companyID) } ?? nil
        if let r { trialSeen = r.map { $0.text }; store.show("The trial week is done: see how their work went.", tone: "n") }
        else { MBHaptics.play(.refuse); store.show("Could not arrange a trial week: it was done already, or you lack the cash for a week's wage.", tone: "warn") }
    }

    private func checkReferences(fee: Double) {
        let ok = store.act { $0.checkManagerReferences(personID: person.id, companyID: companyID) } ?? false
        if !ok { MBHaptics.play(.refuse) }
        store.show(ok ? "References are in: you can see whether the CV holds. Paid \(currency.compact(fee))." : "Not enough cash for the reference check (\(currency.compact(fee))).", tone: ok ? "n" : "warn")
    }

    private var seenLines: [String] {
        let kept: [String] = person.value("trialObs").array.map { $0.string }
        return trialSeen.isEmpty ? kept : trialSeen
    }

    var body: some View {
        let checked = person.flag("ref")
        let fee = currency.scaledPrice(2500)
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if !person.str("resume").isEmpty { Text(person.str("resume")).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                ForEach(Array(ManagerModel.skillKeys.enumerated()), id: \.offset) { _, k in
                    if let v = answer(k.key) {
                        Text("\(k.label): " + (checked ? comparison(k.key) : "says \(PeoplePronoun.of(face: person.faceKey, name: person.name).subject) is \(words(v))")).mbText(.caption, color: MB.ink)
                    }
                }
                ForEach(seenLines, id: \.self) { line in
                    Text(line).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                if checked { Text("References checked").mbText(.caption, color: MB.gain) }
            }
            WrapRow {
                ForEach(Array(ManagerModel.skillKeys.enumerated()), id: \.offset) { _, k in
                    if answer(k.key) == nil && questionsLeft > 0 {
                        Button("Ask: \(k.label)") { ask(k.key) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    }
                }
                if seenLines.isEmpty {
                    Button("Trial week") { runTrialWeek() }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .accessibilityIdentifier("manager-trial-week")
                }
                if !checked {
                    Button("References \u{00B7} \(currency.compact(fee))") { checkReferences(fee: fee) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .accessibilityIdentifier("manager-references")
                }
            }
        }
    }
}
