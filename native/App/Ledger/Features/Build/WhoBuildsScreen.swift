import SwiftUI
import GameCore
import Countries
import Property
import Simulation

struct WhoBuildsSummary: ScreenSummary {
    var seller: String = ""
    var contractPrice: Double?
    var contractDays: Int = 0
    var contractCrew: Int?
    var contractWhy: String?
    var ownTotal: Double?
    var ownDays: Int = 0
    var ownMaterials: Double = 0
    var ownCrewCost: Double = 0
    var ownPermit: Double = 0
    var ownCrew: Int = 0
    var ownUpfront: Double = 0
    var ownWhy: String?
    var permitWeeks: Int = 0
    var permitSaved: Int = 0

    var saving: Double {
        guard let contractPrice, let ownTotal else { return 0 }
        return max(contractPrice - ownTotal, 0)
    }

    static func make(_ e: GameEngine, purchase: ContractPurchase) -> WhoBuildsSummary {
        var s = WhoBuildsSummary()
        let contract: Result<ContractQuote, ContractRefusal>
        let own: BuildQuote?
        let why: BuildRefusal?
        switch purchase {
        case .construction(let plot, let kind, let floors, let luxury, _):
            let ref = AssetRef(kind: .plot, id: plot)
            contract = e.quoteConstructionContract(plot: ref, kind: kind, floors: floors, luxury: luxury)
            own = e.buildQuote(plot: ref, kind: kind, floors: floors, luxury: luxury, mode: .selfManaged)
            why = e.startBuildRefusal(plot: ref, kind: kind, floors: floors, luxury: luxury, mode: .selfManaged)
        case .upgrade(let building, let work, let luxury):
            let ref = AssetRef(kind: .building, id: building)
            contract = e.quoteUpgradeContract(building: ref, scope: work.scope, luxury: luxury)
            own = e.upgradeQuote(building: ref, scope: work.scope, luxury: luxury, mode: .selfManaged)
            why = e.upgradeRefusal(building: ref, scope: work.scope, luxury: luxury, mode: .selfManaged)
        default:
            return s
        }
        switch contract {
        case .success(let q):
            s.seller = q.sellerName
            s.contractPrice = q.cashPrice
            s.contractDays = q.buildDays ?? 0
            s.contractCrew = q.crew
            s.contractWhy = q.signBlock?.message
        case .failure(let refusal):
            s.contractWhy = refusal.message
        }
        if let own {
            s.ownTotal = own.materialCost + own.crewCost + own.permitFee
            s.ownDays = (own.permitWeeks + own.weeks) * 7
            s.ownMaterials = own.materialCost
            s.ownCrewCost = own.crewCost
            s.ownPermit = own.permitFee
            s.ownCrew = own.crewNeeded
            s.ownUpfront = own.upfront
            s.permitWeeks = own.permitWeeks
        }
        s.ownWhy = own == nil ? "This cannot be run by you." : why?.message
        s.permitSaved = own.map { (q: BuildQuote) -> Int in max(0, e.plannedPermitWeeks(purchase) - q.permitWeeks) } ?? 0
        return s
    }
}

struct WhoBuildsScreen: View {
    let purchase: ContractPurchase
    @Environment(GameStore.self) private var store
    @State private var asking = false

    private var floorsText: String {
        if case .construction(_, _, let floors, _, _) = purchase { return BuildText.floors(floors) }
        return ""
    }

    var body: some View {
        let target: ContractPurchase = purchase
        let s: WhoBuildsSummary = store.summary("build.who.\(target)") { (e: GameEngine) -> WhoBuildsSummary in
            WhoBuildsSummary.make(e, purchase: target)
        } ?? WhoBuildsSummary()
        VStack(spacing: 0) {
            BuildHeader(title: "Who builds it?", trailing: floorsText)
            MBScroll {
                contractor(s)
                myself(s)
                if s.permitWeeks > 0 {
                    BuildNote(text: s.permitSaved > 0 ? "The permit takes \(BuildText.weeks(s.permitWeeks)). Your good name here saves \(BuildText.weeks(s.permitSaved))." : "The permit takes \(BuildText.weeks(s.permitWeeks)) either way.")
                }
            }
        }
        .buildPage(print: true)
    }

    private func contractor(_ s: WhoBuildsSummary) -> some View {
        WhoCard {
            title("Contractor", s.contractPrice, MBPrintTone.cardInk)
            if s.contractPrice != nil {
                point("\(s.seller.isEmpty ? "A building company" : s.seller), one fixed price", MBPrintTone.cardInk)
                point(s.contractCrew.map { "They buy everything and bring \($0) builders" } ?? "They buy everything and bring the builders", MBPrintTone.cardInk)
                point("Ready in \(BuildText.monthsText(BuildText.months(days: s.contractDays)))", MBPrintTone.cardInk)
            }
            if let why = s.contractWhy { Text(why).mbFace(13, 600, MBPaperTone.stamp).fixedSize(horizontal: false, vertical: true) }
            Button("Hire the contractor") {
                MBHaptics.play(.tick)
                store.push(.contractDeal(purchase))
            }
            .buttonStyle(BuildButtonStyle())
            .disabled(s.contractWhy != nil || s.contractPrice == nil)
            .accessibilityIdentifier("contract-runner-contractor")
        }
    }

    private func myself(_ s: WhoBuildsSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            title("You run the site", s.ownTotal, MB.ink)
            if s.ownTotal != nil {
                if s.saving > 0 { point("Saves \(store.buildMoney(s.saving)) on the contractor", MB.ink) }
                point("You buy the materials, \(store.buildMoney(s.ownMaterials))", MB.ink)
                point("You need \(s.ownCrew) builders of your own, \(store.buildMoney(s.ownCrewCost))", MB.ink)
                if s.ownPermit > 0 { point("Building permit \(store.buildMoney(s.ownPermit))", MB.ink) }
                point("Due today \(store.buildMoney(s.ownUpfront)). Ready in \(BuildText.monthsText(BuildText.months(days: s.ownDays)))", MB.ink)
                point("Work stops when something is missing", MB.ink)
            }
            if let why = s.ownWhy { BuildNote(text: why, color: MB.caution) }
            Button("Run it myself") { start() }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .disabled(s.ownWhy != nil || s.ownTotal == nil)
                .accessibilityIdentifier("contract-runner-myself")
        }
        .padding(MB.Space.page)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: MBLandShape.printCard, style: .continuous).strokeBorder(MBPrintTone.lineSoft, lineWidth: MB.Stroke.hair))
    }

    private func title(_ name: String, _ price: Double?, _ color: Color) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(name).mbFace(19, 700, color, .title)
                Spacer(minLength: MB.Space.s)
                if let price { Text(store.compact(price)).mbFace(19, 700, color, .figure) }
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(name).mbFace(19, 700, color, .title)
                if let price { Text(store.compact(price)).mbFace(19, 700, color, .figure) }
            }
        }
    }

    private func point(_ text: String, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.m) {
            MBIconView(.check, size: MB.Icon.s, color: color)
            Text(text).mbFace(13, 500, color).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func start() {
        guard !asking else { return }
        let target: ContractPurchase = purchase
        asking = true
        Task { @MainActor in
            defer { asking = false }
            if case .construction(let plot, let kind, let floors, _, _) = target, let why = await store.cityPermit(plot: plot, kind: kind, floors: floors) {
                store.show(why, tone: "warn")
                return
            }
            build(target)
        }
    }

    private func build(_ target: ContractPurchase) {
        store.buildAction("The work has started.", { (e: inout GameEngine) -> Result<Int, BuildRefusal> in
            switch target {
            case .construction(let plot, let kind, let floors, let luxury, _):
                return e.startBuild(plot: AssetRef(kind: .plot, id: plot), kind: kind, floors: floors, luxury: luxury, mode: .selfManaged)
            case .upgrade(let building, let work, let luxury):
                return e.upgradeBuilding(AssetRef(kind: .building, id: building), scope: work.scope, luxury: luxury, mode: .selfManaged)
            default:
                return .failure(.notAllowedHere)
            }
        }, then: { (projectID: Int) in store.replaceFlow(with: .buildProject(projectID)) })
    }
}

struct WhoCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) { content() }
            .padding(MB.Space.page)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MBLandShape.printCard, style: .continuous).fill(MBPrintTone.card))
    }
}

extension GameEngine {
    func plannedPermitWeeks(_ purchase: ContractPurchase) -> Int {
        guard case .construction(let plot, let kind, _, _, _) = purchase, let land = buildPlot(plot),
              let country = data.countries[state.homeCountryCode] else { return 0 }
        let tuning = PropertyTuning.bundled
        let rule = ConstructionPlanner.permitRule(kind: kind, scope: .newBuilding(floors: 1), tuning: tuning)
        let code: String = state.plot(AssetRef(kind: .plot, id: land.id))?.country ?? country.code
        return rule.map { ConstructionPlanner.permitWeeks(rule: $0, country: code, tuning: tuning) } ?? 0
    }
}
