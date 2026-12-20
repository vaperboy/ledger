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
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Software").mbText(.overline, color: MB.inkFaint)
            if let p = engine.softwareProduct(companyID: company.id) { product(company, p) } else { start(company) }
        }
        .mbConfirm($pending)
    }

    private func start(_ co: Company) -> some View {
        let cur = engine.currency(for: co)
        let coder = cur.scaledPrice(65000) / 12
        let kindName = SoftwareProducts.types.first { $0.id == type }?.name ?? type
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(co.name).mbText(.cardTitle, color: MB.ink)
            if SoftwareProducts.types.count > 5 {
                MBRow(title: "Kind", subtitle: kindName, chevron: true)
                    .onTapGesture { choosingKind = true }
                    .mbSheet(isPresented: $choosingKind, title: "Kind of software", detent: .fit) {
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
            Text("List price \(cur.compact(SoftwareProducts.listPrice(model, scale: cur.scaledPrice)))\(model == "once" ? " once" : " a year") · one coder, about \(cur.compact(coder)) a month. A test version comes at half way; your companies can try it from the equipment shop.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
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
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func figure(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.cardFigure, color: MB.inkBright).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(label).mbText(.caption, color: MB.inkSoft).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func product(_ co: Company, _ p: SoftwareProducts.Product) -> some View {
        let cur = engine.currency(for: co)
        let coder = cur.scaledPrice(65000) / 12
        let phase = p.phase == .live ? "On sale" : p.phase == .beta ? "Test version" : "Being built"
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.l) {
                MBRingGauge(value: p.progress, label: "Build progress", tone: .brass, size: .s96, style: .segments(10),
                            centre: "\(Figures.percent(p.progress, decimals: 0))")
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(p.name).mbText(.cardTitle, color: MB.ink)
                    Text(phase).mbText(.caption, color: MB.inkSoft)
                    Text(co.name).mbText(.caption, color: MB.inkFaint)
                }
            }
            HStack(alignment: .top, spacing: MB.Space.m) {
                figure("Customers", "\(p.customers)")
                figure("Sales last week", cur.compact(p.weeklyRevenue))
                figure("Team cost a month", cur.compact(Double(p.coders) * coder))
            }
            HStack {
                Text("Coders").mbText(.caption, color: MB.inkSoft)
                Spacer()
                MBStepper(value: Binding<Double>(get: { Double(p.coders) }, set: { (v: Double) in
                    let n = Int(v)
                    if n != p.coders { store.settle(store.act { $0.setSoftwareCoders(companyID: co.id, coders: n) }, "Team: \(n) coders.") }
                }), range: 0...20, label: "Coders")
            }
            Button(p.selfHours > 0 ? "Stop coding" : "Code yourself") {
                store.act { $0.setSoftwareSelfCoding(companyID: co.id, on: p.selfHours == 0) }
                store.show(p.selfHours > 0 ? "You stopped coding on it." : "You code 20 hours a week on it.", tone: "n")
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
            Text("Customers pay").mbText(.caption, color: MB.inkSoft)
            MBSegmented(selection: Binding<String>(get: { p.model }, set: { (id: String) in
                let name = SoftwareProducts.models.first { $0.id == id }?.name ?? id
                store.settle(store.act { $0.setSoftwareModel(companyID: co.id, model: id) }, "Customers now pay: \(name.lowercased()).", same: "Customers already pay that way.")
            }), items: SoftwareProducts.models.map(\.id),
                        title: { (id: String) -> String in SoftwareProducts.models.first { $0.id == id }?.name ?? id }, label: "Customers pay")
            HStack(spacing: MB.Space.m) {
                Text("Your companies pay").mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                MBSegmented(selection: Binding<Int>(get: { p.internalPercent }, set: { (pct: Int) in
                    store.act { $0.setSoftwareInternalPercent(companyID: co.id, percent: pct) }
                    store.saved("\(Figures.percentPoints(Double(pct), decimals: 0)) of the product's capacity goes to your own companies.")
                }), items: [0, 50, 100], title: { (pct: Int) -> String in "\(Figures.percentPoints(Double(pct), decimals: 0))" }, style: .range, label: "Your companies pay")
                .frame(maxWidth: 200)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .modifier(SoftwareLaunchWatch(companyID: co.id, phase: p.phase, name: p.name, store: store))
    }
}
