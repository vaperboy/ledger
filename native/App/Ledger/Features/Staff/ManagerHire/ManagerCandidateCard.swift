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
        HStack(alignment: .center, spacing: MB.Space.m) {
            Button(action: onOpen) {
                HStack(alignment: .center, spacing: MB.Space.m) {
                    MBPortrait(face: person.faceKey.map { MBArtKey.face($0) }, name: person.name, mood: nil, size: .s, label: person.name, ring: .none)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(person.name).mbText(.name).lineLimit(1)
                        Text(presents).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                        Text(currency.compact(ask) + " a month").mbText(.caption, color: MB.ink).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: MB.Space.xs)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel(person.name + ", " + role + ", " + presents + ", asks " + currency.compact(ask) + " a month")
            .accessibilityHint("Opens the details")
            .accessibilityIdentifier("manager-candidate-\(person.id)")
            Button("Hire") { openHire?(request) }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .fixedSize()
                .accessibilityIdentifier("hire-talk-terms")
        }
        .padding(.vertical, MB.Space.s)
        .padding(.horizontal, MB.Space.m)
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
            Button("Hire") { (outerHire ?? { (r: HireRequest) in store.push(.hireTalk(r)) })(request) }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .accessibilityIdentifier("hire-talk-terms")
        }
    }
}
