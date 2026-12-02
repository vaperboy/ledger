import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

enum CompanyChain {
    static func isRelevant(_ co: Company, _ e: GameEngine) -> Bool {
        co.type != "club" && (co.status == .open || co.status == .closed)
    }
}

struct GrowIntoChain: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var name = ""

    var body: some View {
        if engine.levelOpen(.chain) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text("Start a chain").mbText(.cardTitle, color: MB.ink)
                Text("Every store you add carries one name and one set of rules.").mbText(.caption, color: MB.inkSoft)
                MBField(text: $name)
                MBHoldButton(title: "Hold to start the chain", doneTitle: "Chain started", tone: .gold, identifier: "chain-make") { start() }
            }
            .padding(MB.Space.l)
            .mbCard()
            .onAppear { if name.isEmpty { name = company.name } }
        } else {
            let p: LevelGates.Progress = LevelGates.progress(.chain, engine.state)
            MBLockedCard(title: "Chains", requirement: LevelGates.lockLine(.chain), progress: p.fraction, progressText: "\(p.xpToGo) XP to go") {
                MBCrestWell(art: EmpireArt.trade(company.type), size: .s78, label: company.name)
                    .padding(MB.Space.l)
            }
        }
    }

    private func start() {
        let chosen: String = name.trimmingCharacters(in: .whitespaces)
        let made: Int? = store.act({ $0.startChain(companyID: company.id, name: chosen.isEmpty ? company.name : chosen) }) ?? nil
        if let made {
            store.push(.chain(made))
            store.show("It is now a chain. Add stores or open new ones.", tone: "good")
        } else {
            MBHaptics.play(.refuse)
            store.show("A chain cannot be started yet.", tone: "warn")
        }
    }
}

struct StoreStanding: ScreenSummary {
    var rank: Int
    var count: Int
    var profit: Double
    var index: Int?

    static func make(_ e: GameEngine, companyID: Int, chainID: Int) -> StoreStanding {
        let stores = e.chainSummary(id: chainID)?.stores ?? []
        let ranked = stores.sorted { $0.profit > $1.profit }
        let rank = (ranked.firstIndex { $0.id == companyID } ?? 0) + 1
        let mine: Double = stores.first { $0.id == companyID }?.profit ?? 0
        return StoreStanding(rank: rank, count: stores.count, profit: mine, index: e.branchParent(companyID: companyID)?.index)
    }
}

struct StoreInChainCard: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    var summary: Chains.Summary

    private var standing: StoreStanding? {
        store.summary("storeStanding.\(company.id)") { e in StoreStanding.make(e, companyID: company.id, chainID: summary.id) }
    }

    var body: some View {
        let cur = engine.currency(for: company)
        let s = standing
        let count = summary.stores.count
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(s?.index.map { $0 == 1 ? "Head office of \(count)" : "Branch \($0) of \(count)" } ?? "Store of \(summary.name)")
                .mbText(.cardTitle, color: MB.ink)
            placeLine
            Button { store.push(.chain(summary.id)) } label: {
                MBRow(title: summary.name, subtitle: "All stores, chain rules, managers and new stores · \(summary.reach.label)", chevron: true) {
                    MBCrestWell(art: EmpireArt.trade(summary.tradeID), size: .s44, label: summary.name)
                }
            }
            .buttonStyle(MBRowButtonStyle())
            if let s, count > 1 {
                HStack(alignment: .firstTextBaseline) {
                    Text("No. \(s.rank) of \(count)").mbText(.bigFigure, color: MB.ink).monospacedDigit()
                    Spacer(minLength: MB.Space.s)
                    MBMoney(amount: s.profit, currency: cur, role: .rowFigure, kind: .change)
                }
                .accessibilityElement(children: .combine)
            }
            StoreRules(engine: engine, storeID: company.id)
        }
        .padding(MB.Space.l)
        .mbCard()
    }

    @ViewBuilder private var placeLine: some View {
        if let pos = engine.branchParent(companyID: company.id) {
            let gm: GroupManagement? = store.memo("groupMgmt") { (e: GameEngine) -> GroupManagement in e.groupManagement() }
            let place: String = pos.index == 1 ? "Head-office store of " + summary.name : "Branch \(pos.index) of \(pos.count) of " + summary.name
            let runner: String = ChainWords.runnerName(gm, companyID: company.id)
            let owner: String = ChainWords.lowered(ChainWords.ownerText(engine, companyID: company.id))
            Text(place + ", run by " + runner + ", " + owner)
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("store-chain-place")
        }
    }
}

struct StoreRules: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var storeID: Int

    var body: some View {
        let off = engine.state.company(storeID)?.value("off") ?? .null
        VStack(alignment: .leading, spacing: MB.Space.m) {
            rule(0, "Price step", values: [-1.0, 0.0, 1.0], current: off["price"].double,
                 title: { $0 == 0 ? "Chain" : $0 < 0 ? "Lower" : "Higher" }) { v in
                store.settle(store.act { $0.setStoreRule(companyID: storeID, rule: .priceSteps(v)) }, "Store price rule saved.", same: "That price rule is already set.", tone: "good")
            }
            rule(1, "Local marketing", values: [0.0, 0.01, 0.02], current: off["mkt"].double,
                 title: { $0 == 0 ? "None extra" : "+\(Int(saturating: ($0 * 100).rounded()))%" }) { v in
                store.settle(store.act { $0.setStoreRule(companyID: storeID, rule: .marketing(v)) }, "Store marketing rule saved.", same: "That marketing rule is already set.", tone: "good")
            }
            rule(2, "Pay", values: [-0.1, 0.0, 0.1], current: off["pay"].double,
                 title: { $0 == 0 ? "Chain pay" : $0 < 0 ? "−10%" : "+10%" }) { v in
                store.settle(store.act { $0.setStoreRule(companyID: storeID, rule: .pay(v)) }, "Store pay rule saved.", same: "That pay rule is already set.", tone: "good")
            }
        }
    }

    private func rule(_ index: Int, _ label: String, values: [Double], current: Double, title: @escaping (Double) -> String, set: @escaping (Double) -> Void) -> some View {
        let nearest: Double = values.min(by: { abs($0 - current) < abs($1 - current) }) ?? 0
        let binding = Binding<Double>(get: { nearest }, set: { set($0) })
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            MBSegmented(selection: binding, items: values, title: title, style: .range, label: label)
                .frame(maxWidth: .infinity)
        }
        .mbStagger(index)
    }
}
