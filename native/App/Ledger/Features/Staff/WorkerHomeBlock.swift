import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct WorkerHomeSummary: ScreenSummary {
    var row: CityStaffHomeRow?
    var flats: [CityStaffFlat] = []
    var previews: [String: CityFlatPreview] = [:]
    var wage: Double = 0
}

struct WorkerHomeBlock: View {
    var companyID: Int
    var employeeID: Int
    var currency: Currency
    var onRaise: () -> Void
    @Environment(GameStore.self) private var store
    @State private var offering = false
    @State private var picked: String?

    var body: some View {
        let held: WorkerHomeSummary? = store.summary("worker.home.\(companyID).\(employeeID)") { (e: GameEngine) -> WorkerHomeSummary in
            let flats: [CityStaffFlat] = e.cityStaffFlats(companyID: companyID)
            var previews: [String: CityFlatPreview] = [:]
            for flat in flats { previews[flat.placeID] = e.cityStaffFlatPreview(companyID: companyID, staffID: employeeID, placeID: flat.placeID) }
            let wage: Double = e.state.company(companyID).flatMap { co in e.state.staff(of: co).first { $0.id == employeeID }?.monthlyWage } ?? 0
            return WorkerHomeSummary(row: e.cityStaffHomeRows(companyID: companyID).first { $0.staffID == employeeID }, flats: flats,
                                     previews: previews, wage: wage)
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
                } else if let held, !held.flats.isEmpty {
                    offer(held, row: row)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("worker-home")
        }
    }

    @ViewBuilder private func offer(_ held: WorkerHomeSummary, row: CityStaffHomeRow) -> some View {
        HStack(spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Offer a staff flat").mbText(.name)
                Text("They live there free. You must own the flat.").mbText(.caption, color: MB.inkSoft)
            }
            Spacer(minLength: MB.Space.s)
            MBSwitch(isOn: $offering, label: "Offer a staff flat")
                .accessibilityIdentifier("worker-flat-offer")
        }
        if offering {
            let chosen: String? = picked ?? held.flats.first { $0.taken < $0.room }?.placeID
            ForEach(held.flats) { (flat: CityStaffFlat) in flatRow(flat, preview: held.previews[flat.placeID], selected: flat.placeID == chosen) }
            if let chosen, let preview = held.previews[chosen] {
                changes(held, row: row, preview: preview)
                HStack(spacing: MB.Space.s) {
                    Button("Pay only", action: onRaise)
                        .buttonStyle(MBSecondaryButtonStyle())
                        .accessibilityIdentifier("worker-flat-pay-only")
                    Button("Offer with flat") { move(chosen) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("worker-flat-give")
                }
            }
        }
    }

    private func flatRow(_ flat: CityStaffFlat, preview: CityFlatPreview?, selected: Bool) -> some View {
        let free: Int = flat.room - flat.taken
        return Button { picked = flat.placeID } label: {
            HStack(spacing: MB.Space.s) {
                MBIconView(.home, size: MB.Icon.m, color: MB.brass)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(flat.address).mbText(.name)
                    Text((preview.map { "\($0.home.minutes) min to work, " } ?? "") + "\(flat.taken) of \(flat.room) taken")
                        .mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                Text(free > 0 ? "\(free) free" : "Full").mbText(.caption, color: free > 0 ? MB.brass : MB.inkSoft)
            }
            .mbCard()
            .overlay {
                if selected { RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).strokeBorder(MB.brass, lineWidth: MB.Stroke.hair) }
            }
        }
        .buttonStyle(MBPressStyle())
        .disabled(free <= 0)
        .accessibilityIdentifier("worker-flat-\(flat.placeID)")
    }

    private func changes(_ held: WorkerHomeSummary, row: CityStaffHomeRow, preview: CityFlatPreview) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack {
                Text("What changes").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                Spacer(minLength: MB.Space.s)
                Text("with the flat").mbText(.caption, color: MB.inkSoft)
            }
            VStack(spacing: MB.Space.xs) {
                change("Pay they ask", currency.compact(held.wage * (1 + Double(row.home.askPercent) / 100)),
                       currency.compact(held.wage * (1 + Double(preview.home.askPercent) / 100)))
                change("Way to work", "\(row.home.minutes) min", "\(preview.home.minutes) min")
                change("Rent you give up", currency.compact(0), currency.compact(preview.rentGivenUp))
            }
            .mbCard()
        }
    }

    private func change(_ title: String, _ was: String, _ now: String) -> some View {
        HStack(spacing: MB.Space.s) {
            Text(title).mbText(.body)
            Spacer(minLength: MB.Space.s)
            Text(was).strikethrough().mbText(.caption, color: MB.inkSoft)
            Text(now).mbText(.rowFigure)
        }
        .accessibilityElement(children: .combine)
    }

    private func move(_ placeID: String?) {
        let done: Bool = store.act { (e: inout GameEngine) -> Bool in e.setStaffFlat(companyID: companyID, staffID: employeeID, placeID: placeID) } ?? false
        if done {
            MBHaptics.play(.outcomeGood)
            store.show(placeID == nil ? "They moved out." : "They moved into your flat.", tone: "good")
        }
    }
}
