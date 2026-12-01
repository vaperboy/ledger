import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

struct CompanyLabourCard: View {
    var engine: GameEngine
    var company: Company
    @State private var about = false

    var body: some View {
        let cur = engine.currency(for: company)
        let rules = LabourRules(country: cur.country)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                Text("Rules in \(cur.country.name)").mbText(.cardTitle, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text(cur.country.flag).mbText(.body)
                MBRoundButton(icon: .info, label: "About the rules", size: 32) { about = true }
            }
            MBRowStack {
                ForEach(Array(rules.summary(currency: cur).enumerated()), id: \.offset) { (_: Int, row: (label: String, value: String)) in
                    MBRow(title: row.label.tidyText, trailing: { Text(row.value.tidyText).mbText(.body, color: MB.inkSoft).multilineTextAlignment(.trailing) })
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .mbSheet(isPresented: $about, title: "Pay rules", detent: .fit) {
            Text("Offers below the minimum are raised to it. Hours over the standard week cost the overtime premium and tire people. Letting someone go pays notice and severance by years of service.")
                .mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityIdentifier("finances-rules")
    }
}
