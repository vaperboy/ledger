import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Events
import Simulation

private struct SoftwareLaunchWatch: ViewModifier {
    let phase: SoftwareProducts.Phase
    let name: String
    let store: GameStore
    @AppStorage private var seen: String

    init(companyID: Int, phase: SoftwareProducts.Phase, name: String, store: GameStore) {
        self.phase = phase
        self.name = name
        self.store = store
        _seen = AppStorage(wrappedValue: "", "software.phase.\(companyID)")
    }

    func body(content: Content) -> some View {
        content.task(id: phase.rawValue) {
            let previous = seen
            seen = phase.rawValue
            guard phase == .live, !previous.isEmpty, previous != SoftwareProducts.Phase.live.rawValue else { return }
            MBHaptics.play(.rewardRise)
            MBSound.play(.reward)
            store.show("\(name) is on sale.", tone: "info")
        }
    }
}

enum SoftwareWords {
    static func readiness(live: Bool, weeksLeft: Int?) -> String {
        if live { return "On sale" }
        guard let weeks = weeksLeft else { return "Nobody is building it" }
        return "Ready in " + BuildText.weeks(weeks)
    }

    static func builders(coders: Int, selfHours: Double) -> String {
        let team: String = coders == 1 ? "1 person building" : "\(coders) people building"
        return selfHours > 0 ? team + " and you" : team
    }

    static func saving(weeks: Int?) -> String {
        guard let saved = weeks else { return "Coders in this company" }
        return saved > 0 ? "One more saves " + BuildText.weeks(saved) : "One more saves no time"
    }

    static func priceUnit(model: String) -> String { model == "once" ? "once" : "a month" }

    static func testers(type: String) -> String {
        switch type {
        case "crm": return "estate agents"
        case "book": return "barbers"
        case "acct": return "accountants"
        case "shop": return "caf\u{00E9}s"
        case "job": return "builders"
        case "fleet": return "couriers"
        case "cad": return "engineers"
        case "health": return "dentists"
        case "ticket": return "event companies"
        default: return "wholesalers"
        }
    }

    static func testSplit(own: Int, others: Int) -> String {
        if own == 0 { return "All outside companies" }
        if others == 0 { return "All your own companies" }
        return "\(own) of yours, \(others) outside"
    }

    static func ownTitle(companies: Int) -> String {
        if companies == 0 { return "Your own companies" }
        return companies == 1 ? "1 of your companies uses it" : "\(companies) of your companies use it"
    }
}

struct CompanySoftwareRow: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company

    var body: some View {
        let product: SoftwareProducts.Product? = engine.softwareProduct(companyID: company.id)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Software").mbText(.overline, color: MB.inkFaint)
            Button {
                MBHaptics.play(.tick)
                store.openCompany(company.id, section: .software)
            } label: {
                MBRow(title: product?.name ?? "Build a product", subtitle: subtitle(product), chevron: true)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("company-software")
            .mbCard()
            if let product {
                Color.clear.frame(height: 0)
                    .modifier(SoftwareLaunchWatch(companyID: company.id, phase: product.phase, name: product.name, store: store))
            }
        }
    }

    private func subtitle(_ p: SoftwareProducts.Product?) -> String {
        guard let p else { return "Nothing built yet" }
        if p.phase == .live { return "On sale" }
        let phase: String = p.phase == .beta ? "Test version" : "Being built"
        return "\(phase), \(Figures.percent(p.progress, decimals: 0))"
    }
}

struct CompanySoftwareSection: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var type = SoftwareProducts.types.first?.id ?? ""
    @State private var model = "sub"
    @State private var pending: PendingAction?
    @State private var choosingKind = false

    static func applies(_ co: Company, _ e: GameEngine) -> Bool {
        SoftwareProducts.canBuild(co) || (e.softwareProduct(companyID: co.id) != nil && co.status.isLive)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            TradeHead(height: 240) { MBArt(TradeArt.hero(tradeID: company.type, premisesKind: "office", squareMetres: 120, companyID: company.id)) }
            if let p = engine.softwareProduct(companyID: company.id) {
                product(company, p)
            } else if SoftwareProducts.canBuild(company) {
                start(company)
            } else {
                Text("The company must be open to build software.").mbText(.body, color: MB.inkSoft)
            }
        }
        .mbConfirm($pending)
    }

    private func start(_ co: Company) -> some View {
        let cur = engine.currency(for: co)
        let coder = cur.scaledPrice(65000) / 12
        let kindName = SoftwareProducts.types.first { $0.id == type }?.name ?? type
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            TradeSentence(title: "Build your first product")
            if SoftwareProducts.types.count > 5 {
                MBRow(title: "Kind", subtitle: kindName, chevron: true)
                    .onTapGesture { choosingKind = true }
                    .mbSheet(isPresented: $choosingKind, title: "Kind of software", detent: .page) {
                        VStack(spacing: 0) {
                            ForEach(SoftwareProducts.types, id: \.id) { t in
                                MBRow(title: t.name) {
                                    if t.id == type { MBIconView(.check, size: 16, color: MB.brass) }
                                }
                                .onTapGesture {
                                    type = t.id
                                    choosingKind = false
                                }
                            }
                        }
                    }
            } else {
                MBSegmented(selection: $type, items: SoftwareProducts.types.map(\.id),
                            title: { (id: String) -> String in SoftwareProducts.types.first { $0.id == id }?.name ?? id }, label: "Kind")
            }
            MBSegmented(selection: $model, items: SoftwareProducts.models.map(\.id),
                        title: { (id: String) -> String in SoftwareProducts.models.first { $0.id == id }?.name ?? id }, label: "Customers pay")
            MBFigureGrid(items: [
                MBFigureItem(label: "List price \(SoftwareWords.priceUnit(model: model))", value: cur.compact(SoftwareProducts.listPrice(model, scale: cur.scaledPrice))),
                MBFigureItem(label: "One coder a month", value: cur.compact(coder)),
            ], columns: 2)
            .mbCard()
            Button("Start building") {
                pending = PendingAction(title: "Build \(kindName) software in \(co.name)?", message: "It starts with one coder at about \(cur.compact(coder)) a month from your account, until you change the team. Nothing sells until it is published.", button: "Start", amount: coder, currency: cur, tone: .investment, icon: "chevron.left.forwardslash.chevron.right") {
                    let ok = store.act { $0.startSoftware(companyID: co.id, type: type, model: model) } ?? false
                    if ok {
                        MBHaptics.play(.outcomeGood)
                        store.show("\(co.name) has started building it.", tone: "good")
                    } else {
                        MBHaptics.play(.refuse)
                        store.show("\(co.name) cannot start a product now (it must be open).", tone: "warn")
                    }
                }
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            .accessibilityIdentifier("software-start")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func product(_ co: Company, _ p: SoftwareProducts.Product) -> some View {
        let cur = engine.currency(for: co)
        let coder = cur.scaledPrice(65000) / 12
        let outlook: SoftwareOutlook? = engine.softwareOutlook(companyID: co.id)
        let phase: String = p.phase == .live ? "On sale" : p.phase == .beta ? "Test version" : "Being built"
        let ownMonthly: Double = outlook?.ownMonthly ?? 0
        let team: String = cur.compact(Double(p.coders) * coder) + " a month"
        let saving: String = p.phase == .live ? "Coders in this company" : SoftwareWords.saving(weeks: outlook?.weeksSavedByOneMore)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            TradeSentence(title: p.name, story: "\(p.typeName), \(phase.lowercased())")
            TradeMeter(title: "Finished \(Figures.percent(p.progress, decimals: 0))",
                       value: SoftwareWords.readiness(live: p.phase == .live, weeksLeft: outlook?.weeksLeft), fraction: p.progress)
            VStack(spacing: 0) {
                TradeSheetRow(icon: .team, title: SoftwareWords.builders(coders: p.coders, selfHours: p.selfHours), subtitle: p.coders > 0 ? saving + " \u{00B7} " + team : saving) {
                    HStack(spacing: MB.Space.s) {
                        if p.coders > 0 {
                            Button { setCoders(co, p.coders - 1) } label: { MBIconView(.minus, size: MB.Icon.m, color: MB.ink) }
                                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                                .accessibilityLabel("Take one coder off")
                                .accessibilityIdentifier("software-coder-less")
                        }
                        Button("Add") { setCoders(co, p.coders + 1) }
                            .buttonStyle(MBPrimaryButtonStyle(size: .small))
                            .disabled(p.coders >= 10)
                            .accessibilityIdentifier("software-coder-more")
                    }
                    .mbFixedUnlessLarge()
                }
                TradeSheetRow(icon: .bank, title: "Customers pay", subtitle: p.modelName) {
                    Text("\(cur.compact(p.price)) \(SoftwareWords.priceUnit(model: p.model))").mbText(.rowFigure, color: MB.ink)
                }
                MBSegmented(selection: Binding<String>(get: { p.model }, set: { (id: String) in
                    let name = SoftwareProducts.models.first { $0.id == id }?.name ?? id
                    store.settle(store.act { $0.setSoftwareModel(companyID: co.id, model: id) }, "Customers now pay: \(name.lowercased()).", same: "Customers already pay that way.")
                }), items: SoftwareProducts.models.map(\.id),
                            title: { (id: String) -> String in SoftwareProducts.models.first { $0.id == id }?.name ?? id }, label: "Customers pay")
                TradeSheetRow(icon: .group, title: SoftwareWords.ownTitle(companies: outlook?.ownCompanies ?? 0),
                         subtitle: "They pay \(Figures.percentPoints(Double(p.internalPercent), decimals: 0)) of the price") {
                    if ownMonthly > 0 { Text("+\(cur.compact(ownMonthly)) a month").mbText(.rowFigure, color: MB.gain) }
                }
                MBSegmented(selection: Binding<Int>(get: { p.internalPercent }, set: { (pct: Int) in
                    store.act { $0.setSoftwareInternalPercent(companyID: co.id, percent: pct) }
                    store.saved("\(Figures.percentPoints(Double(pct), decimals: 0)) of the product's capacity goes to your own companies.")
                }), items: [0, 50, 100], title: { (pct: Int) -> String in "\(Figures.percentPoints(Double(pct), decimals: 0))" }, style: .range, label: "Your companies pay")
            }
            FactBox(items: [
                MBFigureItem(label: p.phase == .beta ? "want to try it" : "customers", value: "\(p.customers)"),
                MBFigureItem(label: "sales, last 7 days", value: cur.compact(p.weeklyRevenue)),
                MBFigureItem(label: "spent", value: cur.compact(p.spent)),
            ])
            testing(co, p, outlook: outlook, cur: cur)
            Button(p.selfHours > 0 ? "Stop coding" : "Code yourself") {
                store.act { $0.setSoftwareSelfCoding(companyID: co.id, on: p.selfHours == 0) }
                store.show(p.selfHours > 0 ? "You stopped coding on it." : "You code 20 hours a week on it.", tone: "n")
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .large))
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("software-code")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SoftwareLaunchWatch(companyID: co.id, phase: p.phase, name: p.name, store: store))
    }

    private func setCoders(_ co: Company, _ n: Int) {
        store.settle(store.act { $0.setSoftwareCoders(companyID: co.id, coders: n) }, "Team: \(n) coders.")
    }

    @ViewBuilder private func testing(_ co: Company, _ p: SoftwareProducts.Product, outlook: SoftwareOutlook?, cur: Currency) -> some View {
        let group: String = "\(SoftwareProducts.testers) \(SoftwareWords.testers(type: p.type))"
        if let left = p.trialWeeksLeft {
            MBRow(title: "Testing with \(group)", subtitle: "\(BuildText.weeks(left)) left",
                  leading: { MBIconView(.check, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
        } else if p.trialBoost > 0 {
            MBRow(title: "Tested with \(group)", subtitle: "It sells better for it",
                  leading: { MBIconView(.check, size: MB.Icon.m, color: MB.gain) }, trailing: { EmptyView() })
        } else if SoftwareProducts.canTrial(p), let outlook {
            let cost: String = outlook.testCost > 0 ? ", \(cur.compact(outlook.testCost))" : ""
            MBRow(title: "Test with \(group)", subtitle: SoftwareWords.testSplit(own: outlook.testOwn, others: outlook.testOthers) + cost,
                  leading: { MBIconView(.team, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
            MBConfirmButton(title: "Test it with \(group)", doneTitle: "Started") {
                if store.act({ (e: inout GameEngine) -> Bool in e.startSoftwareTrial(companyID: co.id) }) == true {
                    MBHaptics.play(.outcomeGood)
                } else {
                    MBHaptics.play(.refuse)
                    store.show("There is not enough cash for the test.", tone: "warn")
                }
            }
            .accessibilityIdentifier("software-test")
        }
    }
}
