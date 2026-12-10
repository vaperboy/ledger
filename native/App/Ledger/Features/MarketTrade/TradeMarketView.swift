import SwiftUI
import GameCore
import PlayerMarket
import Simulation

struct TradeMarketView: View {
    @Environment(GameStore.self) private var store
    @State private var tab: TradeTab = .goods
    @State private var buildingMode: TradeBuildingMode = .sale
    @State private var chosenCountry: String?
    @State private var sheet: TradeSheet?

    private var countryCode: String { chosenCountry ?? store.engine?.marketHomeCountryCode ?? "" }

    var body: some View {
        VStack(spacing: MB.Space.l) {
            controls
            page
        }
        .mbSheet(item: $sheet, title: sheetTitle, detent: .full) { (item: TradeSheet) in sheetBody(item) }
        .accessibilityIdentifier("trade-market")
    }

    private func sheetTitle(_ item: TradeSheet) -> String {
        switch item {
        case .buy: return "Offer"
        case .sell: return "Put it up for sale"
        case .picker: return "What do you want to sell?"
        case .country: return "Browse a country"
        }
    }

    @ViewBuilder private func sheetBody(_ item: TradeSheet) -> some View {
        switch item {
        case .buy(let id): TradeBuySheet(listingID: id, showMachines: { tab = .machines })
        case .sell(let target): TradeListingEditor(target: target, listed: { tab = .mine })
        case .picker: TradeSellPicker(choose: { (t: TradeSellTarget) in sheet = .sell(t) })
        case .country: countrySheet
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            WrapRow(spacing: MB.Space.s) {
                ForEach(TradeTab.allCases, id: \.self) { (t: TradeTab) in
                    MBChip(title: t.rawValue, isSelected: t == tab) { tab = t }
                        .accessibilityIdentifier("trade-tab-" + t.slug)
                }
            }
            if tab != .mine {
                HStack(spacing: MB.Space.s) {
                    MBChip(title: "In " + (store.engine?.marketCountryName(countryCode) ?? countryCode), icon: .globe) { sheet = .country }
                        .accessibilityIdentifier("trade-country")
                    if tab == .buildings {
                        MBSegmented(selection: $buildingMode, items: TradeBuildingMode.allCases, title: { (m: TradeBuildingMode) -> String in m.rawValue }, style: .range,
                                    label: "Buildings", identifier: { (m: TradeBuildingMode) -> String in "trade-buildings-" + (m == .sale ? "sale" : "rent") })
                    }
                }
            }
        }
        .padding(.horizontal, MB.Space.page)
    }

    @ViewBuilder private var page: some View {
        switch tab {
        case .goods: browse(kind: .goods, empty: "No one here has goods for sale right now.")
        case .machines: browse(kind: .equipmentOrVehicle, empty: "No machines or vehicles are for sale here right now.") { TradeMachinesSection(sell: { (ref: AssetRef) in sheet = .sell(.machine(ref)) }) }
        case .buildings: browse(kind: buildingMode.kind, empty: buildingMode == .sale ? "No buildings are for sale here right now." : "No buildings are for rent here right now.")
        case .plots: browse(kind: .plot, empty: "No plots are for sale here right now.")
        case .businesses: browse(kind: .wholeBusiness, empty: "No businesses are for sale here right now.")
        case .mine: TradeMineView(listSomething: { sheet = .picker })
        }
    }

    private func browse(kind: ListingKind, empty: String) -> some View { browse(kind: kind, empty: empty) { EmptyView() } }

    private func browse<Extra: View>(kind: ListingKind, empty: String, @ViewBuilder extra: () -> Extra) -> some View {
        let code: String = countryCode
        let summary = store.summary("trade.browse.\(kind.rawValue).\(code)") { TradeBrowseSummary.make($0, kind: kind, countryCode: code) }
        return MBScroll {
            extra()
            if let summary {
                if summary.rows.isEmpty {
                    MBEmptyState.nothingFound(title: empty + " Try another country.", actionTitle: "Choose a country", action: { sheet = .country })
                } else {
                    Text(summary.rows.count == 1 ? "1 offer in \(summary.countryName)" : "\(summary.rows.count) offers in \(summary.countryName)").mbText(.cardTitle)
                    ForEach(summary.rows) { (row: MarketListingRow) in
                        TradeListingCard(row: row) { sheet = .buy(row.id) }
                    }
                }
            } else {
                MBSkeletonCard(kind: .wide)
            }
        }
        .accessibilityIdentifier("trade-browse-" + tab.slug)
    }

    private var countrySheet: some View {
        VStack(spacing: MB.Space.xs) {
            ForEach(store.engine?.marketCountryChoices ?? [], id: \.code) { (c: (code: String, name: String)) in
                MBChoiceRow(title: c.name, selected: c.code == countryCode) {
                    chosenCountry = c.code
                    sheet = nil
                }
                .accessibilityIdentifier("trade-country-" + c.code)
            }
        }
        .padding(MB.Space.page)
    }
}
