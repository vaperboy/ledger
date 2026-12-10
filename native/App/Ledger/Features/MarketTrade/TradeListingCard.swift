import SwiftUI
import GameCore
import PlayerMarket
import Simulation

struct TradeListingCard: View {
    var row: MarketListingRow
    var open: () -> Void
    @Environment(GameStore.self) private var store

    private var priceLine: String {
        switch row.kind {
        case .goods: return store.short(row.unitPrice) + (row.unitName.isEmpty ? "" : " per " + row.unitName)
        case .buildingForRent: return store.short(row.unitPrice) + " a month"
        default: return store.short(row.unitPrice)
        }
    }

    private var detailLine: String {
        switch row.kind {
        case .goods: return TradeWords.quantity(row.quantity, unit: row.unitName) + " available"
        case .equipmentOrVehicle: return TradeWords.age(row.ageYears)
        case .buildingForRent: return "Lease of " + TradeWords.months(row.leaseTermMonths ?? 12)
        default: return TradeWords.daysLeft(row.daysLeft)
        }
    }

    private var deliveryLine: String {
        guard row.kind == .goods || row.kind == .equipmentOrVehicle else { return "" }
        let ship: String = row.shippingPerUnit > 0 ? " \u{00B7} shipping from " + store.short(row.shippingPerUnit) : ""
        return TradeWords.arrival(days: row.deliveryDays) + ship
    }

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(row.title).mbText(.name).multilineTextAlignment(.leading)
                        Text(row.sellerName).mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer(minLength: MB.Space.s)
                    Text(priceLine).mbText(.rowFigure, color: MB.inkBright).multilineTextAlignment(.trailing)
                }
                Text(detailLine).mbText(.caption, color: MB.inkSoft)
                TradeBand(band: MarketReferenceBand(referencePrice: row.referencePrice, lowestPrice: row.lowestPrice, highestPrice: row.highestPrice, fromTrades: true), price: row.unitPrice)
                if !deliveryLine.isEmpty { Text(deliveryLine).mbText(.caption, color: MB.inkSoft) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(MB.Space.l)
            .mbGlassPanel(radius: MB.Radius.card)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("trade-listing-\(row.id)")
    }
}
