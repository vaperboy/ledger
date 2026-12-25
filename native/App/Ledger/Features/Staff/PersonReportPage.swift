import SwiftUI
import Businesses
import Simulation

struct PersonReportBody: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var personID: Int

    var body: some View {
        if let report: ManagerModel.PersonReport = store.engine?.personReport(companyID: companyID, personID: personID) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                ForEach(report.sections.indices, id: \.self) { (i: Int) in
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        Text(report.sections[i].title).mbText(.overline, color: MB.inkFaint)
                        ForEach(report.sections[i].lines.indices, id: \.self) { (k: Int) in
                            MBRow(title: report.sections[i].lines[k].label) { Text(report.sections[i].lines[k].value).mbText(.rowFigure) }
                        }
                    }
                }
                Text(report.preparedByAnalyst ? report.verdict : "A data analyst at the head office adds a leadership estimate and a verdict.")
                    .mbText(report.preparedByAnalyst ? .name : .caption, color: report.preparedByAnalyst ? MB.ink : MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("person-report")
        } else {
            Text("There is no report on this person.").mbText(.body, color: MB.inkSoft)
        }
    }
}
