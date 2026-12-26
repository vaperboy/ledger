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
        let offered: [ItemRowSummary] = rows.filter { $0.isOffered }
        let waiting: [ItemRowSummary] = rows.filter { !$0.isOffered && !$0.blocked }
        let firstID: String? = offered.first?.id ?? waiting.first?.id
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(offered.enumerated()), id: \.element.id) { (i: Int, r: ItemRowSummary) in
                if i > 0 { MBHairline() }
                selling(r).coachAnchor(.firstItemRow, enabled: r.id == firstID)
            }
            if !waiting.isEmpty {
                if !offered.isEmpty { Text("Not on sale").mbText(.overline, color: MB.inkSoft).padding(.top, MB.Space.m) }
                ForEach(Array(waiting.enumerated()), id: \.element.id) { (i: Int, r: ItemRowSummary) in
                    if i > 0 { MBHairline().padding(.leading, MBRowMetrics.separatorInset) }
                    pickable(r).coachAnchor(.firstItemRow, enabled: r.id == firstID)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("offered-items")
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

    static func fill(daysLeft: Double) -> Double { min(1, max(0, daysLeft / 14)) }

    private func selling(_ r: ItemRowSummary) -> some View {
        let short: Bool = (r.daysLeft ?? 99) < 4
        return Button { onOpen(r.id) } label: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                HStack(alignment: .top, spacing: MB.Space.m) {
                    ProductPicture(keys: r.artKeys, name: r.name)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(r.name).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                        Text(Self.pace(perDay: r.perDay)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: MB.Space.s)
                    VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                        Text(cur.compact(r.price)).mbText(.rowFigure, color: MB.ink).monospacedDigit()
                        if let days = r.daysLeft { Text(SalesSummary.daysWords(days)).mbText(.caption, color: short ? MB.caution : MB.inkSoft) }
                    }
                }
                if let days = r.daysLeft { MBProgressBar(fraction: Self.fill(daysLeft: days), height: 4) }
            }
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("sales-item-\(r.id)")
    }

    private func pickable(_ r: ItemRowSummary) -> some View {
        HStack(spacing: MB.Space.m) {
            ProductPicture(keys: r.artKeys, name: r.name)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(r.name).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Text(r.subtitle).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: MB.Space.xs)
            MBSwitch(isOn: binding(r), label: r.name)
                .accessibilityIdentifier("offer-item-\(r.id)")
        }
        .padding(.vertical, MB.Space.s)
        .frame(minHeight: MB.Space.touch)
    }

    private func binding(_ r: ItemRowSummary) -> Binding<Bool> {
        Binding(get: { r.isOffered }, set: { (on: Bool) in
            store.change { (e: inout GameEngine) -> SettingResult in e.setItemOffered(companyID: companyID, itemID: r.id, on: on) }
        })
    }
}
