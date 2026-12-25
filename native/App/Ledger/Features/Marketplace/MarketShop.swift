import SwiftUI
import GameCore
import Businesses
import Simulation

struct MarketShopNeed: Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var detail: String
}

struct MarketShopSummary: ScreenSummary {
    var companyID = 0
    var companyName = ""
    var needs: [MarketShopNeed] = []

    static func make(_ e: GameEngine) -> MarketShopSummary {
        for co: Company in MarketplaceApp.shoppers(e) {
            let relevant = e.equipmentRelevance(companyID: co.id)
            let short: [EquipmentMarket.Need] = e.equipmentNeeds(companyID: co.id).filter { (n: EquipmentMarket.Need) -> Bool in
                guard n.ofTrade, !n.isSoftware, n.need > 0, n.have < n.need else { return false }
                return n.isVehicle ? relevant.vehicles : relevant.machines
            }
            if short.isEmpty { continue }
            let needs: [MarketShopNeed] = short.map { (n: EquipmentMarket.Need) -> MarketShopNeed in
                let detail: String = n.have < 1 ? (n.required ? "Blocks trading" : "Missing") : "\(Int(saturating: n.have.rounded())) of \(Int(saturating: n.need))"
                return MarketShopNeed(id: n.equipmentID, name: n.name, detail: detail)
            }
            return MarketShopSummary(companyID: co.id, companyName: co.name, needs: needs)
        }
        return MarketShopSummary()
    }
}

struct MarketShopBlock: View {
    let summary: MarketShopSummary
    let shop: () -> Void

    var body: some View {
        HStack(spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Shopping for " + summary.companyName).marketType(12, 400, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                Text(summary.needs.count == 1 ? "1 thing to buy" : "\(summary.needs.count) things to buy")
                    .marketSerif(22)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button("Shop", action: shop)
                .buttonStyle(MBPrimaryButtonStyle(size: .compact))
                .mbFixedUnlessLarge()
                .accessibilityLabel("Shop what you need")
                .accessibilityIdentifier("mk-shop")
        }
    }
}
