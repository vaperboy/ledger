import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct DeskRequestTarget: Equatable {
    var sellerID: String
    var companyKey: String
    var companyName: String
    var product: String
}

struct SellerPriceList: View {
    @Environment(GameStore.self) private var store
    var target: DeskRequestTarget
    @State private var rows: [DeskPriceRow] = []
    @State private var loaded = false
    @State private var requesting = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if !rows.isEmpty, let e = store.engine {
                Text("Price list").mbText(.overline, color: MB.inkSoft).accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { (n: Int, r: DeskPriceRow) in
                        if n > 0 { MBHairline() }
                        MBRow(title: PlayerDealsStore.productName(r.product), subtitle: "\(r.stock) in stock", trailing: {
                            MBMoney(amount: r.price * e.settlementRate(r.currency), currency: e.homeCurrency, role: .rowFigure)
                        })
                        .accessibilityIdentifier("price-list-\(r.product)")
                    }
                }
            }
            Button("Request an order") { requesting = true }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .disabled(!loaded)
                .accessibilityIdentifier("order-request-open")
        }
        .task(id: target.sellerID + target.companyKey) {
            rows = await PlayerDealsStore.shared.priceLists(sellerID: target.sellerID, companyKey: target.companyKey)
            loaded = true
        }
        .mbSheet(isPresented: $requesting, detent: .fit) {
            DeskRequestSheet(target: target, prices: rows).environment(store)
        }
    }
}

struct DeskRequestSheet: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var target: DeskRequestTarget
    var prices: [DeskPriceRow]
    @State private var buyerID: Int?
    @State private var productID: String?
    @State private var quantity = 10.0
    @State private var pricePercent = 100.0
    @State private var deliveryWeeks = 1.0
    @State private var units = 10.0
    @State private var discount = 5.0
    @State private var weeks = 8.0
    @State private var sending = false
    @State private var problem: String?

    private var buyers: [Company] { store.engine?.state.companies.filter { (c: Company) -> Bool in c.status.isLive } ?? [] }
    private var chosen: DeskPriceRow? { prices.first { (r: DeskPriceRow) -> Bool in r.product == productID } ?? prices.first }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(target.companyName).mbText(.cardTitle).lineLimit(2)
            if buyers.isEmpty {
                Text("You need a company of your own to place an order.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            } else {
                if buyers.count > 1 {
                    MBSegmented(selection: buyerBinding, items: buyers.map { (c: Company) -> Int in c.id }, title: { (id: Int) -> String in name(id) }, style: .tabs, label: "Ordering company")
                }
                if let row = chosen { goods(row) } else { volume }
                if let problem { Text(problem).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
                Button("Send request") { send() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .environment(\.mbButtonLoading, sending)
                    .disabled(sending)
                    .accessibilityIdentifier("order-request-send")
            }
        }
        .mbSheetTitle("Request an order")
        .onAppear {
            if buyerID == nil { buyerID = buyers.first?.id }
            if productID == nil { productID = prices.first?.product }
        }
    }

    @ViewBuilder private func goods(_ row: DeskPriceRow) -> some View {
        if prices.count > 1 {
            MBSegmented(selection: productBinding, items: prices.map { (r: DeskPriceRow) -> String in r.product },
                        title: { (p: String) -> String in PlayerDealsStore.productName(p) }, style: .tabs, label: "Product")
        } else {
            line("Product", PlayerDealsStore.productName(row.product))
        }
        if let e = store.engine {
            HStack {
                Text("Their price").mbText(.body, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                MBMoney(amount: row.price * e.settlementRate(row.currency), currency: e.homeCurrency, role: .rowFigure)
            }
        }
        stepper("Units", value: $quantity, range: 1...Double(max(1, min(row.stock, 10_000))), unit: " units", label: "Units to order")
        stepper("You offer", value: $pricePercent, range: 50...200, unit: "% of their price", label: "Share of their price")
        stepper("Delivery", value: $deliveryWeeks, range: 1...8, unit: " weeks", label: "Weeks until delivery")
    }

    @ViewBuilder private var volume: some View {
        line("Product", PlayerDealsStore.productName(target.product))
        stepper("Per week", value: $units, range: 1...500, unit: " units", label: "Units per week")
        stepper("Price", value: $discount, range: 0...40, unit: "% off list", label: "Discount on the list price")
        stepper("For", value: $weeks, range: 1...52, unit: " weeks", label: "Weeks")
    }

    private var buyerBinding: Binding<Int> {
        Binding<Int>(get: { buyerID ?? buyers.first?.id ?? 0 }, set: { (v: Int) in buyerID = v })
    }

    private var productBinding: Binding<String> {
        Binding<String>(get: { productID ?? prices.first?.product ?? "" }, set: { (v: String) in productID = v })
    }

    private func name(_ id: Int) -> String { buyers.first(where: { (c: Company) -> Bool in c.id == id })?.name ?? "" }

    private func line(_ label: String, _ detail: String) -> some View {
        HStack {
            Text(label).mbText(.body, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Text(detail).mbText(.bodyStrong).lineLimit(1)
        }
    }

    private func stepper(_ label: String, value: Binding<Double>, range: ClosedRange<Double>, unit: String, label accessibility: String) -> some View {
        HStack {
            Text(label).mbText(.body, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            MBStepper(value: value, range: range, step: 1, unit: unit, label: accessibility)
        }
    }

    private func draft(_ e: GameEngine, _ co: Company) -> DeskRequestDraft {
        var d = DeskRequestDraft(kind: "volume", sellerID: target.sellerID, sellerKey: target.companyKey, buyerKey: SupabaseSupply.companyKey(co.id))
        if let row = chosen {
            let price: Double = (row.price * pricePercent / 100 * 100).rounded() / 100
            d.kind = "goods"
            d.product = row.product
            d.quantity = Int(quantity)
            d.price = price
            d.days = Int(deliveryWeeks) * 7
            d.cash = max(0, (co.cash / max(0.0001, e.settlementRate(row.currency)) * 100).rounded() / 100)
        } else {
            d.units = units
            d.discount = discount / 100
            d.weeks = Int(weeks)
        }
        return d
    }

    private func send() {
        guard let e = store.engine, let co = e.state.company(buyerID ?? buyers.first?.id ?? 0), !sending else { return }
        let request: DeskRequestDraft = draft(e, co)
        let name: String = target.companyName
        sending = true
        problem = nil
        Task {
            do {
                let deal: String = try await PlayerDealsStore.shared.sendDeskRequest(request)
                MBHaptics.play(.tick)
                store.tell("Order requested", "Your request went to \(name).", tone: "good")
                dismiss()
                if !deal.isEmpty { store.push(.dealChat(deal, name)) }
            } catch {
                sending = false
                problem = error.localizedDescription
            }
        }
    }
}
