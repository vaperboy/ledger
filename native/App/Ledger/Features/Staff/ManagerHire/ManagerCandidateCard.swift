import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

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
