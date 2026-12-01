import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum TechPhotos {
    static func vehicle(model: String) -> String {
        switch model {
        case "van_s", "van_l", "ev_van", "van_box", "taxi_xl", "minibus", "foodtruck": return "techpro-van"
        case "pickup": return "techpro-pickup"
        case "car_s", "car_ev", "taxi_ev", "taxi_cmf": return "techpro-car"
        case "car_lux", "taxi_prm": return "techpro-premium"
        default: return ""
        }
    }
}

enum TechProMode: Hashable, Sendable { case buy, lease }

struct TechSupplier: Equatable, Identifiable, Sendable {
    var key: String
    var title: String
    var sub: String
    var price: Double
    var priceText: String
    var deal: Int
    var rating: Double
    var reviews: Int
    var reliability: String
    var photo: ArtSource?
    var icon: MBIcon
    var id: String { key }
}

struct TechFact: Equatable, Identifiable, Sendable {
    var label: String
    var value: String
    var loss = false
    var id: String { label }
}

struct TechPlan: Equatable, Identifiable, Sendable {
    var index: Int
    var name: String
    var detail: String
    var priceText: String
    var ok: Bool
    var recommended: Bool
    var line: StoreOrders.Line
    var id: Int { index }
}

struct TechListing: Equatable, Identifiable, Sendable {
    var id: String
    var itemID: String
    var itemName: String
    var sellerID: Int
    var sellerName: String
    var price: Double
    var priceText: String
}

struct TechSoftOffer: Equatable, Identifiable, Sendable {
    var id: Int
    var name: String
    var producer: String
    var line: String
    var priceText: String
    var cost: Double
    var tested: Bool
}

struct TechPurchase: Equatable, Sendable {
    var line: StoreOrders.Line
    var value: String
    var caption: String
    var ok: Bool
}

struct TechProItemSummary: ScreenSummary {
    var found: Bool
    var companyID: Int
    var companyName: String
    var currencyCode: String
    var askBelow: Double
    var dateText: String
    var name: String
    var kindLine: String
    var ownedLine: String
    var ownedState: MBStatusPill.State
    var dealLine: String
    var suppliers: [TechSupplier]
    var chosenKey: String
    var chosen: TechSupplier?
    var modes: [TechProMode]
    var mode: TechProMode
    var buyTitle: String
    var one: Bool
    var quantity: Int
    var canFinance: Bool
    var finance: Bool
    var plans: [TechPlan]
    var plansNote: String
    var facts: [TechFact]
    var listings: [TechListing]
    var softOffers: [TechSoftOffer]
    var purchase: TechPurchase?
    var addTitle: String
    var addBlocked: String?
    var equipmentID: String

    static func missing(_ id: String) -> TechProItemSummary {
        TechProItemSummary(found: false, companyID: 0, companyName: "", currencyCode: "", askBelow: 0, dateText: "", name: "", kindLine: "", ownedLine: "", ownedState: .closed, dealLine: "",
                           suppliers: [], chosenKey: "", chosen: nil, modes: [.buy], mode: .buy, buyTitle: "Buy", one: false, quantity: 1, canFinance: false, finance: false, plans: [],
                           plansNote: "", facts: [], listings: [], softOffers: [], purchase: nil, addTitle: "Add to basket", addBlocked: nil, equipmentID: id)
    }

    static func make(_ e: GameEngine, companyID: Int, equipmentID: String, supplierKey: String, mode: TechProMode, quantity: Int, finance: Bool) -> TechProItemSummary {
        guard let co = e.state.company(companyID),
              let need = e.equipmentNeeds(companyID: companyID).first(where: { (n: EquipmentMarket.Need) -> Bool in n.equipmentID == equipmentID }) else { return missing(equipmentID) }
        let cur: Currency = e.currency(for: co)
        let offers: [EquipmentMarket.Offer] = e.equipmentOffers(companyID: companyID, equipmentID: equipmentID)
        let vehicles: [EquipmentMarket.VehicleOffer] = need.isVehicle ? e.vehicleOffers(companyID: companyID, equipmentID: equipmentID) : []
        let ownSoft: [SoftwareProducts.Offer] = need.kind == "soft" ? e.ownSoftwareOffers(buyerID: companyID, equipmentName: need.name) : []
        let mine: [OwnListing] = e.ownCompanyListings(forBuyer: companyID).filter { (l: OwnListing) -> Bool in l.equipmentID == equipmentID }
        let suppliers: [TechSupplier] = rows(e, co, need, cur, offers, vehicles, ownSoft, mine)
        let picked: TechSupplier? = suppliers.first { (s: TechSupplier) -> Bool in s.key == supplierKey } ?? suppliers.first { (s: TechSupplier) -> Bool in s.key != "mk" && s.key != "own" && s.key != "co" } ?? suppliers.first
        let key: String = picked?.key ?? ""
        let one: Bool = need.kind == "soft" || need.kind == "svc"
        let isOwn: Bool = key == "own" || key == "co"
        let modes: [TechProMode] = [.buy] + (need.canLease && !isOwn && key != "mk" ? [TechProMode.lease] : [])
        let current: TechProMode = modes.contains(mode) ? mode : .buy
        let qty: Int = one ? 1 : (quantity > 0 ? quantity : max(1, Int(need.need - need.have - need.leased)))
        let rest: String = String(key.dropFirst())
        let have: Int = Int(saturating: (need.have + need.leased).rounded())
        let short: Bool = need.need > 0 && Double(have) < need.need
        var facts: [TechFact] = []
        var plans: [TechPlan] = []
        var canFinance = false
        var purchase: TechPurchase?
        let lease: Bool = current == .lease
        if key.hasPrefix("v"), let o = vehicles.first(where: { (x: EquipmentMarket.VehicleOffer) -> Bool in x.id == rest }) {
            let price: Double = e.vehiclePrice(modelID: o.modelID, factor: o.priceFactor)
            let sale: StoreDeals.Deal = e.vehicleDeal(modelID: o.modelID, factor: o.priceFactor)
            facts = [TechFact(label: "Price new", value: cur.tidyShort(price)), TechFact(label: "Model", value: o.modelName),
                     TechFact(label: "Rating", value: ratingText(o.rating, o.reviews)), TechFact(label: "Reliability", value: reliabilityWord(o.reliability))]
            if sale.isOn { facts.append(TechFact(label: sale.label, value: "\u{2212}\(sale.percentOff)%", loss: true)) }
            canFinance = !lease
            let useFinance: Bool = finance && canFinance
            let pay: EquipmentMarket.Payment = lease ? .lease : (useFinance ? .finance : .cash)
            let line = StoreOrders.Line(kind: .vehicle, equipmentID: equipmentID, vehicleOfferID: o.id, payment: pay)
            let value: String = lease ? cur.tidyShort(EquipmentMarket.vehicleLeaseMonthly(price: price)) + "/mo" : cur.tidyShort(useFinance ? price * 0.2 : price)
            let caption: String = lease ? "lease, 3 years" : (useFinance ? "down now, loan for the rest" : "total")
            purchase = TechPurchase(line: line, value: value, caption: caption, ok: e.storeQuote(companyID: companyID, lines: [line], delivery: .standard) != nil)
        } else if key.hasPrefix("n"), let o = offers.first(where: { (x: EquipmentMarket.Offer) -> Bool in String(x.index) == rest }) {
            if need.subscription && current == .buy {
                plans = e.subscriptionPlans(companyID: companyID, equipmentID: equipmentID, offer: o).map { (p: EquipmentMarket.Plan) -> TechPlan in
                    let line = StoreOrders.Line(kind: .plan, equipmentID: equipmentID, offerIndex: o.index, plan: p.index)
                    let users: String = p.maxUsers > 1_000_000 ? "Any number of users" : "Up to \(p.maxUsers) users"
                    let ok: Bool = e.storeQuote(companyID: companyID, lines: [line], delivery: .standard) != nil
                    return TechPlan(index: p.index, name: p.name, detail: ok ? users : users + " \u{00B7} not on offer now", priceText: cur.tidyShort(p.monthlyFee) + "/mo", ok: ok,
                                    recommended: p.recommended, line: line)
                }
            } else {
                let unit: Double = e.equipmentPrice(companyID: companyID, equipmentID: equipmentID, factor: o.priceFactor, vendorID: o.vendorID)
                let sale: StoreDeals.Deal = e.equipmentDeal(equipmentID: equipmentID, vendorID: o.vendorID)
                let perf: Int = Int(saturating: ((o.performance - 1) * 100).rounded())
                let total: Double = unit * Double(qty)
                facts = [TechFact(label: "Price each", value: cur.tidyShort(unit)), TechFact(label: "Seller", value: o.seller), TechFact(label: "Class", value: o.className),
                         TechFact(label: "Rating", value: ratingText(o.rating, o.reviews)), TechFact(label: "Output", value: (o.performance >= 1 ? "+" : "") + "\(perf)%"),
                         TechFact(label: "Reliability", value: reliabilityWord(o.reliability))]
                if sale.isOn { facts.append(TechFact(label: sale.label, value: "\u{2212}\(sale.percentOff)%", loss: true)) }
                canFinance = !lease && e.canFinance(companyID: companyID, equipmentID: equipmentID, total: total)
                let useFinance: Bool = finance && canFinance
                let pay: EquipmentMarket.Payment = lease ? .lease : (useFinance ? .finance : .cash)
                let line = StoreOrders.Line(kind: .new, equipmentID: equipmentID, quantity: qty, offerIndex: o.index, payment: pay)
                let value: String = lease ? cur.tidyShort(EquipmentMarket.leaseMonthly(price: total)) + "/mo" : cur.tidyShort(useFinance ? total * 0.2 : total)
                let caption: String = lease ? "lease, 3 years, service included" : (useFinance ? "down now, loan for the rest" : (qty == 1 ? "total" : "total for \(qty)"))
                purchase = TechPurchase(line: line, value: value, caption: caption, ok: e.storeQuote(companyID: companyID, lines: [line], delivery: .standard) != nil)
            }
        }
        let listings: [TechListing] = key == "co" ? mine.map { (l: OwnListing) -> TechListing in
            TechListing(id: l.id, itemID: l.itemID, itemName: l.itemName, sellerID: l.sellerID, sellerName: l.sellerName, price: l.price, priceText: cur.tidyShort(l.price))
        } : []
        let soft: [TechSoftOffer] = key == "own" ? ownSoft.map { (o: SoftwareProducts.Offer) -> TechSoftOffer in
            let producer: String = e.state.company(o.producerID)?.name ?? "your company"
            return TechSoftOffer(id: o.producerID, name: o.name, producer: producer,
                                 line: "Built by \(producer) \u{00B7} \(o.modelName.lowercased())" + (o.tested ? " \u{00B7} test version: less reliable" : ""),
                                 priceText: o.cost == 0 ? "free" : cur.tidyShort(o.cost) + (o.monthly ? "/mo" : ""), cost: o.cost, tested: o.tested)
        } : []
        let kind: String = EquipmentMarket.kindName(need.kind) + " \u{00B7} lasts about \(Int(need.lifeYears)) years" + (need.warrantyYears > 0 ? " \u{00B7} \(Int(need.warrantyYears)) yr warranty" : "")
        let ownedLine: String = need.need > 0 ? "You have \(have) of \(Int(need.need)) needed" : (have > 0 ? "You have \(have)" : "You have none yet")
        let buyTitle: String = one ? (need.subscription ? "Plans" : "Licences") : "Buy"
        return TechProItemSummary(found: true, companyID: companyID, companyName: co.name, currencyCode: cur.country.currencyCode,
                                  askBelow: ConfirmThreshold.limit(step: ConfirmThreshold.step, currency: cur), dateText: BrandMoney.dateText(week: e.state.week, day: 0),
                                  name: need.name, kindLine: kind, ownedLine: ownedLine, ownedState: short ? .tight : (have > 0 ? .ok : .closed),
                                  dealLine: need.dealPercent > 0 ? "\(need.dealLabel): up to \(need.dealPercent)% off, already in the prices" : "",
                                  suppliers: suppliers, chosenKey: key, chosen: picked, modes: modes, mode: current, buyTitle: buyTitle, one: one, quantity: qty,
                                  canFinance: canFinance, finance: finance && canFinance, plans: plans, plansNote: need.subscription ? "Priced by users: you have \(EquipmentMarket.users(co))." : "",
                                  facts: facts, listings: listings, softOffers: soft, purchase: purchase, addTitle: lease ? "Add lease" : "Add to basket",
                                  addBlocked: (purchase?.ok ?? true) ? nil : "Not on offer now.", equipmentID: equipmentID)
    }

    private static func ratingText(_ r: Double, _ n: Int) -> String { String(format: "%.1f", r) + " (\(n))" }

    private static func reliabilityWord(_ r: Double) -> String { r < 0.85 ? "excellent" : r < 1.05 ? "good" : r < 1.25 ? "fair" : "poor" }

    private static func rows(_ e: GameEngine, _ co: Company, _ need: EquipmentMarket.Need, _ cur: Currency, _ offers: [EquipmentMarket.Offer], _ vehicles: [EquipmentMarket.VehicleOffer],
                             _ ownSoft: [SoftwareProducts.Offer], _ mine: [OwnListing]) -> [TechSupplier] {
        var out: [TechSupplier] = []
        let icon: MBIcon = TechCategory.of(need).mbIcon
        let photo: ArtSource? = ArtAsset.source(ArtAsset.equipment(need.equipmentID, trade: co.type))
        if need.isVehicle {
            for o in vehicles {
                let p: Double = e.vehiclePrice(modelID: o.modelID, factor: o.priceFactor)
                let sale: StoreDeals.Deal = e.vehicleDeal(modelID: o.modelID, factor: o.priceFactor)
                out.append(TechSupplier(key: "v" + o.id, title: o.name, sub: o.modelName + " \u{00B7} reliability " + reliabilityWord(o.reliability), price: p, priceText: "from " + cur.tidyShort(p),
                                        deal: sale.isOn ? sale.percentOff : 0, rating: o.rating, reviews: o.reviews, reliability: reliabilityWord(o.reliability),
                                        photo: ArtAsset.source(TechPhotos.vehicle(model: o.modelID)), icon: .truck))
            }
        } else if need.subscription {
            for o in offers where o.cls == 1 {
                let low: Double = e.subscriptionPlans(companyID: co.id, equipmentID: need.equipmentID, offer: o).map { (p: EquipmentMarket.Plan) -> Double in p.monthlyFee }.min() ?? 0
                out.append(TechSupplier(key: "n\(o.index)", title: o.name, sub: "\(o.reviews) reviews", price: low, priceText: "from " + cur.tidyShort(low) + "/mo", deal: 0,
                                        rating: o.rating, reviews: o.reviews, reliability: reliabilityWord(o.reliability), photo: photo, icon: icon))
            }
        } else {
            for o in offers {
                let p: Double = e.equipmentPrice(companyID: co.id, equipmentID: need.equipmentID, factor: o.priceFactor, vendorID: o.vendorID)
                let sale: StoreDeals.Deal = e.equipmentDeal(equipmentID: need.equipmentID, vendorID: o.vendorID)
                out.append(TechSupplier(key: "n\(o.index)", title: o.name, sub: o.className + " \u{00B7} reliability " + reliabilityWord(o.reliability), price: p, priceText: "from " + cur.tidyShort(p),
                                        deal: sale.isOn ? sale.percentOff : 0, rating: o.rating, reviews: o.reviews, reliability: reliabilityWord(o.reliability), photo: photo, icon: icon))
            }
        }
        out.sort { (a: TechSupplier, b: TechSupplier) -> Bool in a.rating != b.rating ? a.rating > b.rating : a.title < b.title }
        if need.canUsed {
            out.append(TechSupplier(key: "mk", title: "Buy it used on Marketplace", sub: "Second-hand, from private sellers", price: 0, priceText: "", deal: 0, rating: 0, reviews: 0,
                                    reliability: "", photo: nil, icon: .cart))
        }
        if !ownSoft.isEmpty {
            let low: Double = ownSoft.map { (o: SoftwareProducts.Offer) -> Double in o.cost }.min() ?? 0
            out.append(TechSupplier(key: "own", title: "Your own companies", sub: ownSoft.count == 1 ? "1 product" : "\(ownSoft.count) products", price: low,
                                    priceText: low == 0 ? "free" : "from " + cur.tidyShort(low), deal: 0, rating: 5, reviews: 0, reliability: "", photo: photo, icon: icon))
        }
        if !mine.isEmpty {
            let low: Double = mine.map { (l: OwnListing) -> Double in l.price }.min() ?? 0
            out.append(TechSupplier(key: "co", title: "Your companies", sub: mine.count == 1 ? "1 item, profit stays in the group" : "\(mine.count) items, profit stays in the group", price: low,
                                    priceText: "from " + cur.tidyShort(low), deal: 0, rating: 5, reviews: 0, reliability: "", photo: photo, icon: icon))
        }
        return out
    }
}

struct TechProProduct: View {
    @Environment(GameStore.self) var store
    let summary: TechProItemSummary
    @Binding var supplierKey: String
    @Binding var mode: TechProMode
    @Binding var quantity: Int
    @Binding var finance: Bool
    var onAdd: (StoreOrders.Line) -> Void
    var onBack: () -> Void

    @Namespace private var wash
    @State private var ownPick = ""
    @State private var ownQty = 1

    var body: some View {
        let s = summary
        Group {
            if s.found {
                MBScroll { content(s) }
                    .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar(s) }
            } else {
                MBEmptyState(drawing: .nothingFound, title: "This product is not sold to this company.", actionTitle: "Back to the store", action: onBack)
            }
        }
        .accessibilityIdentifier("tp-item")
    }

    @ViewBuilder private func content(_ s: TechProItemSummary) -> some View {
        BrandHero(source: s.chosen?.photo, photoID: "tp-photo-" + s.equipmentID, namespace: wash, fallbackIcon: s.chosen?.icon ?? .laptop)
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(s.name).mbText(.screenTitle)
            Text(s.kindLine).mbText(.caption)
            MBStatusPill(text: s.ownedLine, state: s.ownedState)
            if !s.dealLine.isEmpty { Text(s.dealLine).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if s.modes.count > 1 {
            MBSegmented(selection: Binding<TechProMode>(get: { s.mode }, set: { (m: TechProMode) in mode = m; finance = false }), items: s.modes,
                        title: { (m: TechProMode) -> String in m == .buy ? s.buyTitle : "Lease" }, style: .tabs, label: "How to get it")
        }
        suppliersCard(s)
        options(s)
            .id(s.chosenKey)
            .transition(.opacity)
            .animation(.easeInOut(duration: 0.15), value: s.chosenKey)
    }

    private func suppliersCard(_ s: TechProItemSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Choose a supplier").mbText(.cardTitle)
            if s.suppliers.isEmpty {
                MBEmptyState(drawing: .nothingYet, title: "Nothing on offer right now. New offers appear as the weeks go by.", actionTitle: "Back", action: onBack)
            }
            VStack(spacing: 0) {
                ForEach(s.suppliers) { (r: TechSupplier) in
                    supplierRow(r, selected: r.key == s.chosenKey)
                }
            }
            .mbCard()
        }
    }

    private func supplierRow(_ r: TechSupplier, selected: Bool) -> some View {
        Button {
            MBHaptics.play(.select)
            if r.key == "mk" {
                store.openApp(.marketplace)
            } else {
                withAnimation(MBMotion.pill) { supplierKey = r.key }
            }
        } label: {
            MBRow(title: r.title, subtitle: r.sub, leading: {
                ArtImage(source: r.photo, size: CGSize(width: 36, height: 36)) {
                    MBIconView(r.icon, size: 18, color: MB.brass).frame(width: 36, height: 36).mbWell()
                }
            }, trailing: {
                HStack(spacing: MB.Space.s) {
                    if !r.priceText.isEmpty { Text(r.priceText).mbText(.rowFigure, color: r.deal > 0 ? MB.loss : nil).lineLimit(1).minimumScaleFactor(0.7) }
                    if r.rating > 0 && r.reviews > 0 { MBRingGauge(value: r.rating / 5, label: "Rating", tone: .brass, size: .s28) }
                }
            })
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous).fill(MB.selectedTop)
                        .overlay { RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous).stroke(MB.selectedEdge, lineWidth: 1) }
                        .matchedGeometryEffect(id: "supplier", in: wash)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("tp-supplier-\(r.key)")
    }

    @ViewBuilder private func options(_ s: TechProItemSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if s.chosenKey == "co" {
                listingsCard(s)
            } else if s.chosenKey == "own" {
                softCard(s)
            } else if !s.plans.isEmpty {
                plansCard(s)
            } else if !s.facts.isEmpty {
                VStack(spacing: 0) {
                    if !s.one {
                        MBRow(title: "Quantity", trailing: {
                            MBStepper(value: Binding<Double>(get: { Double(s.quantity) }, set: { (v: Double) in quantity = Int(v) }), range: 1...50, label: "Quantity")
                        })
                    }
                    if s.canFinance {
                        MBSegmented(selection: $finance, items: [false, true], title: { (f: Bool) -> String in f ? "Finance" : "Cash" }, style: .tabs, label: "How to pay")
                            .padding(MB.Space.m)
                    }
                    ForEach(s.facts) { (f: TechFact) in
                        MBRow(title: f.label, trailing: { Text(f.value).mbText(.rowFigure, color: f.loss ? MB.loss : nil) })
                    }
                }
                .mbCard()
            }
        }
    }

    private func plansCard(_ s: TechProItemSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Plans").mbText(.cardTitle)
            if !s.plansNote.isEmpty { Text(s.plansNote).mbText(.caption) }
            VStack(spacing: 0) {
                ForEach(s.plans) { (p: TechPlan) in
                    MBRow(title: p.name, subtitle: p.detail, trailing: {
                        HStack(spacing: MB.Space.s) {
                            Text(p.priceText).mbText(.rowFigure)
                            Button("Add") { onAdd(p.line) }
                                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                                .disabled(!p.ok)
                                .accessibilityIdentifier(p.recommended ? "tp-add" : "tp-add-plan-\(p.index)")
                        }
                    })
                }
            }
            .mbCard()
        }
    }

    private func listingsCard(_ s: TechProItemSummary) -> some View {
        let pick: String = s.listings.contains { (l: TechListing) -> Bool in l.id == ownPick } ? ownPick : (s.listings.first?.id ?? "")
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Sold by your companies").mbText(.cardTitle)
            Text("You pay the selling company; the profit stays in your group.").mbText(.caption)
            VStack(spacing: 0) {
                MBRow(title: "Quantity", trailing: {
                    MBStepper(value: Binding<Double>(get: { Double(ownQty) }, set: { (v: Double) in ownQty = Int(v) }), range: 1...99, label: "Quantity")
                })
                ForEach(s.listings) { (l: TechListing) in
                    Button { ownPick = l.id } label: {
                        MBRow(title: l.itemName, subtitle: "Sold by \(l.sellerName)", trailing: {
                            HStack(spacing: MB.Space.s) {
                                Text(l.priceText).mbText(.rowFigure)
                                if l.id == pick { MBIconView(.check, size: 16, color: MB.brass) }
                            }
                        })
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tp-listing-\(l.id)")
                }
            }
            .mbCard()
        }
    }

    private func softCard(_ s: TechProItemSummary) -> some View {
        let pick: Int? = s.softOffers.contains { (o: TechSoftOffer) -> Bool in String(o.id) == ownPick } ? Int(ownPick) : s.softOffers.first?.id
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("From your own companies").mbText(.cardTitle)
            VStack(spacing: 0) {
                ForEach(s.softOffers) { (o: TechSoftOffer) in
                    Button { ownPick = String(o.id) } label: {
                        MBRow(title: o.name, subtitle: o.line, trailing: {
                            HStack(spacing: MB.Space.s) {
                                Text(o.priceText).mbText(.rowFigure)
                                if o.id == pick { MBIconView(.check, size: 16, color: MB.brass) }
                            }
                        })
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tp-own-\(o.id)")
                }
            }
            .mbCard()
        }
    }

    @ViewBuilder private func bottomBar(_ s: TechProItemSummary) -> some View {
        if s.chosenKey == "co", let l = s.listings.first(where: { (x: TechListing) -> Bool in x.id == ownPick }) ?? s.listings.first {
            BrandPayBar(total: l.price * Double(ownQty), currencyCode: s.currencyCode, caption: "From \(l.sellerName)", holdTitle: "Hold to buy", blockedReason: nil,
                        askBelow: s.askBelow, identifier: "tp-pay-own") { await payListing(s, l) }
        } else if s.chosenKey == "own", let o = s.softOffers.first(where: { (x: TechSoftOffer) -> Bool in String(x.id) == ownPick }) ?? s.softOffers.first {
            BrandPayBar(total: o.cost, currencyCode: s.currencyCode, caption: "From \(o.producer)", holdTitle: "Hold to buy", blockedReason: nil,
                        askBelow: s.askBelow, identifier: "tp-pay-own") { await paySoft(s, o) }
        } else if let p = s.purchase {
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(p.value).mbText(.cardFigure)
                    Text(p.caption).mbText(.caption)
                }
                Spacer(minLength: MB.Space.s)
                Button(s.addTitle) { onAdd(p.line) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .disabled(s.addBlocked != nil)
                    .accessibilityIdentifier("tp-add")
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.m)
            .background(MB.ground)
        }
    }

    private func receipt(_ s: TechProItemSummary, lines: [MBReceiptLine], total: Double, reference: String) -> MBReceiptSummary {
        MBReceiptSummary(id: reference + s.dateText, app: .techPro, brand: "TechPro", lines: lines, total: total, totalCaption: "Paid now", currencyCode: s.currencyCode,
                         dateText: s.dateText, reference: reference, targetID: "tp-tab-owned")
    }

    @MainActor private func payListing(_ s: TechProItemSummary, _ l: TechListing) async -> BrandPayResult {
        let q: Int = ownQty
        let buyer: Int = s.companyID
        guard let r = store.act({ (e: inout GameEngine) -> SettingResult in e.buyFromOwnCompany(buyer: buyer, seller: l.sellerID, itemID: l.itemID, quantity: q) }) else {
            return .refused("Not possible right now.")
        }
        if case .refused(let why) = r { return .refused(why) }
        let total: Double = l.price * Double(q)
        return .paid(receipt(s, lines: [MBReceiptLine(id: l.id, name: "\(l.itemName) \u{00D7} \(q)", amount: total)], total: total, reference: l.sellerName))
    }

    @MainActor private func paySoft(_ s: TechProItemSummary, _ o: TechSoftOffer) async -> BrandPayResult {
        let id: Int = s.companyID
        let equip: String = s.equipmentID
        let result = store.act({ (e: inout GameEngine) -> SoftwareProducts.AdoptResult in e.useOwnSoftware(companyID: id, equipmentID: equip, producerID: o.id) })
        switch result {
        case .ok?:
            return .paid(receipt(s, lines: [MBReceiptLine(id: String(o.id), name: o.name, amount: o.cost)], total: o.cost, reference: o.producer))
        case .notEnoughCash?:
            return .refused("Not enough cash in the company.")
        default:
            return .refused("Not possible.")
        }
    }
}
