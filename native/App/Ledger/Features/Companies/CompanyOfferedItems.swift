import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct OfferedItemsSection: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var rows: [ItemRowSummary]
    var service: Bool
    var cur: Currency
    var canAdd: Bool
    var onOpen: (String) -> Void
    var onAdd: () -> Void

    var body: some View {
        let noun: String = service ? "service" : "product"
        let firstOffered: String? = rows.first { (r: ItemRowSummary) -> Bool in r.isOffered }?.id
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(service ? "Services" : "Products").mbText(.overline, color: MB.inkSoft)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { (i: Int, r: ItemRowSummary) in
                    if i > 0 { MBHairline().padding(.leading, MBRowMetrics.separatorInset) }
                    row(r).coachAnchor(.firstItemRow, enabled: r.id == firstOffered)
                }
                if canAdd {
                    MBHairline()
                    Button { MBHaptics.play(.tick); onAdd() } label: {
                        MBRow(title: "Add a \(noun)", leading: {
                            CompanySlot { MBIconView(.plus, size: MB.Icon.m, color: MBArea.company.accent.color) }
                        })
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("sales-add-item")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
        .accessibilityIdentifier("offered-items")
    }

    private func row(_ r: ItemRowSummary) -> some View {
        HStack(spacing: MB.Space.s) {
            Button { if r.isOffered { onOpen(r.id) } } label: {
                MBRow(title: r.name, subtitle: subtitle(r), chevron: r.isOffered, leading: {
                    ProductPicture(keys: r.artKeys, name: r.name)
                })
                .contentShape(Rectangle())
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("sales-item-\(r.id)")
            MBSwitch(isOn: binding(r), label: r.name)
                .accessibilityIdentifier("offer-item-\(r.id)")
        }
    }

    private func subtitle(_ r: ItemRowSummary) -> String {
        r.isOffered ? [cur.short(r.price), r.subtitle].joined(separator: " \u{00B7} ") : r.subtitle
    }

    private func binding(_ r: ItemRowSummary) -> Binding<Bool> {
        Binding(get: { r.isOffered }, set: { (on: Bool) in
            _ = store.act { (e: inout GameEngine) -> SettingResult in e.setItemOffered(companyID: companyID, itemID: r.id, on: on) }
        })
    }
}
