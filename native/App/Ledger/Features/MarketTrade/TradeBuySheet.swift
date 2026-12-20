import SwiftUI
import GameCore
import PlayerMarket
import Simulation

struct TradeBought: Equatable {
    var title: String
    var kind: ListingKind
    var assets: [AssetRef]
    var arrivalDays: Int
}

struct TradeBuySheet: View {
    let listingID: Int
    var showMachines: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose
    @State private var quantity = 1
    @State private var bought: TradeBought?
    @State private var refusal: String?

    var body: some View {
        if let bought {
            TradeBoughtView(bought: bought, showMachines: { popupClose?(); showMachines() })
                .mbSheetFooter { doneButton }
        } else {
            let id: Int = listingID
            let q: Int = quantity
            let summary = store.summary("trade.buy.\(id).\(q)") { TradeBuySummary.make($0, listingID: id, quantity: q) }
            if let summary, let row = summary.row, let quote = summary.quote {
                offer(row: row, quote: quote, moves: summary.moves, cash: summary.cash)
            } else {
                MBEmptyState.nothingFound(title: "This listing is gone.", actionTitle: "Close", action: { popupClose?() })
            }
        }
    }

    private func offer(row: MarketListingRow, quote: MarketBuyQuote, moves: MarketBusinessMoves?, cash: Double) -> some View {
        let reason: String? = refusal ?? quote.refusal
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(row.title).mbText(.cardTitle)
                Text("\(row.sellerName) \u{00B7} \(store.engine?.marketCountryName(row.countryCode) ?? row.countryCode)").mbText(.caption, color: MB.inkSoft)
            }
            if row.kind == .goods { TradeBand(band: row.band, price: row.unitPrice) } else { tradePicture(row) }
            if row.kind == .goods && row.quantity > 1 {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text(TradeWords.quantity(quote.quantity, unit: row.unitName) + " of " + TradeWords.quantity(row.quantity, unit: row.unitName)).mbText(.name)
                    MBSlider(value: Binding(get: { Double(quote.quantity) }, set: { (v: Double) in quantity = Int(v.rounded()) }), range: 1...Double(row.quantity), step: 1, marks: [], label: "Quantity to buy")
                        .accessibilityIdentifier("trade-quantity")
                }
            }
            figures(row: row, quote: quote)
            if row.kind == .buildingForRent { leaseTerms(row) }
            if let moves { TradeMovesList(moves: moves, forBuyer: true) }
            if let reason {
                Text(reason).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("trade-why-not")
            }
        }
        .mbSheetFooter {
            Button(buttonTitle(row, quote)) { buy(row, quote) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .disabled(quote.refusal != nil)
                .accessibilityIdentifier("trade-buy")
        }
    }

    private func tradePicture(_ row: MarketListingRow) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Color.clear
                .aspectRatio(1 / 0.5, contentMode: .fit)
                .overlay { GeometryReader { g in BrandPhoto(source: TradePicture.source(row), size: g.size, icon: TradePicture.icon(row.kind), iconSize: 32) } }
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
            TradeFairness(row: row)
        }
    }

    private func figures(row: MarketListingRow, quote: MarketBuyQuote) -> some View {
        VStack(spacing: MB.Space.s) {
            TradeFigure(label: row.kind == .buildingForRent ? "Rent a month" : (row.kind == .goods ? "Price each" : "Price"), value: store.unitPrice(row.unitPrice))
            if row.kind == .goods { TradeFigure(label: "Goods", value: store.unitPrice(quote.goodsPrice)) }
            if quote.shipping > 0 { TradeFigure(label: "Shipping", value: store.unitPrice(quote.shipping)) }
            if row.kind == .goods || row.kind == .equipmentOrVehicle { TradeFigure(label: "Delivery", value: TradeWords.arrival(days: quote.deliveryDays)) }
            TradeFigure(label: quote.isRent ? "First month, paid now" : "You pay", value: store.unitPrice(quote.total), tint: quote.refusal == nil ? MB.inkBright : MB.caution)
        }
    }

    private func leaseTerms(_ row: MarketListingRow) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Lease terms").mbText(.overline, color: MB.inkFaint)
            Text("Rent is paid every month for \(TradeWords.months(row.leaseTermMonths ?? 12)). Either side can end it with one month of notice. Two missed months let the landlord evict you. No subletting.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func buttonTitle(_ row: MarketListingRow, _ quote: MarketBuyQuote) -> String {
        switch row.kind {
        case .buildingForRent: return "Rent for \(store.unitPrice(quote.total)) a month"
        case .wholeBusiness: return "Buy the business for \(store.unitPrice(quote.total))"
        case .businessShare: return "Buy \(TradeWords.share(row.sharePercent ?? 0)) for \(store.unitPrice(quote.total))"
        default: return "Buy for \(store.unitPrice(quote.total))"
        }
    }

    private var doneButton: some View {
        Button("Done") { popupClose?() }
            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            .accessibilityIdentifier("trade-done")
    }

    private func buy(_ row: MarketListingRow, _ quote: MarketBuyQuote) {
        let id: Int = row.id
        let amount: Int? = row.kind == .goods ? quote.quantity : nil
        let title: String = row.title
        let kind: ListingKind = row.kind
        let assets: [AssetRef] = row.assets
        let days: Int = quote.deliveryDays
        Task {
            refusal = await store.tradeActOnline(kind == .buildingForRent ? "Rented." : "Bought.", { await PlayerMarketGateway.shared.buy(store: store, listingID: id, quantity: amount) }, then: { (_: MarketActionResult) in
                bought = TradeBought(title: title, kind: kind, assets: assets, arrivalDays: days)
            })
        }
    }
}

struct TradeBoughtView: View {
    var bought: TradeBought
    var showMachines: () -> Void
    @Environment(GameStore.self) private var store
    @State private var refusal: String?

    var body: some View {
        let machine: MarketOwnedMachine? = bought.kind == .equipmentOrVehicle ? bought.assets.first.flatMap { ref in store.engine?.marketOwnedMachines().first { $0.ref == ref } } : nil
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Text(bought.kind == .buildingForRent ? "Rented: \(bought.title)" : "Bought: \(bought.title)").mbText(.cardTitle)
                .accessibilityIdentifier("trade-bought")
            if bought.kind == .goods || bought.kind == .equipmentOrVehicle {
                Text(TradeWords.arrival(days: bought.arrivalDays) + ".").mbText(.body, color: MB.inkSoft)
            }
            if let machine { putToWork(machine) }
        }
    }

    @ViewBuilder private func putToWork(_ machine: MarketOwnedMachine) -> some View {
        switch machine.state {
        case .inTransit(let days):
            Text("Once it arrives in \(days) \(days == 1 ? "day" : "days"), put it to work from Machines and vehicles.").mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            Button("See my machines") { showMachines() }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("trade-see-machines")
        case .idle:
            if machine.attachTargets.isEmpty {
                Text("You have no business that can use it yet.").mbText(.caption, color: MB.inkSoft)
            }
            ForEach(machine.attachTargets) { (target: MarketAttachTarget) in
                Button("Put it to work in \(target.name)") { attach(machine.ref, target.id) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("trade-put-to-work-\(target.id)")
            }
            if let refusal { Text(refusal).mbText(.caption, color: MB.caution) }
        case .working(_, let name):
            Text("Working in \(name).").mbText(.caption, color: MB.gain)
        }
    }

    private func attach(_ ref: AssetRef, _ companyID: Int) {
        refusal = store.tradeAct("Put to work.", { (e: inout GameEngine) -> MarketActionResult in e.attachToBusiness(ref, companyID: companyID) })
    }
}

struct TradeMovesList: View {
    var moves: MarketBusinessMoves
    var forBuyer: Bool
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(forBuyer ? "What moves to you" : "What moves to the buyer").mbText(.overline, color: MB.inkFaint)
            group("Buildings", moves.buildings + moves.leasedPremises.map { $0 + " (lease moves too)" })
            group("Machines and vehicles", moves.machines)
            if moves.staffCount > 0 { TradeFigure(label: "Staff", value: "\(moves.staffCount)") }
            if moves.loanCount > 0 {
                Text("Loans of \(store.unitPrice(moves.loanBalance)) stay with the seller.").mbText(.caption, color: MB.inkSoft)
            } else {
                Text("No loans are tied to it.").mbText(.caption, color: MB.inkSoft)
            }
        }
    }

    @ViewBuilder private func group(_ title: String, _ names: [String]) -> some View {
        if !names.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.name)
                ForEach(names.indices, id: \.self) { (index: Int) in
                    Text(names[index]).mbText(.caption, color: MB.inkSoft)
                }
            }
        }
    }
}
