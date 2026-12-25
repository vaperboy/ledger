import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct CompanyAddOns: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var cur: Currency
    @State private var pending: PendingAction?

    var body: some View {
        let choices: [AddOnChoice] = store.engine?.addOnChoices(companyID: companyID) ?? []
        if !choices.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Extras you can add").mbText(.overline, color: MB.inkSoft).padding(.top, MB.Space.m)
                VStack(spacing: 0) {
                    ForEach(choices) { (c: AddOnChoice) in
                        MBHairline()
                        HStack(spacing: MB.Space.m) {
                            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                                Text(c.name).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                                Text(Self.line(c)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: MB.Space.s)
                            MBSwitch(isOn: Binding(get: { c.isOn }, set: { (on: Bool) in ask(c, on: on) }), label: c.name)
                                .accessibilityIdentifier("addon-" + c.id)
                        }
                        .padding(.vertical, MB.Space.s)
                        .frame(minHeight: MB.Space.row)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("addons")
            .mbConfirm($pending)
        }
    }

    static func line(_ c: AddOnChoice) -> String {
        if c.isOn { return "On sale" }
        if c.licences.isEmpty { return "Off" }
        return c.licences.count == 1 ? "Needs a licence: " + c.licences[0] : "Needs licences: " + c.licences.joined(separator: ", ")
    }

    private func ask(_ c: AddOnChoice, on: Bool) {
        if let why = c.blocked { return store.show(why, tone: "warn") }
        var parts: [String] = c.effects
        if c.fees > 0 { parts.append("Costs \(cur.amount(c.fees)) now.") }
        if on && c.monthly >= 1 { parts.append("\(cur.amount(c.monthly)) a month to run.") }
        let id: Int = companyID
        pending = PendingAction(title: on ? "Add \(c.name)?" : "Stop \(c.name)?", message: parts.joined(separator: "\n"), button: on ? "Add it" : "Stop it", destructive: !on) {
            let result: GameEngine.ActionResult? = store.act { (e: inout GameEngine) -> GameEngine.ActionResult in e.toggleKnobOption(companyID: id, knob: c.knobID, option: c.option, on: on) }
            if case .refused(let why)? = result { store.show(why, tone: "warn") }
        }
    }
}
