import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct OfferedItemsSection: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var rows: [ItemRowSummary]
    var cur: Currency
    var onOpen: (String) -> Void

    var body: some View {
        let firstOffered: String? = rows.first { (r: ItemRowSummary) -> Bool in r.isOffered }?.id
        let best: String? = bestID
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { (i: Int, r: ItemRowSummary) in
                if i > 0 { MBHairline().padding(.leading, MBRowMetrics.separatorInset) }
                line(r, best: r.id == best).coachAnchor(.firstItemRow, enabled: r.id == firstOffered)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("offered-items")
    }

    private var bestID: String? {
        rows.filter { (r: ItemRowSummary) -> Bool in r.isOffered && (r.perDay ?? 0) > 0 }
            .max { (a: ItemRowSummary, b: ItemRowSummary) -> Bool in (a.perDay ?? 0) * a.price < (b.perDay ?? 0) * b.price }?.id
    }

    static func pace(perDay: Double?) -> String {
        guard let perDay, perDay > 0 else { return "none sold yet" }
        if perDay >= 1 { return "about \(Int(saturating: perDay.rounded())) a day" }
        let week: Int = max(1, Int(saturating: (perDay * 7).rounded()))
        return "about \(week) a week"
    }

    static func stock(_ d: Double?) -> String {
        guard let d, d < 4 else { return "" }
        return "Runs out " + SupplyWords.when(Int(saturating: max(0, d).rounded(.down)))
    }

    private func line(_ r: ItemRowSummary, best: Bool) -> some View {
        let short: String = r.isOffered ? Self.stock(r.daysLeft) : ""
        return HStack(spacing: MB.Space.s) {
            Button { if r.isOffered { onOpen(r.id) } } label: {
                HStack(spacing: MB.Space.m) {
                    ProductPicture(keys: r.artKeys, name: r.name)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(r.name).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                        Text(r.isOffered ? cur.compact(r.price) + ", " + Self.pace(perDay: r.perDay) : r.subtitle)
                            .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        if !short.isEmpty {
                            Text(short).mbText(.caption, color: MB.caution)
                        } else if best {
                            Text("Best seller").mbText(.caption, color: MB.gain)
                        }
                    }
                    Spacer(minLength: MB.Space.xs)
                    if r.isOffered { MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint) }
                }
                .padding(.vertical, MB.Space.s)
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("sales-item-\(r.id)")
            MBSwitch(isOn: binding(r), label: r.name)
                .accessibilityIdentifier("offer-item-\(r.id)")
        }
    }

    private func binding(_ r: ItemRowSummary) -> Binding<Bool> {
        Binding(get: { r.isOffered }, set: { (on: Bool) in
            store.change { (e: inout GameEngine) -> SettingResult in e.setItemOffered(companyID: companyID, itemID: r.id, on: on) }
        })
    }
}
