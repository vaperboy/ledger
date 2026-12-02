import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

extension TechProApp {
    private var shelfKey: String {
        switch shelf {
        case .all: return "all"
        case .sale: return "sale"
        case .dept(let c): return c.rawValue
        }
    }

    private var shelfIcon: MBIcon {
        switch shelf {
        case .all: return .storefront
        case .sale: return .tag
        case .dept(let c): return c.mbIcon
        }
    }

    @ViewBuilder var productsTab: some View {
        let key: String = "tp.shelf.\(companyID).\(shelfKey).\(sort.rawValue).\(query)"
        if let s = store.summary(key, { (e: GameEngine) -> TechProShelfSummary in
            TechProShelfSummary.make(e, companyID: companyID, shelf: shelf, sort: sort, query: query)
        }) {
            MBScroll {
                PhoneMasthead(app: .techPro, kicker: "Shelf", title: shelf.title, detail: s.countLine) {
                    MBIconTile(icon: shelfIcon, accent: PhoneApp.techPro.mbAccent, size: 44)
                }
                HStack(spacing: MB.Space.s) {
                    MBIconView(.magnifier, size: MB.Icon.m, color: MB.inkSoft)
                    MBField(text: $query, placeholder: "Search products")
                        .accessibilityIdentifier("tp-search")
                }
                shelfChips(s)
                sortChips
                if s.tiles.isEmpty {
                    MBEmptyState(drawing: .emptySearch, title: "Nothing matches.", actionTitle: "Show everything", action: { shelf = .all; query = "" })
                        .frame(maxWidth: .infinity, minHeight: 280)
                        .accessibilityIdentifier("tp-shelf-empty")
                } else {
                    tileGrid(s.tiles)
                }
            }
            .accessibilityIdentifier("tp-products")
        } else {
            Color.clear
        }
    }

    private func shelfChips(_ s: TechProShelfSummary) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.s) {
                MBChip(title: TechShelf.all.title, isSelected: shelf == .all) { shelf = .all }
                    .accessibilityIdentifier("tp-shelf-all")
                MBChip(title: TechShelf.sale.title, isSelected: shelf == .sale) { shelf = .sale }
                    .accessibilityIdentifier("tp-shelf-sale")
                ForEach(s.departments, id: \.self) { (c: TechCategory) in
                    MBChip(title: c.rawValue, icon: c.mbIcon, isSelected: shelf == .dept(c)) { shelf = .dept(c) }
                        .accessibilityIdentifier("tp-shelf-\(c.rawValue)")
                }
            }
            .padding(.horizontal, MB.Space.page)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -MB.Space.page)
    }

    private var sortChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.s) {
                ForEach(PriceSort.allCases, id: \.self) { (p: PriceSort) in
                    MBChip(title: p.rawValue, icon: p == sort ? .sort : nil, isSelected: p == sort) { sort = p }
                        .accessibilityIdentifier("tp-sort-\(p)")
                }
            }
            .padding(.horizontal, MB.Space.page)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -MB.Space.page)
    }

    @ViewBuilder var ordersTab: some View {
        let summary: TechProOrdersSummary? = store.summary("tp.orders", { (e: GameEngine) -> TechProOrdersSummary in
            TechProOrdersSummary.make(e, fresh: { (id: Int) -> Bool in !store.messageItemIDs(.techPro, companyID: id).isEmpty })
        })
        if let s = summary, !s.rows.isEmpty {
            let coming: Int = s.rows.filter { (r: TechProOrdersSummary.Row) -> Bool in !r.delivered }.count
            MBScroll {
                HStack {
                    Text(coming == 0 ? "All delivered" : (coming == 1 ? "1 on its way" : "\(coming) on their way")).mbText(.cardTitle)
                    Spacer(minLength: MB.Space.s)
                    Text(s.rows.count == 1 ? "1 order" : "\(s.rows.count) orders").mbText(.caption)
                }
                VStack(spacing: 0) {
                    ForEach(Array(s.rows.enumerated()), id: \.element.id) { (n: Int, r: TechProOrdersSummary.Row) in
                        if n > 0 { MBHairline() }
                        orderRow(r)
                    }
                }
                .padding(.horizontal, MB.Space.l)
                .mbCard()
            }
            .accessibilityIdentifier("tp-orders")
        } else {
            MBEmptyState(drawing: .emptyBasket, title: "No orders yet. What you buy shows here with its delivery date.", actionTitle: "Go to the store", action: { tab = .store })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("tp-orders")
        }
    }

    private func orderRow(_ r: TechProOrdersSummary.Row) -> some View {
        MBRow(title: r.items, subtitle: "#\(r.id) \u{00B7} \(r.company) \u{00B7} \(r.carrier)", isNew: r.fresh, leading: {
            MBIconView(r.delivered ? .check : .truck, size: MB.Icon.l, color: r.delivered ? MB.gain : MB.brass)
        }, trailing: {
            VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                Text(r.delivered ? "Delivered" : "Arrives").mbText(.caption, color: r.delivered ? MB.gain : MB.inkFaint)
                Text(r.deliveryText).mbText(.rowFigure).lineLimit(1)
            }
        })
        .accessibilityIdentifier("tp-order-\(r.id)")
    }

    @ViewBuilder var checkoutPage: some View {
        let key: String = TechProCheckoutSummary.key(companyID, delivery, basket) + "." + basket.map { (l: StoreOrders.Line) -> String in String(l.quantity) }.joined(separator: ",")
        if let s = store.summary(key, { (e: GameEngine) -> TechProCheckoutSummary in
            TechProCheckoutSummary.make(e, companyID: companyID, lines: basket, delivery: delivery)
        }) {
            MBScroll {
                if s.payers.count > 1 {
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        Text("Paid by").mbText(.caption)
                        BrandPayerChips(choices: s.payers, selected: companyID) { (id: Int) in select(id) }
                    }
                }
                basketCard(s)
                if s.needsShipping {
                    deliveryCard(s)
                } else {
                    MBRow(title: "Digital delivery", subtitle: "Licences and plans arrive at once.") {
                        Text("Free").mbText(.rowFigure)
                    }
                    .padding(.horizontal, MB.Space.l)
                    .mbCard()
                }
                totalsCard(s)
            }
            .accessibilityIdentifier("tp-checkout-page")
            .safeAreaInset(edge: .bottom, spacing: 0) {
                BrandPayBar(total: s.chargeNow, currencyCode: s.currencyCode, caption: s.arrives.isEmpty ? "Due now" : "Due now \u{00B7} " + s.arrives,
                            holdTitle: "Hold to pay", blockedReason: s.available ? nil : "Something in the basket is not on offer any more.",
                            askBelow: s.askBelow, identifier: "tp-pay") { await payOrder(s) }
            }
        }
    }

    private func basketCard(_ s: TechProCheckoutSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(basket.count == 1 ? "1 item" : "\(basket.count) items").mbText(.cardTitle)
                .padding(.top, MB.Space.l)
            ForEach(Array(s.lines.enumerated()), id: \.element.id) { (n: Int, l: TechProCheckoutSummary.LineView) in
                if n > 0 { MBHairline() }
                MBRow(title: l.name, subtitle: l.note.isEmpty ? l.subtitle : l.subtitle + " \u{00B7} " + l.note, leading: {
                    ArtImage(source: l.photo, size: CGSize(width: MBRowMetrics.slot, height: MBRowMetrics.slot), shape: .rounded(0.22)) {
                        MBIconView(.cart, size: MB.Icon.m, color: MB.brass)
                            .frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
                            .background(MB.well)
                    }
                }, trailing: {
                    HStack(spacing: MB.Space.s) {
                        Text(l.price).mbText(.rowFigure).lineLimit(1)
                        MBRoundButton(icon: .close, label: "Remove \(l.name)", size: 32) { removeLine(l.id) }
                            .accessibilityIdentifier("tp-remove-\(l.id)")
                    }
                })
            }
        }
        .padding(.horizontal, MB.Space.l)
        .mbCard()
    }

    private func deliveryCard(_ s: TechProCheckoutSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Delivery").mbText(.cardTitle)
                .padding(.top, MB.Space.l)
            ForEach(Array(s.options.enumerated()), id: \.element.id) { (n: Int, o: TechProCheckoutSummary.Option) in
                if n > 0 { MBHairline() }
                Button { MBHaptics.play(.select); delivery = o.delivery } label: {
                    MBRow(title: o.title, subtitle: o.arrives) {
                        HStack(spacing: MB.Space.s) {
                            Text(o.price).mbText(.rowFigure)
                            MBIconView(.check, size: MB.Icon.m, color: MB.brass).opacity(o.delivery == s.chosen ? 1 : 0)
                        }
                    }
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityAddTraits(o.delivery == s.chosen ? .isSelected : [])
                .accessibilityIdentifier("tp-delivery-\(o.id)")
            }
        }
        .padding(.horizontal, MB.Space.l)
        .mbCard()
    }

    private func totalsCard(_ s: TechProCheckoutSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            MBRow(title: "Delivery", subtitle: s.carrier.isEmpty ? nil : s.carrier) { Text(s.shippingText).mbText(.rowFigure) }
            if s.monthly > 0 {
                MBHairline()
                MBRow(title: "Then every month") { Text(s.monthlyText).mbText(.rowFigure) }
            }
        }
        .padding(.horizontal, MB.Space.l)
        .mbCard()
        .accessibilityIdentifier("tp-store-account")
    }

    private func removeLine(_ id: String) {
        MBHaptics.play(.tick)
        withAnimation(MBMotion.exit) { basket.removeAll { (l: StoreOrders.Line) -> Bool in l.id == id } }
        if basket.isEmpty { step = basketFrom == .checkout ? .browse : basketFrom }
    }

    @MainActor private func payOrder(_ s: TechProCheckoutSummary) async -> BrandPayResult {
        let lines: [StoreOrders.Line] = basket
        let how: StoreOrders.Delivery = s.chosen
        let id: Int = companyID
        let outcome: StoreOrders.PlaceOutcome? = store.act { (e: inout GameEngine) -> StoreOrders.PlaceOutcome in
            e.placeStoreOrder(companyID: id, lines: lines, delivery: how, receiptCompanyID: id)
        }
        switch outcome {
        case .placed(let number, _, let total)?:
            Task { @MainActor in
                await MBMotion.sleep(0.9)
                basket = []
                step = .browse
                tab = .orders
            }
            let summary = MBReceiptSummary(id: "tp-order-" + number, app: .techPro, brand: "TechPro", lines: s.receiptLines, total: total, totalCaption: "Paid now",
                                           currencyCode: s.currencyCode, dateText: s.dateText, reference: "#" + number, targetID: "tp-tab-orders")
            return .paid(summary)
        case .notEnoughCash(let missing)?:
            let cur: Currency? = MBReceiptMoney.currency(s.currencyCode, store)
            return .refused("\(s.companyName) is short by \(cur.map { (c: Currency) -> String in c.tidyShort(missing) } ?? String(Int(missing))).")
        default:
            return .refused("The order could not be placed. Something in it is not on offer any more.")
        }
    }
}
