import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

struct ManagerCandidateCard: View {
    @Environment(\.openHire) private var openHire
    var person: Person
    var currency: Currency
    var role: String
    var presents: String
    var ask: Double
    var request: HireRequest
    var onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Button(action: onOpen) {
                HStack(alignment: .center, spacing: MB.Space.m) {
                    MBPortrait(face: person.faceKey.map { MBArtKey.face($0) }, name: person.name, mood: nil, size: .m, label: person.name)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(person.name).mbText(.name)
                        Text(role).mbText(.caption)
                        Text(presents).mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer(minLength: MB.Space.s)
                    VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                        MBMoney(amount: ask, currency: currency, role: .cardFigure, kind: .cost)
                        Text("a month").mbText(.micro)
                    }
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel(person.name + ", " + role + ", " + presents + ", asks " + currency.short(ask) + " a month")
            .accessibilityHint("Opens the details")
            .accessibilityIdentifier("manager-candidate-\(person.id)")
            Button("Talk terms") { openHire?(request) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("hire-talk-terms")
        }
        .padding(MB.Space.m)
        .mbCard(lift: .flat)
        .accessibilityElement(children: .contain)
    }
}

struct ManagerCandidateDetail: View {
    @Environment(GameStore.self) private var store
    @Environment(\.openHire) private var outerHire
    var person: Person
    var companyID: Int
    var currency: Currency
    var role: String
    var presents: String
    var ask: Double
    var request: HireRequest

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            HStack(alignment: .center, spacing: MB.Space.m) {
                MBPortrait(face: person.faceKey.map { MBArtKey.face($0) }, name: person.name, mood: nil, size: .l, label: person.name)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(person.name).mbText(.screenTitle)
                    Text("Age \(person.age) \u{00B7} " + role).mbText(.caption)
                    Text(presents).mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: 0)
            }
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
                MBMoney(amount: ask, currency: currency, role: .cardFigure, kind: .cost)
                Text("asked a month").mbText(.caption)
            }
            ManagerCandidateChecks(person: person, companyID: companyID, currency: currency)
            Button("Talk terms") { (outerHire ?? { (r: HireRequest) in store.push(.hireTalk(r)) })(request) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("hire-talk-terms")
        }
    }
}
