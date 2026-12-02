import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

func itemAmount(_ v: Double, _ cur: Currency) -> String {
    let sym: String = cur.country.currencySymbol
    let shown: String = String(format: "%.2f", abs(v) / cur.rate)
    if shown == "0.00" && v != 0 { return "<" + sym + "0.01" }
    return sym + shown
}

struct ItemsList: View {
    var engine: GameEngine
    var company: Company
    var summary: SalesSummary
    var cur: Currency
    var onOpen: (String) -> Void
    var onAdd: () -> Void
    var onChosen: (String) -> Void = { _ in }

    var body: some View {
        let noun: String = summary.service ? "service" : "product"
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(summary.service ? "Services" : "Products").mbText(.overline, color: MB.inkSoft)
            VStack(spacing: 0) {
                if summary.items.isEmpty && summary.needsFirstChoice {
                    FirstItemPicker(engine: engine, company: company, noun: noun, onAddOwn: onAdd, onChosen: onChosen)
                } else if summary.items.isEmpty {
                    EmptyState(glyph: summary.service ? Glyph.opsWrench : Glyph.opsBox, title: "Nothing is on sale yet",
                               message: company.status == .open ? "Add what you sell." : "", centered: false)
                }
                LazyVStack(spacing: 0) {
                    ForEach(Array(summary.items.enumerated()), id: \.element.id) { (i: Int, it: ItemRowSummary) in
                        if i > 0 { MBHairline().padding(.leading, MBRowMetrics.separatorInset) }
                        row(it).coachAnchor(.firstItemRow, enabled: i == 0)
                    }
                }
                if company.status == .open && !summary.items.isEmpty {
                    MBHairline()
                    Button { MBHaptics.play(.tick); onAdd() } label: {
                        MBRow(title: "Add a \(noun)", leading: {
                            MBIconView(.plus, size: 18, color: MB.brass)
                                .frame(width: 36, height: 36)
                                .mbWell(radius: MB.Radius.slot)
                        })
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("sales-add-item")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func row(_ it: ItemRowSummary) -> some View {
        let tint: Color = it.tone == .gain ? MB.gain : (it.tone == .loss ? MB.loss : MB.inkSoft)
        return Button { onOpen(it.id) } label: {
            MBRow(title: it.name, subtitle: it.subtitle, leading: {
                ThumbnailView(kind: .trade, key: it.name, size: 36, shape: .square, glyph: it.isService ? Glyph.opsWrench : Glyph.opsBox)
                    .clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
            }, trailing: {
                VStack(alignment: .trailing, spacing: 2) {
                    MBRollingFigure(value: it.price, currency: cur, role: .rowFigure, kind: .amount, feedback: false)
                    Text(it.note).mbText(.caption, color: tint)
                        .animation(MBMotion.flashOut, value: it.tone)
                }
            })
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("sales-item-\(it.id)")
    }
}

struct ProfitBand: View {
    var lo: Double
    var hi: Double
    var cost: Double
    var price: Double

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            let span: Double = max(1e-9, hi - lo)
            let x: CGFloat = CGFloat(min(max((cost - lo) / span, 0), 1)) * g.size.width
            let p: CGFloat = CGFloat(min(max((price - lo) / span, 0), 1)) * g.size.width
            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    Rectangle().fill(Theme.loss.opacity(0.45)).frame(width: x)
                    Rectangle().fill(Theme.gain.opacity(0.45))
                }
                Rectangle().fill(Theme.ink).frame(width: 1.5).offset(x: max(0, x - 0.75))
                Circle().fill(price >= cost ? Theme.gain : Theme.loss).frame(width: 8, height: 8).offset(x: max(0, p - 4))
            }
            .clipShape(Capsule())
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}


private struct PriceSheetLoad: Sendable {
    var page: ItemPageData?
    var curve: PriceCurve?
}

struct ItemPriceSheet: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var itemID: String
    var canList: Bool
    var onClose: () -> Void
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

    private struct PriceExact: Equatable {
        var price: Double
        var units: Double
    }

    var body: some View {
        Group {
            if let page, let cur {
                content(page, cur)
            } else if loaded {
                EmptyState(glyph: Glyph.opsBox, title: "This item no longer exists")
            } else {
                MBSkeletonCard(kind: .wide)
            }
        }
        .task(id: itemID) { await load() }
        .onChange(of: draft) { _, _ in scheduleExact() }
        .onDisappear { refine?.cancel() }
    }

    private func content(_ pg: ItemPageData, _ cur: Currency) -> some View {
        let setBy: String? = pg.item.priceSetter.isOwner || overriding ? nil : pg.item.priceSetter.label
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let who = setBy {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Set by \(who)").mbText(.caption, color: MB.inkSoft)
                        Spacer(minLength: MB.Space.s)
                        Button("Change") { MBHaptics.play(.tick); overriding = true }
                            .buttonStyle(MBSecondaryButtonStyle(size: .small))
                            .accessibilityIdentifier("item-price-take-back")
                    }
                    managerRow("Price", itemAmount(pg.item.price, cur))
                    managerRow("Market price", itemAmount(pg.item.marketPrice, cur))
                    managerRow("Cost each", itemAmount(pg.unitCost, cur))
                } else {
                    priceControls(pg, cur)
                    handBack()
                }
            }
            .coachAnchor(.itemPrice)
            moreSection(pg)
            lossBlock(pg, cur)
            stopSelling(pg.item)
        }
        .mbConfirm($pending)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetTitle(pg.item.name.tidyText)
        .mbSheetFooter { footer(owner: setBy == nil, current: pg.item.price, cur: cur) }
    }

    private func managerRow(_ title: String, _ value: String) -> some View {
        MBRow(title: title, leading: { EmptyView() }, trailing: { Text(value).mbText(.rowFigure, color: MB.ink) })
    }

    @ViewBuilder private func priceControls(_ pg: ItemPageData, _ cur: Currency) -> some View {
        let unit: String = pg.item.isService ? "per service" : "each"
        if let curve, curve.hi > curve.lo {
            let units: Double = unitsFor(curve)
            let weekly: Double = units * (draft - curve.unitCost)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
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
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Type a price")
                    .accessibilityIdentifier("sales-item-price")
                }
                Text(unit).mbText(.caption, color: MB.inkSoft)
            }
            PriceDemandCurve(curve: curve, price: draft)
            MBSlider(value: $draft, range: curve.lo...curve.hi, step: ItemPriceWords.step(market: curve.market, cur: cur),
                     marks: [MBSliderMark(value: curve.unitCost, label: "Cost"), MBSliderMark(value: curve.market, label: "Market")],
                     label: "Price")
                .accessibilityIdentifier("item-price-bar")
            HStack(alignment: .top, spacing: MB.Space.l) {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text("Customers a week").mbText(.caption, color: MB.inkSoft)
                    Text(ItemPriceWords.units(units))
                        .mbText(.cardFigure)
                        .monospacedDigit()
                        .contentTransition(.numericText(value: units))
                        .animation(MBMotion.roll, value: units)
                        .accessibilityIdentifier("item-price-live")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text("Profit a week").mbText(.caption, color: MB.inkSoft)
                    MBRollingFigure(value: weekly, currency: cur, role: .cardFigure, kind: .change, feedback: false)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: MB.Space.s) {
                quickChip("Cheap", curve.market * 0.85, curve, cur)
                quickChip("Market", curve.market, curve, cur)
                quickChip("Premium", curve.market * 1.15, curve, cur)
            }
        } else if curve != nil {
            managerRow("Market price", itemAmount(pg.item.marketPrice, cur))
            managerRow("Cost each", itemAmount(pg.unitCost, cur))
        } else {
            MBSkeletonCard(kind: .wide)
        }
    }

    private func quickChip(_ title: String, _ target: Double, _ curve: PriceCurve, _ cur: Currency) -> some View {
        let value: Double = roundedToCent(target, cur, curve.lo, curve.hi)
        return MBChip(title: title, isSelected: abs(value - draft) < 0.005 * cur.rate) {
            withAnimation(MBMotion.enter) { draft = value }
        }
        .accessibilityIdentifier("item-price-" + title.lowercased())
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
            return PriceSheetLoad(page: pg, curve: PriceCurve(prices: prices, units: units, unitCost: pg.unitCost, market: pg.item.marketPrice, lo: lo, hi: hi))
        }.value
        guard let pg = result.page, let co = e.state.company(cid) else { loaded = true; page = nil; return }
        cur = e.currency(for: co)
        page = pg
        curve = result.curve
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
            Button("Let \(who) set prices") {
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
        }
    }

    private func lossWords(_ pg: ItemPageData, _ cur: Currency) -> String {
        var parts: [String] = []
        if let r = pg.record {
            if r.cost > 0 { parts.append((pg.item.isService ? "supplies " : "materials ") + itemAmount(r.cost, cur)) }
            if r.prep > 0 { parts.append("preparation " + itemAmount(r.prep, cur)) }
        }
        let costWords: String = parts.isEmpty ? "" : " (" + parts.joined(separator: ", ") + ")"
        let setter: String = pg.item.priceSetter.isOwner ? "You set this price." : "\(pg.item.priceSetter.label) sets this price."
        let each: Double = pg.live.cost - pg.live.price
        return "Each sale costs \(itemAmount(pg.live.cost, cur))\(costWords) but brings in \(itemAmount(pg.live.price, cur)): you lose \(itemAmount(each, cur)) each time. \(setter) Raise the price above the cost, or stop selling it."
    }

    @ViewBuilder private func stopSelling(_ it: SalesItem) -> some View {
        if open {
            let name: String = it.name.tidyText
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
        if !discountOptions.isEmpty || canList || pg.item.listedForGroup {
            Button { MBHaptics.play(.tick); withAnimation(MBMotion.enter) { showMore.toggle() } } label: {
                HStack {
                    Text("More").mbText(.name)
                    Spacer(minLength: MB.Space.s)
                    Image(systemName: showMore ? "chevron.up" : "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(MB.inkFaint)
                }
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("item-price-more")
            if showMore {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    promotion(discountOptions, pg.item).mbStagger(0)
                    listToggle(pg.item).mbStagger(1)
                }
            }
        }
    }

    private func footer(owner: Bool, current: Double, cur: Currency) -> some View {
        Button("Done") { finish(owner: owner, current: current, cur: cur) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .guideHint(owner && store.tutorialStep == .setPrice, key: "price.\(itemID)")
            .accessibilityIdentifier("item-price-done")
    }

    private func finish(owner: Bool, current: Double, cur: Currency) {
        if owner, let c = curve {
            let v: Double = roundedToCent(draft, cur, c.lo, c.hi)
            if abs(v - current) > 1e-9 || store.tutorialStep == .setPrice { commitPrice(v, cur) }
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
            let title: String = chosen == 0 ? "End promotion" : (live > 0 ? "Change promotion" : "Start \(chosen)% off for \(w.weeksText)")
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Promotion").mbText(.name)
                    Spacer(minLength: MB.Space.s)
                    if live > 0 { Text("\(live)% off \u{00B7} \(it.discountWeeksLeft.weeksText) left").mbText(.caption, color: MB.inkSoft) }
                }
                MBSegmented(selection: pick, items: [0] + options, title: { (pc: Int) -> String in pc == 0 ? "None" : "\(pc)%" }, style: .tabs, label: "Promotion")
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
        store.show(percent > 0 ? "Promotion: \(Int(percent))% off for \(w.weeksText)" : "Promotion ended")
    }

    @ViewBuilder private func listToggle(_ it: SalesItem) -> some View {
        if canList || it.listedForGroup {
            let on = Binding<Bool>(get: { it.listedForGroup }, set: { (v: Bool) in setListed(v) })
            HStack {
                Text("List for my other companies").mbText(.name)
                Spacer(minLength: MB.Space.s)
                MBSwitch(isOn: on, label: "List for my other companies")
            }
            .frame(minHeight: MB.Space.touch)
        }
    }

    private func setListed(_ v: Bool) {
        let id: Int = companyID
        let item: String = itemID
        let r = store.act { $0.setItemListedForGroup(companyID: id, itemID: item, listed: v) }
        if case .refused(let why)? = r { store.show(why, tone: "warn") }
        else if r?.didChange == true { store.saved(v ? "listed for your companies" : "no longer listed") }
    }
}
