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

enum PriceSheetPage {
    case price, parts, menu, more, sale, source

    var parent: PriceSheetPage {
        switch self {
        case .source: return .parts
        case .sale: return .more
        case .price, .parts, .menu, .more: return .price
        }
    }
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
    @State private var rivals: [PriceRival] = []
    @State private var need: SalesNeed?
    @State private var words = OfferWords(title: "", one: "", many: "")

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
                                                   need: need, words: words, crowd: crowd,
                                                   open: { (next: PriceSheetPage) in sheetPage = next })
                case .source: PriceSourcePage(companyID: companyID, itemID: itemID, name: page.item.name, price: draft, unitCost: page.unitCost, cur: cur,
                                              onBack: { sheetPage = .parts }, onSource: { sourceChanged() })
                case .menu: PriceMenuPage(companyID: companyID, cur: cur, onBack: { sheetPage = .price }, onClose: onClose)
                case .more: morePage(page, cur)
                case .sale: salePage(page)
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
        VStack(alignment: .leading, spacing: MB.Space.l) {
            verdict(pg, cur)
            VStack(alignment: .leading, spacing: MB.Space.l) { priceControls(pg, cur) }
                .coachAnchor(.itemPrice, enabled: store.tutorialStep != .setPrice)
            pageLink("What is in \(itemAmount(draft, cur))", "item-price-parts", .parts)
            MBMoreLine(hint: "All prices, a sale, who sets it, stop", id: "item-price-more") { sheetPage = .more }
        }
        .mbConfirm($pending)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetTitle(pg.item.name)
        .mbSheetFooter(when: showsUsePrice(current: pg.item.price, cur: cur)) { footer(pg, cur) }
    }

    private func verdict(_ pg: ItemPageData, _ cur: Currency) -> some View {
        let market: Double = pg.item.marketPrice
        let losing: Bool = draft * (1 - pg.item.discountPercent / 100) < pg.unitCost
        let feeling: PriceTier = PriceTier.feeling(price: draft, market: market)
        let title: String = losing ? "You lose money on each one." : "A \(feeling.title.lowercased()) price."
        let gap: Double = draft - market
        var line: String = abs(gap) < max(market * 0.005, 0.005 * cur.rate) ? "The same as the others."
            : "\(itemAmount(abs(gap), cur)) \(gap < 0 ? "less" : "more") than the others."
        if !pg.item.priceSetter.isOwner && !changedDraft(from: pg.item.price, cur: cur) { line += " " + Self.setterWords(pg.item.priceSetter) }
        return HStack(alignment: .top, spacing: MB.Space.m) {
            if let co = store.engine?.state.company(companyID) {
                ProductPicture(keys: ProductArt.keys(co, name: pg.item.name), name: pg.item.name, size: 72)
            }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.pageTitle, color: losing ? MB.loss : MB.ink).fixedSize(horizontal: false, vertical: true)
                Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if losing || pg.live.outcome == .loss {
                    Text(lossWords(pg, cur)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("item-loss-reason")
                } else if let reason = store.engine?.priceLossReason(companyID: companyID, price: pg.live.price, unitCost: pg.live.cost) {
                    Text(reason).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("item-loss-reason")
                }
            }
            Spacer(minLength: 0)
        }
    }

    static func setterWords(_ setter: SalesItems.PriceSetter) -> String {
        switch setter {
        case .owner: return "You set it."
        case .advisor: return "Your market advisor does not move prices."
        case .manager(let name): return (name.split(separator: " ").first.map(String.init) ?? name) + " set it."
        }
    }

    private func changedDraft(from current: Double, cur: Currency) -> Bool {
        guard let c = curve else { return false }
        return PriceDraft.changed(draft, from: current, range: c.lo...c.hi, cent: 0.01 * cur.rate)
    }

    private var crowd: PriceCrowd? {
        guard let curve, curve.hi > curve.lo else { return nil }
        return PriceCrowd(unitsAtCheapest: curve.units(at: curve.lo), units: unitsFor(curve), unitsIfDearer: dearerUnits(curve))
    }

    private func yesOfTen(_ units: Double, _ curve: PriceCurve) -> Int {
        let most: Double = max(curve.units(at: curve.lo), units, 0)
        return most > 0 ? Int(saturating: (10 * max(0, units) / most).rounded()) : 0
    }

    @ViewBuilder private func priceControls(_ pg: ItemPageData, _ cur: Currency) -> some View {
        if let curve, curve.hi > curve.lo {
            let units: Double = unitsFor(curve)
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
                }
                .frame(maxWidth: .infinity)
                stepButton(.plus, "Raise the price", 1, curve, cur)
            }
            MBSlider(value: $draft, range: curve.lo...curve.hi, step: ItemPriceWords.step(market: curve.market, cur: cur),
                     marks: [MBSliderMark(value: curve.market, label: "")]
                        + rivals.map { (r: PriceRival) -> MBSliderMark in MBSliderMark(value: r.price, label: "") },
                     label: "Price")
                .accessibilityIdentifier("item-price-bar")
            Text("Others ask \(itemAmount(curve.market, cur))").mbText(.caption, color: MB.inkSoft).frame(maxWidth: .infinity)
            rivalRow(cur)
            people(pg, curve, units, cur)
            facts(pg, curve, units, cur)
        } else if curve != nil {
            managerRow("Average here", itemAmount(pg.item.marketPrice, cur))
        } else {
            managerRow("Your price", itemAmount(pg.item.price, cur))
            managerRow("Market price", itemAmount(pg.item.marketPrice, cur))
            managerRow("Cost each", itemAmount(pg.unitCost, cur))
            MBSkeletonCard(kind: .wide)
        }
    }

    private func people(_ pg: ItemPageData, _ curve: PriceCurve, _ units: Double, _ cur: Currency) -> some View {
        let now: Int = yesOfTen(units, curve)
        let before: Int = yesOfTen(curve.units(at: pg.item.price), curve)
        let changed: Bool = changedDraft(from: pg.item.price, cur: cur) && now != before
        let diff: String = changed ? ", \(abs(now - before)) \(now > before ? "more" : "fewer")" : ""
        return VStack(spacing: MB.Space.s) {
            PeopleRow(yes: now)
            Text("\(now) of 10 who ask say yes\(diff)").mbText(.body, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("item-price-crowd")
        }
        .frame(maxWidth: .infinity)
    }

    private func facts(_ pg: ItemPageData, _ curve: PriceCurve, _ units: Double, _ cur: Currency) -> some View {
        let changed: Bool = changedDraft(from: pg.item.price, cur: cur)
        let kept: Double = store.engine?.keptPerSale(companyID: companyID, price: draft, unitCost: pg.unitCost) ?? draft - pg.unitCost
        let keptNow: Double = store.engine?.keptPerSale(companyID: companyID, price: pg.item.price, unitCost: pg.unitCost) ?? pg.item.price - pg.unitCost
        let oldUnits: Double = curve.units(at: pg.item.price)
        let sold: (String, Color) = changed
            ? (units > oldUnits ? ("more than now", MB.gain) : ("fewer than now", MB.loss))
            : (need.map { (n: SalesNeed) -> (String, Color) in units < Double(n.needed) ? ("too few", MB.loss) : ("enough", MB.gain) } ?? ("", MB.inkSoft))
        let cheap: Bool = pg.unitCost < draft * 0.15
        return HStack(alignment: .top, spacing: MB.Space.m) {
            fact(ItemPriceWords.units(units), "sold a week", sold.0, sold.1, "item-price-live")
            fact(itemAmount(pg.unitCost, cur), "costs you", cheap ? "very little" : "", MB.gain, "item-price-cost")
            fact(itemAmount(kept, cur), "you keep of each", changed ? "it was \(itemAmount(keptNow, cur))" : "", kept < keptNow ? MB.loss : MB.gain, "item-price-keep")
        }
    }

    private func fact(_ value: String, _ label: String, _ note: String, _ tint: Color, _ id: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.cardFigure).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(label).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if !note.isEmpty { Text(note).mbText(.caption, color: tint).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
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

    private func managerRow(_ title: String, _ value: String) -> some View {
        MBRow(title: title, leading: { EmptyView() }, trailing: { Text(value).mbText(.rowFigure, color: MB.ink) })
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
        CompanyRowLink(title: title, detail: "", id: id, leading: { MBIconView(.document, size: MB.Icon.m, color: MB.brass) }) { sheetPage = target }
    }

    private func morePage(_ pg: ItemPageData, _ cur: Currency) -> some View {
        let kept: Double = store.engine?.keptPerSale(companyID: companyID, price: pg.item.price, unitCost: pg.unitCost) ?? pg.item.price - pg.unitCost
        let sale: String = pg.item.discountPercent > 0 ? "\(Figures.percentPoints(pg.item.discountPercent, decimals: 0)) off now" : "None now"
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            CompanyRowLink(title: "All prices", detail: "Cheap, fair or premium for everything", id: "item-price-all", leading: {
                MBIconView(.tag, size: MB.Icon.m, color: MB.brass)
            }) { sheetPage = .menu }
            if !discountOptions.isEmpty {
                CompanyRowLink(title: "A sale", detail: "A lower price for some weeks. \(sale)", id: "item-price-sale", leading: {
                    MBIconView(.store, size: MB.Icon.m, color: MB.brass)
                }) { sheetPage = .sale }
            }
            setterSwitch(pg)
            CompanyRowLink(title: "What is in \(itemAmount(pg.item.price, cur))", detail: "You keep \(itemAmount(kept, cur))", id: "item-price-parts-more", leading: {
                MBIconView(.document, size: MB.Icon.m, color: MB.brass)
            }) { sheetPage = .parts }
            if let curve, curve.hi > curve.lo {
                HStack(spacing: MB.Space.s) {
                    ForEach(PriceTier.allCases, id: \.self) { (t: PriceTier) in quickChip(t, curve, cur) }
                }
                PriceDemandCurve(curve: curve, price: draft)
            }
            stopSelling(pg.item)
            MBFeedbackRow(place: pg.item.name)
        }
        .mbConfirm($pending)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetTitle(pg.item.name)
    }

    private func salePage(_ pg: ItemPageData) -> some View {
        promotion(discountOptions, pg.item)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbSheetTitle("A sale")
    }

    @ViewBuilder private func setterSwitch(_ pg: ItemPageData) -> some View {
        if let helper = helper {
            let name: String = helper == .advisor ? "your market advisor" : helper.label
            MBRow(title: "Let \(name) set the price", subtitle: "Switch off to set it yourself", leading: {
                MBIconView(.team, size: MB.Icon.m, color: MB.brass)
            }, trailing: {
                MBSwitch(isOn: Binding<Bool>(get: { !takenBack }, set: { (on: Bool) in setHelper(on) }), label: "Let \(name) set the price")
                    .accessibilityIdentifier("item-price-hand-back")
            })
        }
    }

    private var helper: SalesItems.PriceSetter? { store.engine?.priceHelper(companyID: companyID) }

    private var takenBack: Bool { store.engine?.state.company(companyID).map { SalesItems.pricesTakenBack($0) } ?? false }

    private func setHelper(_ on: Bool) {
        let id: Int = companyID
        let result: SettingResult? = store.act { (e: inout GameEngine) -> SettingResult in
            on ? e.handPricesBack(companyID: id) : e.takePricesBack(companyID: id)
        }
        if case .refused(let why)? = result { store.show(why, tone: "warn"); return }
        Task { await load() }
    }

    private func quickChip(_ tier: PriceTier, _ curve: PriceCurve, _ cur: Currency) -> some View {
        let value: Double = roundedToCent(curve.market * tier.factor, cur, curve.lo, curve.hi)
        return MBChip(title: tier.title, isSelected: abs(value - draft) < 0.005 * cur.rate) {
            withAnimation(MBMotion.enter) { draft = value }
            sheetPage = .price
        }
        .accessibilityIdentifier("item-price-" + (tier == .fair ? "market" : tier.rawValue))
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
        need = e.salesNeed(companyID: cid)
        words = e.offerWords(companyID: cid)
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

    private func showsUsePrice(current: Double, cur: Currency) -> Bool {
        guard curve != nil else { return false }
        return store.tutorialStep == .setPrice || changedDraft(from: current, cur: cur)
    }

    private func footer(_ pg: ItemPageData, _ cur: Currency) -> some View {
        VStack(spacing: MB.Space.xs) {
            Button("Use \(itemAmount(draft, cur))") { finish(current: pg.item.price, cur: cur) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .coachAnchor(.itemPrice, enabled: store.tutorialStep == .setPrice)
                .accessibilityIdentifier("item-price-done")
            Text(footerWords(pg, cur)).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func footerWords(_ pg: ItemPageData, _ cur: Currency) -> String {
        guard let curve, changedDraft(from: pg.item.price, cur: cur) else { return "" }
        let keep: (Double) -> Double = { (price: Double) -> Double in store.engine?.keptPerSale(companyID: companyID, price: price, unitCost: pg.unitCost) ?? price - pg.unitCost }
        let change: Double = unitsFor(curve) * keep(draft) - curve.units(at: pg.item.price) * keep(pg.item.price)
        var text: String = "About \(MBMoneyFormat.parts(abs(change), currency: cur, signed: false, short: false).text) \(change >= 0 ? "more" : "less") a week."
        if !pg.item.priceSetter.isOwner && pg.item.priceSetter != .advisor { text += " You take over from \(pg.item.priceSetter.label)." }
        return text
    }

    private func finish(current: Double, cur: Currency) {
        if let c = curve {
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
