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
        case .goods: return store.unitPrice(row.unitPrice) + (row.unitName.isEmpty ? "" : " per " + row.unitName)
        case .buildingForRent: return store.unitPrice(row.unitPrice) + " a month"
        default: return store.unitPrice(row.unitPrice)
        }
    }

    private var detailLine: String {
        switch row.kind {
        case .goods: return TradeWords.quantity(row.quantity, unit: row.unitName) + " available"
        case .equipmentOrVehicle: return TradeWords.age(row.ageYears) + (row.quantity > 1 ? " \u{00B7} \(row.quantity) available" : "")
        case .buildingForRent: return "Lease of " + TradeWords.months(row.leaseTermMonths ?? 12)
        case .businessShare: return TradeWords.share(row.sharePercent ?? 0) + " of the business \u{00B7} " + TradeWords.daysLeft(row.daysLeft)
        default: return TradeWords.daysLeft(row.daysLeft)
        }
    }

    private var deliveryLine: String {
        guard row.kind == .goods || row.kind == .equipmentOrVehicle else { return "" }
        let ship: String = row.shippingPerUnit > 0 ? " \u{00B7} shipping from " + store.unitPrice(row.shippingPerUnit) : ""
        return TradeWords.arrival(days: row.deliveryDays) + ship
    }

    var body: some View {
        if row.kind == .goods { goodsCard } else { pictureCard }
    }

    private var pictureCard: some View {
        let fair = TradePicture.fairness(row)
        return Button(action: open) {
            BrandPhotoCard(source: TradePicture.source(row), kindLine: TradeWords.title(of: row.kind), status: fair, fallbackIcon: TradePicture.icon(row.kind)) {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(row.title).mbText(.name).lineLimit(2).multilineTextAlignment(.leading)
                    Text(priceLine).mbText(.cardFigure, color: MB.inkBright)
                    Text(row.sellerName + " \u{00B7} " + detailLine).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                    if !deliveryLine.isEmpty { Text(deliveryLine).mbText(.caption, color: MB.inkSoft) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("trade-listing-\(row.id)")
    }

    private var goodsCard: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(alignment: .center, spacing: MB.Space.m) {
                    if row.kind == .goods || row.kind == .equipmentOrVehicle {
                        BrandPhoto(source: MarketPhoto.source(listing: MarketListing(row)), size: CGSize(width: 52, height: 52), icon: .cart, iconSize: 22)
                            .frame(width: 52, height: 52)
                            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
                    }
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(row.title).mbText(.name).multilineTextAlignment(.leading)
                        Text(row.sellerName).mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer(minLength: MB.Space.s)
                    Text(priceLine).mbText(.rowFigure, color: MB.inkBright).multilineTextAlignment(.trailing)
                }
                Text(detailLine).mbText(.caption, color: MB.inkSoft)
                TradeBand(band: row.band, price: row.unitPrice)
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
