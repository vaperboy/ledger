import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct WorkerHomeSummary: ScreenSummary {
    var row: CityStaffHomeRow?
    var flats: [CityStaffFlat] = []
}

struct WorkerHomeBlock: View {
    var companyID: Int
    var employeeID: Int
    var currency: Currency
    var onRaise: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        let held: WorkerHomeSummary? = store.summary("worker.home.\(companyID).\(employeeID)") { (e: GameEngine) -> WorkerHomeSummary in
            WorkerHomeSummary(row: e.cityStaffHomeRows(companyID: companyID).first { $0.staffID == employeeID }, flats: e.cityStaffFlats(companyID: companyID))
        }
        if let row = held?.row {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Home").mbText(.name).accessibilityAddTraits(.isHeader)
                Text(row.home.staffFlat ? "Your flat at \(row.address). \(row.home.minutes) minutes to work."
                     : "\(row.address). \(row.home.minutes) minutes to work. Rent about \(currency.compact(row.home.rent)) a month.")
                    .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if row.home.askPercent > 0 {
                    Text("\(row.reasonText ?? "Where they live"). They want \(row.home.askPercent) % more.")
                        .mbText(.body, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                    if row.home.looksElsewhere {
                        Text("They are looking for work closer to home.").mbText(.body, color: MB.loss).fixedSize(horizontal: false, vertical: true)
                    }
                    Button("Talk about pay", action: onRaise)
                        .buttonStyle(MBSecondaryButtonStyle())
                        .accessibilityIdentifier("worker-home-pay")
                }
                if row.home.staffFlat {
                    Button("Move out of your flat") { move(nil) }
                        .buttonStyle(MBQuietButtonStyle(textOnly: true))
                        .accessibilityIdentifier("worker-flat-out")
                } else {
                    ForEach((held?.flats ?? []).filter { $0.taken < $0.room }) { (flat: CityStaffFlat) in
                        Button("Give a flat at \(flat.address)") { move(flat.placeID) }
                            .buttonStyle(MBQuietButtonStyle(textOnly: true))
                            .accessibilityIdentifier("worker-flat-\(flat.placeID)")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("worker-home")
        }
    }

    private func move(_ placeID: String?) {
        let done: Bool = store.act { (e: inout GameEngine) -> Bool in e.setStaffFlat(companyID: companyID, staffID: employeeID, placeID: placeID) } ?? false
        if done {
            MBHaptics.play(.outcomeGood)
            store.show(placeID == nil ? "They moved out." : "They moved into your flat.", tone: "good")
        }
    }
}
