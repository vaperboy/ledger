import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct NewItemChoice: Equatable, Identifiable {
    var id: String
    var name: String
    var retailID: String?
    var note: String

    static let menuTrades: Set<String> = ["cafe", "restaurant", "bakery", "foodtruck"]

    static func all(_ e: GameEngine, company co: Company, isService: Bool) -> [NewItemChoice] {
        let cur: Currency = e.currency(for: co)
        let list: NewItemOptionList = e.newItemOptions(companyID: co.id, isService: isService)
        let taken: Set<String> = Set(list.options.map { (o: NewItemOption) -> String in o.name.lowercased() })
        let extra: [RetailItems.Def] = e.retailAddableItems(companyID: co.id)
            .filter { (d: RetailItems.Def) -> Bool in d.isService == isService && !taken.contains(d.name.lowercased()) }
        let offered: [NewItemChoice] = list.options.map { (o: NewItemOption) -> NewItemChoice in
            NewItemChoice(id: o.id, name: o.name, retailID: nil, note: list.hasMarketAdvisor ? figures(o, cur) : "")
        }
        let ranged: [NewItemChoice] = extra.map { (d: RetailItems.Def) -> NewItemChoice in
            NewItemChoice(id: "retail:" + d.id, name: d.name, retailID: d.id, note: d.note.isEmpty ? "From the trade's range" : d.note)
        }
        return offered + ranged
    }

    static func figures(_ o: NewItemOption, _ cur: Currency) -> String {
        let profit: String = o.profitChange.map { (v: Double) -> String in (v >= 0 ? "+" : "\u{2212}") + cur.compact(abs(v)) + " a week" } ?? "-"
        let market: String = o.marketChange.map { (v: Double) -> String in NumberStyle.home.number(v, decimals: 1, signed: true) + " pts market" } ?? "-"
        return profit + " \u{00B7} " + market
    }

    static func supplierLine(_ names: [String]) -> String {
        names.isEmpty ? "No supplier yet" : "From " + names.joined(separator: ", ")
    }

    static func materialLine(_ material: String, _ supplier: String?) -> String {
        supplier.map { "\(material) from \($0)" } ?? "\(material), no supplier yet"
    }

    static func usesLine(_ uses: [String]) -> String {
        uses.isEmpty ? "Nothing to buy" : "Uses the " + uses.map { $0.lowercased() }.joined(separator: " and ") + " you have"
    }
}

struct NewItemSheet: View {
    @Environment(GameStore.self) var store
    let companyID: Int
    let isService: Bool
    var onClose: () -> Void
    var onAdded: ((String) -> Void)? = nil
    @State private var pending: PendingAction?
    @State private var own = ""
    @State private var picked: String?
    @State private var preview: NewItemPreview?
    @State private var previewOf: String?
    @State private var draft: Double = 0

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            content(e, co)
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: onClose)
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
        }
    }

    @ViewBuilder private func blockedItems(_ e: GameEngine) -> some View {
        let blocked: [SalesItemChoice] = e.salesItemChoices(companyID: companyID).filter { !$0.isOffered && $0.reason != nil }
        if !blocked.isEmpty {
            MBRowStack(inset: 0) {
                ForEach(blocked) { (c: SalesItemChoice) in
                    MBRow(title: c.name, subtitle: c.reason, leading: { MBIconView(.lock, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
                }
            }
            .accessibilityIdentifier("new-item-blocked")
        }
    }

    private func content(_ e: GameEngine, _ co: Company) -> some View {
        let cur: Currency = e.currency(for: co)
        let choices: [NewItemChoice] = NewItemChoice.all(e, company: co, isService: isService)
        let chosen: NewItemChoice? = choices.first { (c: NewItemChoice) -> Bool in c.id == picked } ?? choices.first
        let ready: NewItemPreview? = previewOf == chosen?.id ? preview : nil
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            if let chosen {
                hero(chosen, co)
                if let ready {
                    figures(ready, cur)
                } else {
                    MBSkeletonCard(kind: .wide)
                }
                others(choices, chosen, co)
            } else {
                Text("Nothing new to add right now.").mbText(.body, color: MB.inkSoft)
            }
            if LaterFeatures.offers(.ownProducts) { ownName }
            CompanyAddOns(companyID: companyID, cur: cur)
            blockedItems(e)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbConfirm($pending)
        .mbSheetTitle("New item")
        .mbSheetFooter {
            if let chosen {
                Button(mainTitle(co)) { ask(chosen, cur) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(ready == nil || ready?.refusal != nil)
                    .accessibilityIdentifier("new-item-add")
            }
        }
        .task(id: chosen?.id) { await load(chosen) }
    }

    private func mainTitle(_ co: Company) -> String {
        if isService { return "Offer it" }
        return NewItemChoice.menuTrades.contains(co.type) ? "Put it on the menu" : "Put it on sale"
    }

    private func hero(_ c: NewItemChoice, _ co: Company) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            ProductPicture(keys: ProductArt.keys(co, name: c.name), name: c.name, size: 200)
                .frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(c.name).mbText(.screenTitle).fixedSize(horizontal: false, vertical: true)
                if !c.note.isEmpty {
                    Text(c.note).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder private func figures(_ p: NewItemPreview, _ cur: Currency) -> some View {
        if let why = p.refusal {
            MBRow(title: why, leading: { MBIconView(.warning, size: MB.Icon.m, color: MB.caution) }, trailing: { EmptyView() })
                .accessibilityIdentifier("new-item-refused")
        } else {
            let curve: PriceCurve = PriceCurve(prices: p.prices, units: p.weeklyUnits, unitCost: p.unitCost, market: p.marketPrice,
                                               lo: p.prices.first ?? 0, hi: p.prices.last ?? 0)
            HStack(alignment: .top, spacing: MB.Space.m) {
                figure(itemAmount(p.unitCost, cur), "costs you")
                figure(itemAmount(p.marketPrice, cur), "people pay")
                figure("+" + ItemPriceWords.units(curve.units(at: draft) / 7), "sold a day")
            }
            if curve.hi > curve.lo {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Price").mbText(.name)
                        Spacer(minLength: MB.Space.s)
                        Text(itemAmount(draft, cur)).mbText(.rowFigure, color: MB.inkSoft).monospacedDigit()
                    }
                    MBSlider(value: $draft, range: curve.lo...curve.hi, step: ItemPriceWords.step(market: curve.market, cur: cur), label: "Price")
                        .accessibilityIdentifier("new-item-price")
                    HStack {
                        Text("Cheap").mbText(.caption, color: MB.inkSoft)
                        Spacer()
                        Text("Dear").mbText(.caption, color: MB.inkSoft)
                    }
                }
            }
            MBRowStack {
                if p.materialCost > 0 {
                    MBRow(title: isService ? "Supplies" : "Materials", subtitle: p.material.map { (m: String) -> String in NewItemChoice.materialLine(m, p.supplier) } ?? NewItemChoice.supplierLine(p.suppliers),
                          leading: { MBIconView(.tag, size: MB.Icon.m, color: MB.brass) },
                          trailing: { Text(itemAmount(p.materialCost, cur)).mbText(.rowFigure, color: MB.ink) })
                }
                MBRow(title: NewItemChoice.usesLine(p.uses), subtitle: p.uses.isEmpty ? nil : "Nothing to buy",
                      leading: { MBIconView(.wrench, size: MB.Icon.m, color: MB.brass) },
                      trailing: { MBIconView(.check, size: MB.Icon.m, color: MB.brass) })
            }
        }
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.cardFigure).monospacedDigit()
            Text(label).mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func others(_ choices: [NewItemChoice], _ chosen: NewItemChoice, _ co: Company) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Choose").mbText(.overline, color: MB.inkSoft)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: MB.Space.m) {
                    ForEach(choices) { (c: NewItemChoice) in choiceTile(c, c.id == chosen.id, co) }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func choiceTile(_ c: NewItemChoice, _ isOn: Bool, _ co: Company) -> some View {
        Button {
            MBHaptics.play(.select)
            picked = c.id
        } label: {
            VStack(spacing: MB.Space.xs) {
                ProductPicture(keys: ProductArt.keys(co, name: c.name), name: c.name, size: 64)
                Text(c.name).mbText(.caption, color: isOn ? MB.ink : MB.inkSoft)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Capsule().fill(isOn ? MB.brass : Color.clear).frame(width: 24, height: 3)
            }
            .frame(width: 88)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(c.note.isEmpty ? c.name : c.name + ", " + c.note)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("new-item-option")
    }

    private var ownName: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Your own").mbText(.overline, color: MB.inkSoft)
            HStack(spacing: MB.Space.s) {
                MBField(text: $own)
                Button("Add") { addOwn() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .disabled(own.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private func load(_ c: NewItemChoice?) async {
        guard let c, let e = store.engine else { return }
        let cid: Int = companyID
        let svc: Bool = isService
        let result: NewItemPreview? = await Task.detached(priority: .userInitiated) { () -> NewItemPreview? in
            e.newItemPreview(companyID: cid, name: c.name, isService: svc, retailID: c.retailID)
        }.value
        if Task.isCancelled { return }
        preview = result
        previewOf = c.id
        draft = result?.price ?? 0
    }

    private func ask(_ c: NewItemChoice, _ cur: Currency) {
        let id: Int = companyID
        let price: Double = draft
        let suggested: Double = preview?.price ?? 0
        pending = PendingAction(title: "Add \(c.name)?", message: "It goes on sale at once at \(itemAmount(price, cur)).", button: "Add", alwaysAsk: true,
                                tone: .info, icon: "plus.circle", run: {
            let r: SettingResult?
            if let retail = c.retailID {
                r = store.act { $0.addRetailItem(companyID: id, defID: retail) }
            } else {
                r = store.act { $0.addNewItem(companyID: id, optionID: c.id) }
            }
            if case .refused(let why)? = r {
                MBHaptics.play(.refuse)
                store.show(why, tone: "warn")
                return
            }
            let item: SalesItem? = store.engine?.salesItems(companyID: id).first { (i: SalesItem) -> Bool in i.name.lowercased() == c.name.lowercased() }
            if let item, abs(price - suggested) > 1e-9 {
                let set = store.act { $0.setItemPrice(companyID: id, itemID: item.id, price: price) }
                if case .refused(let why)? = set { store.show(why, tone: "warn") }
            }
            MBHaptics.play(.outcomeGood)
            onClose()
        })
    }

    private func addOwn() {
        let id: Int = companyID
        let svc: Bool = isService
        let name: String = own.trimmingCharacters(in: .whitespaces)
        let r = store.act { $0.addSalesItem(companyID: id, name: name, isService: svc) }
        if case .refused(let why)? = r {
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
        } else {
            MBHaptics.play(.outcomeGood)
            onClose()
            onAdded?(name)
        }
    }
}
