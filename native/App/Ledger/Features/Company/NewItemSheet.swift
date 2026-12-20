import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct NewItemSheet: View {
    @Environment(GameStore.self) var store
    let companyID: Int
    let isService: Bool
    var onClose: () -> Void
    var onHireAdvisor: () -> Void
    var onAdded: ((String) -> Void)? = nil
    @State private var pending: PendingAction?
    @State private var own = ""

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

    private func content(_ e: GameEngine, _ co: Company) -> some View {
        let cur: Currency = e.currency(for: co)
        let list: NewItemOptionList = e.newItemOptions(companyID: companyID, isService: isService)
        let taken: Set<String> = Set(list.options.map { (o: NewItemOption) -> String in o.name.lowercased() })
        let extra: [RetailItems.Def] = e.retailAddableItems(companyID: companyID)
            .filter { (d: RetailItems.Def) -> Bool in d.isService == isService && !taken.contains(d.name.lowercased()) }
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MBRowStack {
                ForEach(list.options) { (o: NewItemOption) in optionRow(o, list.hasMarketAdvisor, cur, co) }
                ForEach(extra, id: \.id) { (d: RetailItems.Def) in catalogueRow(d, co) }
            }
            if list.options.isEmpty && extra.isEmpty {
                Text("Nothing new to add right now.").mbText(.caption, color: MB.inkSoft)
            }
            if !list.hasMarketAdvisor { lockedRow }
            ownName
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbConfirm($pending)
    }

    private func well(_ icon: MBIcon) -> some View {
        ZStack {
            Circle().fill(MB.well)
            MBIconView(icon, size: 18, color: MB.brass)
        }
    }

    private func optionRow(_ o: NewItemOption, _ advisor: Bool, _ cur: Currency, _ co: Company) -> some View {
        Button { ask(o) } label: {
            MBRow(title: o.name, subtitle: advisor ? figures(o, cur) : nil, leading: { ProductPicture(keys: ProductArt.keys(co, name: o.name), name: o.name) }, trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("new-item-option")
    }

    private func figures(_ o: NewItemOption, _ cur: Currency) -> String {
        let profit: String = o.profitChange.map { (v: Double) -> String in (v >= 0 ? "+" : "\u{2212}") + cur.compact(abs(v)) + " a week" } ?? "-"
        let market: String = o.marketChange.map { (v: Double) -> String in NumberStyle.home.number(v, decimals: 1, signed: true) + " pts" } ?? "-"
        return profit + " \u{00B7} " + market
    }

    private func catalogueRow(_ d: RetailItems.Def, _ co: Company) -> some View {
        Button { askCatalogue(d) } label: {
            MBRow(title: d.name, subtitle: "From the trade's range", leading: { ProductPicture(keys: ProductArt.keys(co, name: d.name), name: d.name) }, trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
    }

    private var lockedRow: some View {
        Button { onHireAdvisor() } label: {
            MBRow(title: "Profit and market figures", subtitle: "Locked. Hire a market advisor to see them.", leading: { well(.lock) }, trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("new-item-locked")
    }

    private var ownName: some View {
        HStack(spacing: MB.Space.s) {
            MBField(text: $own)
            Button("Add") { addOwn() }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .disabled(own.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func ask(_ o: NewItemOption) {
        let id: Int = companyID
        let oid: String = o.id
        let name: String = o.name
        pending = PendingAction(title: "Add \(name)?", message: "It goes on sale at once.", button: "Add", alwaysAsk: true,
                                tone: .info, icon: "plus.circle", run: {
            let r = store.act { $0.addNewItem(companyID: id, optionID: oid) }
            finish(r, name)
        })
    }

    private func askCatalogue(_ d: RetailItems.Def) {
        let id: Int = companyID
        let did: String = d.id
        let name: String = d.name
        pending = PendingAction(title: "Add \(name)?", message: "It goes on sale at once.", button: "Add", alwaysAsk: true, tone: .info, icon: "plus.circle", run: {
            let r = store.act { $0.addRetailItem(companyID: id, defID: did) }
            finish(r, name)
        })
    }

    private func addOwn() {
        let id: Int = companyID
        let svc: Bool = isService
        let name: String = own.trimmingCharacters(in: .whitespaces)
        let r = store.act { $0.addSalesItem(companyID: id, name: name, isService: svc) }
        finish(r, name)
    }

    private func finish(_ r: SettingResult?, _ name: String) {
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
