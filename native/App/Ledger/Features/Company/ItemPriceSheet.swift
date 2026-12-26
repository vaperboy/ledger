import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

func itemAmount(_ v: Double, _ cur: Currency) -> String {
    let sym: String = cur.country.currencySymbol
    let size: Double = abs(v) / cur.rate
    let shown: String = NumberStyle.home.number(size, decimals: size >= 10 ? 0 : 2)
    let sign: String = v < 0 ? "\u{2212}" : ""
    if shown == "0.00" && v != 0 { return sign + "<" + MBMoneyFormat.placed("0.01", symbol: sym) }
    return sign + MBMoneyFormat.placed(shown, symbol: sym)
}

private struct PriceSheetLoad: Sendable {
    var page: ItemPageData?
    var curve: PriceCurve?
    var dearTop: Double = 0
}

enum PriceSheetPage {
    case price, more, parts, menu

    var parent: PriceSheetPage { self == .parts || self == .menu ? .more : .price }
}

struct ItemPriceFirstLook {
    var page: ItemPageData
    var currency: Currency
    var open: Bool

    static func make(_ e: GameEngine, companyID: Int, itemID: String) -> ItemPriceFirstLook? {
        guard let page = e.itemPage(companyID: companyID, itemID: itemID), let co = e.state.company(companyID) else { return nil }
        return ItemPriceFirstLook(page: page, currency: e.currency(for: co), open: co.status == .open)
    }
}

struct ItemPriceSheet: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var itemID: String
    var onClose: () -> Void
    @Binding var sheetPage: PriceSheetPage
    @State private var page: ItemPageData?
    @State private var cur: Currency?
    @State private var curve: PriceCurve?
    @State private var shops: [ShopPrice] = []
    @State private var discountOptions: [Int] = []
    @State private var open = true
    @State private var draft: Double = 0
    @State private var loaded = false
    @State private var exact: PriceExact?
    @State private var refine: Task<Void, Never>?
    @State private var typing = false
    @State private var typed = ""
    @State private var draftPercent: Int?
    @State private var weeks: Double = 4
    @State private var pending: PendingAction?
    @State private var dearTop: Double = 0

    private struct PriceExact: Equatable {
        var price: Double
        var units: Double
    }

    var body: some View {
        Group {
            if let page, let cur {
                switch sheetPage {
                case .price: content(page, cur)
                case .more: morePage(page, cur)
                case .parts: PricePartsPage(companyID: companyID, itemID: itemID, name: page.item.name, price: draft, unitCost: page.unitCost, cur: cur,
                                                   onBack: { sheetPage = .more }, onSource: { sourceChanged() })
                case .menu: PriceMenuPage(companyID: companyID, cur: cur, onBack: { sheetPage = .more }, onClose: onClose)
                }
            } else if loaded {
                MBEmptyState.nothingFound(title: "This item no longer exists")
            } else {
                MBSkeletonCard(kind: .wide)
            }
        }
        .onAppear { showFirstLook() }
        .task(id: itemID) { await load() }
        .onChange(of: draft) { _, _ in scheduleExact() }
        .onDisappear { refine?.cancel() }
    }

    private func content(_ pg: ItemPageData, _ cur: Currency) -> some View {
        let locked: Bool = Self.managerName(pg.item.priceSetter) != nil || pg.item.priceSetter == .advisor
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                priceHero(pg)
                priceControls(pg, cur, locked: locked)
                if locked { helperSwitch() }
            }
            .coachAnchor(.itemPrice, enabled: !(!locked && store.tutorialStep == .setPrice))
            pageLink("More", "item-price-more", .more)
        }
        .mbConfirm($pending)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetTitle(pg.item.name)
        .mbSheetFooter(when: curve != nil && !locked) { footer(owner: !locked, current: pg.item.price, cur: cur) }
    }

    private func morePage(_ pg: ItemPageData, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let co = store.engine?.state.company(companyID) {
                HStack(spacing: MB.Space.m) {
                    ProductPicture(keys: ProductArt.keys(co, name: pg.item.name), name: pg.item.name, size: 56)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(pg.item.name).mbText(.cardTitle).fixedSize(horizontal: false, vertical: true)
                        Text(itemAmount(pg.item.price, cur)).mbText(.caption, color: MB.inkSoft)
                    }
                }
            }
            if LaterFeatures.offers(.allPrices) { pageLink("All prices", "item-price-all", .menu) }
            helperSwitch()
            pageLink("What is in \(itemAmount(draft, cur))", "item-price-parts", .parts)
            promotion(promotions(pg.item), pg.item)
            lossBlock(pg, cur)
            stopSelling(pg.item)
            MBFeedbackRow(place: pg.item.name)
        }
        .mbConfirm($pending)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetTitle("More")
    }

    @ViewBuilder private func helperSwitch() -> some View {
        if let e = store.engine, let co = e.state.company(companyID), let helper = e.priceHelper(companyID: companyID) {
            let name: String = helper == .advisor ? "your market advisor" : "the manager"
            let id: Int = companyID
            MBRow(title: "Let \(name) set the price", subtitle: "Switch off to set it yourself", leading: {
                MBIconView(.team, size: MB.Icon.m, color: MB.brass)
            }, trailing: {
                MBSwitch(isOn: Binding<Bool>(get: { !SalesItems.pricesTakenBack(co) }, set: { (on: Bool) in handOver(on, id) }), label: "Let \(name) set the price")
                    .accessibilityIdentifier("item-price-setter")
            })
        }
    }

    private func handOver(_ on: Bool, _ id: Int) {
        store.change { (e: inout GameEngine) -> SettingResult in on ? e.handPricesBack(companyID: id) : e.takePricesBack(companyID: id) }
        Task { await load() }
    }

    static func managerName(_ setter: SalesItems.PriceSetter) -> String? {
        if case .manager(let name) = setter { return name }
        return nil
    }

    @ViewBuilder private func priceHero(_ pg: ItemPageData) -> some View {
        if let co = store.engine?.state.company(companyID) {
            ProductPicture(keys: ProductArt.keys(co, name: pg.item.name), name: pg.item.name, size: 96)
                .frame(maxWidth: .infinity)
        }
    }

    private func managerRow(_ title: String, _ value: String) -> some View {
        MBRow(title: title, leading: { EmptyView() }, trailing: { Text(value).mbText(.rowFigure, color: MB.ink) })
    }

    @ViewBuilder private func priceControls(_ pg: ItemPageData, _ cur: Currency, locked: Bool) -> some View {
        let unit: String = pg.item.isService ? "per service" : "each"
        if let curve, curve.hi > curve.lo {
            let units: Double = unitsFor(curve)
            let weekly: Double = units * (draft * (1 - pg.item.discountPercent / 100) - curve.unitCost)
            HStack(spacing: MB.Space.m) {
                stepButton(.minus, "Lower the price", -1, curve, cur).disabled(locked)
                VStack(spacing: 0) {
                    if typing {
                        HStack(spacing: MB.Space.s) {
                            MBField(text: $typed, prefix: cur.country.currencySymbol, isAmount: true)
                                .onSubmit { applyTyped(curve, cur) }
                                .accessibilityIdentifier("item-price-field")
                            Button("Set price") { applyTyped(curve, cur) }
                                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                                .accessibilityIdentifier("item-price-set")
                        }
                    } else {
                        Button { MBHaptics.play(.tick); typed = PriceInput.text(draft, currency: cur); typing = true } label: {
                            MBRollingFigure(value: draft, currency: cur, role: .dashFigure, kind: .amount, feedback: false, decimals: 2)
                                .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .allowsHitTesting(!locked)
                        .accessibilityHint("Type a price")
                        .accessibilityIdentifier("sales-item-price")
                    }
                    Text(unit).mbText(.caption, color: MB.inkSoft)
                }
                .frame(maxWidth: .infinity)
                stepButton(.plus, "Raise the price", 1, curve, cur).disabled(locked)
            }
            PriceCrowdRow(crowd: PriceCrowd(unitsAtCheapest: curve.units(at: curve.lo), units: units, unitsIfDearer: dearerUnits(curve)))
            MBSlider(value: $draft, range: curve.lo...curve.hi, step: ItemPriceWords.step(market: curve.market, cur: cur),
                     marks: shops.map { (shop: ShopPrice) -> MBSliderMark in MBSliderMark(value: min(max(shop.price, curve.lo), curve.hi), label: shop.name + " " + itemAmount(shop.price, cur)) },
                     label: "Price")
                .disabled(locked)
                .accessibilityIdentifier("item-price-bar")
            HStack(alignment: .top, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(ItemPriceWords.units(units / 7))
                        .mbText(.cardFigure)
                        .monospacedDigit()
                        .contentTransition(.numericText(value: units / 7))
                        .animation(MBMotion.roll, value: units)
                        .accessibilityIdentifier("item-price-live")
                    Text("buy a day").mbText(.caption, color: MB.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    MBRollingFigure(value: weekly / 7, currency: cur, role: .cardFigure, kind: .change, feedback: false)
                    Text("a day after materials").mbText(.caption, color: MB.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else if curve != nil {
            managerRow("Market price", itemAmount(pg.item.marketPrice, cur))
            managerRow("Cost each", itemAmount(pg.unitCost, cur))
        } else {
            MBSkeletonCard(kind: .wide)
        }
    }

    private func stepButton(_ icon: MBIcon, _ label: String, _ direction: Double, _ curve: PriceCurve, _ cur: Currency) -> some View {
        MBRoundButton(icon: icon, label: label, size: 36) {
            let step: Double = ItemPriceWords.step(market: curve.market, cur: cur)
            withAnimation(MBMotion.enter) { draft = roundedToCent(draft + direction * step, cur, curve.lo, curve.hi) }
        }
        .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
    }

    private func dearerUnits(_ curve: PriceCurve) -> Double {
        let target: Double = draft * PriceCrowd.dearer
        if target <= curve.hi { return curve.units(at: target) }
        let top: Double = curve.units(at: curve.hi)
        let span: Double = curve.hi * (PriceCrowd.dearer - 1)
        return span > 0 ? top + (dearTop - top) * min(1, (target - curve.hi) / span) : top
    }

    private func pageLink(_ title: String, _ id: String, _ target: PriceSheetPage) -> some View {
        Button { MBHaptics.play(.tick); sheetPage = target } label: {
            HStack {
                Text(title).mbText(.name)
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
            }
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func unitsFor(_ curve: PriceCurve) -> Double {
        if let exact, abs(exact.price - draft) < 1e-9 { return exact.units }
        return curve.units(at: draft)
    }

    private func roundedToCent(_ v: Double, _ cur: Currency, _ lo: Double, _ hi: Double) -> Double {
        let cent: Double = 0.01 * cur.rate
        return min(max((v / cent).rounded() * cent, lo), hi)
    }

    private func applyTyped(_ curve: PriceCurve, _ cur: Currency) {
        if let v = PriceInput.parse(typed, currency: cur, range: curve.lo...curve.hi)?.value {
            withAnimation(MBMotion.enter) { draft = v }
        }
        typing = false
    }

    private func sourceChanged() {
        let kept: Double = draft
        sheetPage = .price
        Task {
            await load()
            draft = kept
        }
    }

    private func showFirstLook() {
        guard page == nil, let e = store.engine, let first = ItemPriceFirstLook.make(e, companyID: companyID, itemID: itemID) else { return }
        page = first.page
        cur = first.currency
        draft = first.page.item.price
        open = first.open
    }

    private func load() async {
        guard let e = store.engine else { loaded = true; return }
        let cid: Int = companyID
        let iid: String = itemID
        let result: PriceSheetLoad = await Task.detached(priority: .userInitiated) { () -> PriceSheetLoad in
            guard let pg = e.itemPage(companyID: cid, itemID: iid) else { return PriceSheetLoad(page: nil, curve: nil) }
            let range: ClosedRange<Double> = e.itemPriceRange(companyID: cid)
            let lo: Double = pg.item.marketPrice * range.lowerBound
            let hi: Double = pg.item.marketPrice * range.upperBound
            let prices: [Double] = (0..<24).map { (i: Int) -> Double in lo + (hi - lo) * Double(i) / 23 }
            let units: [Double] = prices.map { (p: Double) -> Double in
                e.itemForecast(companyID: cid, itemID: iid, price: p, discountPercent: pg.item.discountPercent).units
            }
            let dear: Double = e.itemForecast(companyID: cid, itemID: iid, price: hi * PriceCrowd.dearer, discountPercent: pg.item.discountPercent).units
            return PriceSheetLoad(page: pg, curve: PriceCurve(prices: prices, units: units, unitCost: pg.unitCost, market: pg.item.marketPrice, lo: lo, hi: hi),
                                  dearTop: dear)
        }.value
        guard let pg = result.page, let co = e.state.company(cid) else { loaded = true; page = nil; return }
        cur = e.currency(for: co)
        page = pg
        curve = result.curve
        dearTop = result.dearTop
        discountOptions = PriceMoves.discountOptions(co.type)
        open = co.status == .open
        shops = e.nearbyShopPrices(companyID: cid, marketPrice: pg.item.marketPrice)
        if let c = result.curve { draft = min(max(pg.item.price, c.lo), c.hi) }
        loaded = true
    }

    private func scheduleExact() {
        refine?.cancel()
        guard loaded, let e = store.engine, let discount = page?.item.discountPercent else { return }
        let cid: Int = companyID
        let iid: String = itemID
        let price: Double = draft
        refine = Task {
            try? await Task.sleep(for: .milliseconds(50))
            if Task.isCancelled { return }
            let f: ItemForecast = await Task.detached(priority: .userInitiated) {
                e.itemForecast(companyID: cid, itemID: iid, price: price, discountPercent: discount)
            }.value
            if Task.isCancelled { return }
            withAnimation(MBMotion.roll) { exact = PriceExact(price: price, units: f.units) }
        }
    }

    @ViewBuilder private func lossBlock(_ pg: ItemPageData, _ cur: Currency) -> some View {
        let reason: String? = pg.live.outcome == .loss ? lossWords(pg, cur)
            : store.engine?.priceLossReason(companyID: companyID, price: pg.live.price, unitCost: pg.live.cost)
        if let reason {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Why it loses money").mbText(.name)
                Text(reason).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityIdentifier("item-loss-reason")
        }
    }

    private func lossWords(_ pg: ItemPageData, _ cur: Currency) -> String {
        var parts: [String] = []
        if let r = pg.record {
            if r.cost > 0 { parts.append((pg.item.isService ? "supplies " : "materials ") + itemAmount(r.cost, cur)) }
            if r.prep > 0 { parts.append("preparation " + itemAmount(r.prep, cur)) }
        }
        let costWords: String = parts.isEmpty ? "" : " (" + parts.joined(separator: ", ") + ")"
        let held: String = pg.item.priceSetter == .advisor ? "Your market advisor does not move this price." : "\(pg.item.priceSetter.label) sets this price."
        let setter: String = pg.item.priceSetter.isOwner ? "You set this price." : held
        let each: Double = pg.live.cost - pg.live.price
        return "Each sale costs \(itemAmount(pg.live.cost, cur))\(costWords) but brings in \(itemAmount(pg.live.price, cur)): you lose \(itemAmount(each, cur)) each time. \(setter) Raise the price above the cost, or stop selling it."
    }

    @ViewBuilder private func stopSelling(_ it: SalesItem) -> some View {
        if open {
            let name: String = it.name
            Button("Stop selling this") {
                MBHaptics.play(.tick)
                pending = PendingAction(title: "Stop selling \(name)?",
                                        message: "It comes off sale and its customers go to your other items. You can add it again later.",
                                        button: "Stop selling", destructive: true, tone: .danger, icon: "trash") {
                    let id: Int = companyID
                    let item: String = itemID
                    let r = store.act { $0.removeSalesItem(companyID: id, itemID: item) }
                    if case .refused(let why)? = r { store.show(why, tone: "warn"); return }
                    store.show("\(name) is off sale.", tone: "n")
                    onClose()
                }
            }
            .buttonStyle(MBQuietButtonStyle(role: .cancel))
            .accessibilityIdentifier("item-stop-selling")
        }
    }

    private func promotions(_ item: SalesItem) -> [Int] {
        if LaterFeatures.offers(.discounts) { return discountOptions }
        return item.discountPercent > 0 ? [Int(item.discountPercent)] : []
    }

    private func changedDraft(from current: Double, cur: Currency) -> Bool {
        guard let c = curve else { return false }
        return PriceDraft.changed(draft, from: current, range: c.lo...c.hi, cent: 0.01 * cur.rate)
    }

    private func footer(owner: Bool, current: Double, cur: Currency) -> some View {
        Button("Use this price") { finish(owner: owner, current: current, cur: cur) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .coachAnchor(.itemPrice, enabled: owner && store.tutorialStep == .setPrice)
            .accessibilityIdentifier("item-price-done")
    }

    private func finish(owner: Bool, current: Double, cur: Currency) {
        if owner, let c = curve {
            let v: Double = roundedToCent(draft, cur, c.lo, c.hi)
            if changedDraft(from: current, cur: cur) || store.tutorialStep == .setPrice { commitPrice(v, cur) }
        }
        onClose()
    }

    private func commitPrice(_ price: Double, _ cur: Currency) {
        let id: Int = companyID
        let item: String = itemID
        let r = store.act { $0.setItemPrice(companyID: id, itemID: item, price: price) }
        if case .refused(let why)? = r { store.show(why, tone: "warn") }
        else if r?.didChange == true { store.saved("price " + itemAmount(price, cur)) }
    }

    @ViewBuilder private func promotion(_ options: [Int], _ it: SalesItem) -> some View {
        if !options.isEmpty {
            let live: Int = Int(it.discountPercent)
            let chosen: Int = draftPercent ?? live
            let w: Int = Int(weeks)
            let pick = Binding<Int>(get: { chosen }, set: { (v: Int) in draftPercent = v })
            let changed: Bool = chosen != live || (chosen > 0 && w != it.discountWeeksLeft)
            let title: String = chosen == 0 ? "End promotion" : (live > 0 ? "Change promotion" : "Start \(Figures.percentPoints(Double(chosen), decimals: 0)) off for \(w.weeksText)")
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Promotion").mbText(.name)
                    Spacer(minLength: MB.Space.s)
                    if live > 0 { Text("\(Figures.percentPoints(Double(live), decimals: 0)) off \u{00B7} \(it.discountWeeksLeft.weeksText) left").mbText(.caption, color: MB.inkSoft) }
                }
                MBSegmented(selection: pick, items: [0] + options, title: { (pc: Int) -> String in pc == 0 ? "None" : "\(Figures.percentPoints(Double(pc), decimals: 0))" }, style: .tabs, label: "Promotion")
                if chosen > 0 {
                    HStack {
                        Text("For \(w.weeksText)").mbText(.body)
                        Spacer(minLength: MB.Space.s)
                        MBStepper(value: $weeks, range: 1...26, label: "Weeks")
                    }
                }
                if changed && !(chosen == 0 && live == 0) {
                    Button(title) { commitDiscount(Double(chosen)) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .accessibilityIdentifier("item-promotion-go")
                }
            }
            .onAppear { if live > 0 { weeks = Double(max(1, it.discountWeeksLeft)) } }
        }
    }

    private func commitDiscount(_ percent: Double) {
        let id: Int = companyID
        let item: String = itemID
        let w: Int = Int(weeks)
        let r = store.act { $0.setItemDiscount(companyID: id, itemID: item, percent: percent, weeks: w) }
        if case .refused(let why)? = r { store.show(why, tone: "warn"); return }
        guard r?.didChange == true else { return }
        draftPercent = nil
        store.show(percent > 0 ? "Promotion: \(Figures.percentPoints(percent, decimals: 0)) off for \(w.weeksText)" : "Promotion ended")
    }
}
