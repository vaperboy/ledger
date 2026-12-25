import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

func itemAmount(_ v: Double, _ cur: Currency) -> String {
    let sym: String = cur.country.currencySymbol
    let size: Double = abs(v) / cur.rate
    let shown: String = NumberStyle.home.number(size, decimals: size >= 10 ? 0 : 2)
    if shown == "0.00" && v != 0 { return "<" + MBMoneyFormat.placed("0.01", symbol: sym) }
    return MBMoneyFormat.placed(shown, symbol: sym)
}

private struct PriceSheetLoad: Sendable {
    var page: ItemPageData?
    var curve: PriceCurve?
    var dearTop: Double = 0
    var rivals: [PriceRival] = []
}

private struct PriceRival: Equatable, Sendable, Identifiable {
    var id: String
    var name: String
    var price: Double
}

enum PriceSheetPage { case price, parts, menu }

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
    @State private var handBackWho: String?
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
    @State private var showMore = false
    @State private var overriding = false
    @State private var pending: PendingAction?
    @State private var dearTop: Double = 0
    @State private var rivals: [PriceRival] = []

    private struct PriceExact: Equatable {
        var price: Double
        var units: Double
    }

    var body: some View {
        Group {
            if let page, let cur {
                switch sheetPage {
                case .price: content(page, cur)
                case .parts: PricePartsPage(companyID: companyID, itemID: itemID, name: page.item.name, price: draft, unitCost: page.unitCost, cur: cur,
                                                   onBack: { sheetPage = .price }, onSource: { sourceChanged() })
                case .menu: PriceMenuPage(companyID: companyID, cur: cur, onBack: { sheetPage = .price }, onClose: onClose)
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
        let owner: Bool = pg.item.priceSetter.isOwner || overriding
        let tutorial: Bool = store.tutorialStep == .setPrice
        let shown: Double = draft * (1 - pg.item.discountPercent / 100)
        let parts: PriceParts? = store.engine?.priceParts(companyID: companyID, price: shown, unitCost: pg.unitCost)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if !owner {
                    Text(Self.setterWords(pg.item.priceSetter))
                        .mbText(.caption, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("item-price-setter")
                }
                priceHero(pg)
                priceControls(pg, cur)
                handBack()
            }
            .coachAnchor(.itemPrice, enabled: !(owner && tutorial))
            keepLine(parts, cur)
            lossBlock(pg, cur)
            pageLinks()
            moreSection(pg)
        }
        .mbConfirm($pending)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetTitle(pg.item.name)
        .mbSheetFooter(when: showsUsePrice(owner: owner, current: pg.item.price, cur: cur)) { footer(owner: owner, current: pg.item.price, cur: cur) }
    }

    static func setterWords(_ setter: SalesItems.PriceSetter) -> String {
        let who: String
        switch setter {
        case .owner: who = "You set"
        case .advisor: return "Your market advisor does not move this price. Move it to set it yourself."
        case .manager(let name): who = "Your manager " + (name.split(separator: " ").first.map(String.init) ?? name) + " sets"
        }
        return who + " this price. Move it to set it yourself."
    }

    @ViewBuilder private func priceHero(_ pg: ItemPageData) -> some View {
        if let co = store.engine?.state.company(companyID) {
            ProductPicture(keys: ProductArt.keys(co, name: pg.item.name), name: pg.item.name, size: 160)
                .frame(maxWidth: .infinity)
        }
    }

    private func priceRow(_ title: String, _ value: String) -> some View {
        MBRow(title: title, leading: { EmptyView() }, trailing: { Text(value).mbText(.rowFigure, color: MB.ink) })
    }

    @ViewBuilder private func keepLine(_ parts: PriceParts?, _ cur: Currency) -> some View {
        if let parts, parts.hasWeek {
            Text((parts.keep < 0 ? "You lose " : "You keep ") + itemAmount(abs(parts.keep), cur) + (parts.keep < 0 ? " on" : " of") + " each sale after staff and rent")
                .mbText(.bodyStrong, color: parts.keep < 0 ? MB.loss : MB.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("item-price-keep")
        }
    }

    @ViewBuilder private func priceControls(_ pg: ItemPageData, _ cur: Currency) -> some View {
        let unit: String = pg.item.isService ? "per service" : "each"
        if let curve, curve.hi > curve.lo {
            let units: Double = unitsFor(curve)
            let weekly: Double = units * (draft * (1 - pg.item.discountPercent / 100) - curve.unitCost)
            HStack(spacing: MB.Space.m) {
                stepButton(.minus, "Lower the price", -1, curve, cur)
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
                            MBRollingFigure(value: draft, currency: cur, role: .bigFigure, kind: .amount, feedback: false)
                                .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Type a price")
                        .accessibilityIdentifier("sales-item-price")
                    }
                    Text(unit).mbText(.caption, color: MB.inkSoft)
                }
                .frame(maxWidth: .infinity)
                stepButton(.plus, "Raise the price", 1, curve, cur)
            }
            PriceCrowdRow(crowd: PriceCrowd(unitsAtCheapest: curve.units(at: curve.lo), units: units, unitsIfDearer: dearerUnits(curve)))
            rivalRow(cur)
            MBSlider(value: Binding<Double>(get: { draft }, set: { (v: Double) in draft = v; overriding = true }), range: curve.lo...curve.hi, step: ItemPriceWords.step(market: curve.market, cur: cur),
                     marks: [MBSliderMark(value: curve.unitCost, label: "Cost"), MBSliderMark(value: curve.market, label: "Average here")]
                        + rivals.map { (r: PriceRival) -> MBSliderMark in MBSliderMark(value: r.price, label: "") },
                     label: "Price")
                .accessibilityIdentifier("item-price-bar")
            Text("Average here today \(itemAmount(curve.market, cur))").mbText(.caption, color: MB.inkSoft)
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
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(PriceTier.feeling(price: draft, market: curve.market).title).mbText(.cardFigure)
                    Text("they think").mbText(.caption, color: MB.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: MB.Space.s) {
                ForEach(PriceTier.allCases, id: \.self) { (t: PriceTier) in quickChip(t, curve, cur) }
            }
        } else if curve != nil {
            priceRow("Average here", itemAmount(pg.item.marketPrice, cur))
        } else {
            managerRow("Your price", itemAmount(pg.item.price, cur))
            managerRow("Market price", itemAmount(pg.item.marketPrice, cur))
            managerRow("Cost each", itemAmount(pg.unitCost, cur))
            MBSkeletonCard(kind: .wide)
        }
    }

    @ViewBuilder private func rivalRow(_ cur: Currency) -> some View {
        if !rivals.isEmpty {
            HStack(alignment: .top, spacing: MB.Space.m) {
                ForEach(rivals) { (r: PriceRival) in
                    Text("\(r.name) \(itemAmount(r.price, cur))").mbText(.caption, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, alignment: r.id == rivals.first?.id ? .leading : .trailing)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("item-price-rivals")
        }
    }

    private func quickChip(_ tier: PriceTier, _ curve: PriceCurve, _ cur: Currency) -> some View {
        let value: Double = roundedToCent(curve.market * tier.factor, cur, curve.lo, curve.hi)
        return MBChip(title: tier.title, isSelected: abs(value - draft) < 0.005 * cur.rate) {
            overriding = true
            withAnimation(MBMotion.enter) { draft = value }
        }
        .accessibilityIdentifier("item-price-" + (tier == .fair ? "market" : tier.rawValue))
    }

    private func stepButton(_ icon: MBIcon, _ label: String, _ direction: Double, _ curve: PriceCurve, _ cur: Currency) -> some View {
        MBRoundButton(icon: icon, label: label, size: 36) {
            let step: Double = ItemPriceWords.step(market: curve.market, cur: cur)
            overriding = true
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

    private func pageLinks() -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.s) { links }
            VStack(alignment: .leading, spacing: MB.Space.s) { links }
        }
    }

    @ViewBuilder private var links: some View {
        pageLink("Where the money goes", "item-price-parts", .parts)
        pageLink("All prices", "item-price-all", .menu)
    }

    private func pageLink(_ title: String, _ id: String, _ target: PriceSheetPage) -> some View {
        Button(title) { MBHaptics.play(.tick); sheetPage = target }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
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
            overriding = true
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
            let near: [CityCircleShop] = e.whoLivesNearby(companyID: cid)?.sameTrade.filter { !$0.mine } ?? []
            let rivals: [PriceRival] = near.compactMap { (shop: CityCircleShop) -> PriceRival? in
                guard let level = shop.priceLevel else { return nil }
                let price: Double = pg.item.marketPrice * level
                return price >= lo && price <= hi ? PriceRival(id: shop.placeID, name: shop.address, price: price) : nil
            }
            return PriceSheetLoad(page: pg, curve: PriceCurve(prices: prices, units: units, unitCost: pg.unitCost, market: pg.item.marketPrice, lo: lo, hi: hi),
                                  dearTop: dear, rivals: Array(rivals.prefix(2)).sorted { $0.price < $1.price })
        }.value
        guard let pg = result.page, let co = e.state.company(cid) else { loaded = true; page = nil; return }
        cur = e.currency(for: co)
        page = pg
        curve = result.curve
        dearTop = result.dearTop
        rivals = result.rivals
        discountOptions = PriceMoves.discountOptions(co.type)
        open = co.status == .open
        if let helper = e.priceHelper(companyID: cid), SalesItems.pricesTakenBack(co) {
            handBackWho = helper == .advisor ? "your market advisor" : helper.label
        } else {
            handBackWho = nil
        }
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

    @ViewBuilder private func handBack() -> some View {
        if let who = handBackWho {
            Button(who == "your market advisor" ? "Leave prices to \(who)" : "Let \(who) set prices") {
                let id: Int = companyID
                let r = store.act { $0.handPricesBack(companyID: id) }
                if r?.didChange == true { overriding = false; handBackWho = nil; store.saved("prices handed back") }
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
            .accessibilityIdentifier("item-price-hand-back")
        }
    }

    @ViewBuilder private func lossBlock(_ pg: ItemPageData, _ cur: Currency) -> some View {
        if pg.live.outcome == .loss {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Why it loses money").mbText(.name)
                Text(lossWords(pg, cur)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityIdentifier("item-loss-reason")
        } else if let reason = store.engine?.priceLossReason(companyID: companyID, price: pg.live.price, unitCost: pg.live.cost) {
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

    @ViewBuilder private func moreSection(_ pg: ItemPageData) -> some View {
        if !discountOptions.isEmpty || open {
            Button { MBHaptics.play(.tick); withAnimation(MBMotion.enter) { showMore.toggle() } } label: {
                HStack {
                    Text("More").mbText(.name)
                    Spacer(minLength: MB.Space.s)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint).rotationEffect(.degrees(showMore ? -90 : 90))
                }
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("item-price-more")
            if showMore {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    if let curve, curve.hi > curve.lo { PriceDemandCurve(curve: curve, price: draft).mbStagger(0) }
                    promotion(discountOptions, pg.item).mbStagger(1)
                    stopSelling(pg.item).mbStagger(2)
                }
            }
        }
    }

    private func showsUsePrice(owner: Bool, current: Double, cur: Currency) -> Bool {
        guard owner, let c = curve else { return false }
        return store.tutorialStep == .setPrice || PriceDraft.changed(draft, from: current, range: c.lo...c.hi, cent: 0.01 * cur.rate)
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
            if PriceDraft.changed(draft, from: current, range: c.lo...c.hi, cent: 0.01 * cur.rate) || store.tutorialStep == .setPrice { commitPrice(v, cur) }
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
