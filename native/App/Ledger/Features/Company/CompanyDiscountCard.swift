import SwiftUI
import GameCore
import Countries
import Simulation

struct CompanyDiscountCard: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var read: DiscountRead
    @State private var percent = 0
    @State private var weeks = 2

    static let lengths = [2, 4, 8]

    private var chosen: Int { read.options.contains(percent) ? percent : read.options[0] }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Discount campaign").mbText(.overline, color: MB.inkSoft)
            if read.percent > 0 {
                Text("\(Figures.percentPoints(Double(read.percent), decimals: 0)) off everything, \(read.weeksLeft.weeksText) left").mbText(.name)
                    .accessibilityIdentifier("sales-discount-running")
            } else {
                MBSegmented(selection: Binding<Int>(get: { chosen }, set: { percent = $0 }), items: read.options,
                            title: { Figures.percentPoints(Double($0), decimals: 0) }, label: "Discount", identifier: { "sales-discount-\($0)" })
                MBSegmented(selection: $weeks, items: Self.lengths, title: { $0.weeksText }, label: "Length", identifier: { "sales-discount-weeks-\($0)" })
                Text(effect).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if read.raisedWeeksAgo > 0 {
                    Text("You raised prices \(read.raisedWeeksAgo.weeksText) ago. The consumer authority may fine you for a misleading sale.")
                        .mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                }
                MBConfirmButton(title: "Start \(Figures.percentPoints(Double(chosen), decimals: 0)) off for \(weeks.weeksText)", doneTitle: "Started", identifier: "sales-discount-start") { start() }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sales-discount")
    }

    private var effect: String {
        "Every price is \(Figures.percentPoints(Double(chosen), decimals: 0)) lower and more customers come. Sales run often pull in fewer each time, and demand can dip for a week after."
    }

    private func start() {
        let id: Int = companyID
        let off: Int = chosen
        let length: Int = weeks
        _ = store.settle(store.act { (e: inout GameEngine) -> SettingResult in e.startDiscount(companyID: id, percent: off, weeks: length) },
                         "\(Figures.percentPoints(Double(off), decimals: 0)) off for \(length.weeksText).", tone: "good")
    }
}
