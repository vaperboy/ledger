import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct OfferedItemsSection: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var rows: [ItemRowSummary]
    var supplies: [StockOutlookRow]
    var outsideHelp = false
    var service: Bool
    var cur: Currency
    var canAdd: Bool
    var onOrder: () -> Void
    var onOpen: (String) -> Void
    var onAdd: () -> Void

    var body: some View {
        let noun: String = service ? "service" : "product"
        let firstOffered: String? = rows.first { (r: ItemRowSummary) -> Bool in r.isOffered }?.id
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(service ? "Services" : "What you sell").mbText(.overline, color: MB.inkSoft).accessibilityIdentifier("offered-items")
            if let first = runsOutFirst {
                Text(first).mbText(.cardTitle, color: MB.ink).accessibilityIdentifier("stock-first")
            }
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { (i: Int, r: ItemRowSummary) in
                    if i > 0 { MBHairline().padding(.leading, MBRowMetrics.separatorInset) }
                    row(r).coachAnchor(.firstItemRow, enabled: r.id == firstOffered)
                }
                if canAdd {
                    MBHairline()
                    Button { MBHaptics.play(.tick); onAdd() } label: {
                        MBRow(title: "Add a \(noun)", leading: {
                            MBIconView(.plus, size: MB.Icon.m, color: MB.brass).mbSlotWell(radius: MB.Radius.slot)
                        })
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("sales-add-item")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            suppliesBlock
            if outsideHelp {
                Button { MBHaptics.play(.tick); onOrder() } label: {
                    MBRow(title: "Outside help", subtitle: "Bought as needed", chevron: true)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("outside-help")
            }
        }
    }

    private var runsOutFirst: String? {
        SalesSummary.firstToRunOut(rows: rows, supplies: supplies)
    }

    private func bar(_ days: Double) -> some View {
        Capsule()
            .fill(MB.hair)
            .frame(height: 3)
            .overlay {
                Capsule()
                    .fill(days < 2 ? MB.caution : MB.brass)
                    .scaleEffect(x: CGFloat(min(1, max(0.02, days / 14))), anchor: .leading)
            }
            .accessibilityHidden(true)
    }

    @ViewBuilder private var suppliesBlock: some View {
        if !supplies.isEmpty {
            Text("Supplies").mbText(.overline, color: MB.inkSoft).padding(.top, MB.Space.m)
            VStack(spacing: 0) {
                ForEach(supplies) { (g: StockOutlookRow) in
                    MBHairline()
                    MBRow(title: g.name, subtitle: g.onTheWay > 0 ? "\(g.onTheWay) on the way" : nil, leading: { EmptyView() }, trailing: {
                        if let d = g.daysLeft { Text(SalesSummary.daysWords(d)).mbText(.rowFigure, color: d < 2 ? MB.caution : MB.ink) }
                    })
                }
            }
            Button("Order stock") { MBHaptics.play(.tick); onOrder() }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("stock-order")
        }
    }

    private func row(_ r: ItemRowSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            line(r)
            if r.isOffered, let days = r.daysLeft { bar(days).padding(.leading, MBRowMetrics.separatorInset) }
        }
    }

    private func line(_ r: ItemRowSummary) -> some View {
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
        r.isOffered ? ([cur.compact(r.price), r.subtitle] + (r.daysLeft.map { [SalesSummary.daysWords($0)] } ?? [])).filter { !$0.isEmpty }.joined(separator: " \u{00B7} ") : r.subtitle
    }

    private func binding(_ r: ItemRowSummary) -> Binding<Bool> {
        Binding(get: { r.isOffered }, set: { (on: Bool) in
            store.change { (e: inout GameEngine) -> SettingResult in e.setItemOffered(companyID: companyID, itemID: r.id, on: on) }
        })
    }
}
