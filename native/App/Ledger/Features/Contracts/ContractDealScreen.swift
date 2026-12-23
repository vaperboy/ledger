import SwiftUI
import GameCore
import Finance
import Property
import Simulation

struct ContractDealScreen: View {
    @Environment(\.mbPalette) private var palette
    let purchase: ContractPurchase

    @Environment(GameStore.self) private var store
    @State private var pay: ContractPayChoice = .contract
    @State private var runner: BuildRunner = .contractor
    @State private var signing = ContractSigning()
    @State private var signingSheet = false
    @State private var sealed: ContractDealSummary?
    @State private var stamped = false

    private var summary: ContractDealSummary? {
        let chosenPay: ContractPayChoice = pay
        let chosenRunner: BuildRunner = runner
        let target: ContractPurchase = purchase
        return sealed ?? store.summary("deal.\(target).\(chosenPay).\(chosenRunner)") { (e: GameEngine) -> ContractDealSummary in
            ContractDealSummary.make(e, purchase: target, pay: chosenPay, runner: chosenRunner)
        }
    }

    private var onPaper: Bool { signingSheet || sealed != nil }

    private var back: (() -> Void)? {
        guard onPaper else { return nil }
        return { leaveSheet() }
    }

    var body: some View {
        let s: ContractDealSummary = summary ?? ContractDealSummary()
        MBScroll(lazy: false) {
            if let why = s.failure {
                MBEmptyState.nothingFound(title: why)
            } else if onPaper {
                sheet(s)
            } else {
                details(s)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { if s.failure == nil { footer(s) } }
        .mbScreen(title: onPaper ? "Sign the contract" : s.title, subtitle: s.subtitle)
        .mbBack(back)
        .swipeBackEnabled(canStep: { onPaper }, step: { leaveSheet() })
    }

    @ViewBuilder private func details(_ s: ContractDealSummary) -> some View {
        if purchase.choosesPremisesFinancing {
            ContractCard {
                HStack(alignment: .firstTextBaseline) {
                    Text(s.priceCaption).mbText(.body, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    Text(s.price).mbText(.heroFigure, color: MB.inkBright)
                }
            }
            Text(s.payTitle).mbText(.cardTitle).frame(maxWidth: .infinity, alignment: .leading)
            ForEach(s.pays) { (o: ContractOption) in payCard(o, selected: o.id == s.pay.rawValue) }
            Text(s.payNote).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        } else {
            if !s.price.isEmpty { priceCard(s) }
            if !s.runners.isEmpty { buildCard(s) }
            if !s.payRows.isEmpty { payRowsCard(s) }
        }
    }

    private func priceCard(_ s: ContractDealSummary) -> some View {
        ContractCard {
            Text(s.priceCaption).mbText(.caption, color: MB.inkSoft)
            HStack(alignment: .firstTextBaseline) {
                Text(s.price).mbText(.heroFigure, color: MB.inkBright)
                Spacer(minLength: MB.Space.s)
                if !s.size.isEmpty { Text(s.size).mbText(.bodyStrong, color: MB.brass) }
            }
            MBHairline()
            ForEach(s.lines) { (l: ContractRowLine) in ContractLine(line: l) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("contract-costs")
    }

    private func buildCard(_ s: ContractDealSummary) -> some View {
        ContractCard {
            Text("Who builds it").mbText(.cardTitle)
            HStack(alignment: .top, spacing: MB.Space.s) {
                ForEach(s.runners) { (o: ContractOption) in
                    ContractTile(option: o, selected: o.id == s.runner.rawValue, identifier: "contract-runner-\(o.id)") {
                        runner = BuildRunner(rawValue: o.id) ?? .contractor
                    }
                }
            }
            ForEach(s.runners.filter { $0.blocked != nil }) { (o: ContractOption) in blockedLine(o) }
            ContractTiles(figures: s.buildFigures)
            Text(s.buildNote).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func payRowsCard(_ s: ContractDealSummary) -> some View {
        ContractCard {
            Text(s.payTitle).mbText(.cardTitle)
            if !s.pays.isEmpty {
                HStack(alignment: .top, spacing: MB.Space.s) {
                    ForEach(s.pays) { (o: ContractOption) in
                        ContractTile(option: o, selected: o.id == s.pay.rawValue, identifier: "contract-pay-\(o.id)") {
                            pay = ContractPayChoice(rawValue: o.id) ?? .contract
                        }
                    }
                }
                ForEach(s.pays.filter { $0.blocked != nil }) { (o: ContractOption) in blockedLine(o) }
            }
            ForEach(s.payRows) { (l: ContractRowLine) in ContractLine(line: l) }
            Text(s.payNote).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func blockedLine(_ o: ContractOption) -> some View {
        Text("\(o.title): \(o.blocked ?? "")").mbText(.caption, color: MB.caution)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("contract-blocked-\(o.id)")
    }

    private func payCard(_ o: ContractOption, selected: Bool) -> some View {
        Button {
            MBHaptics.play(.select)
            pay = ContractPayChoice(rawValue: o.id) ?? .contract
        } label: {
            ContractCard {
                HStack(spacing: MB.Space.s) {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(o.title).mbText(.name)
                        Text(o.subtitle).mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer(minLength: MB.Space.s)
                    ZStack {
                        Circle().strokeBorder(MBInk(selected ? MB.brass : MB.hairStrong), lineWidth: MB.Stroke.rim).frame(width: MB.Icon.l, height: MB.Icon.l)
                        if selected { Circle().fill(MBInk(MB.brass)).frame(width: MB.Space.m, height: MB.Space.m) }
                    }
                }
                MBHairline()
                ForEach(o.rows) { (l: ContractRowLine) in ContractLine(line: l) }
                if let why = o.blocked {
                    Text(why).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                }
            }
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(palette.isPhone ? palette.edge : MB.selectedEdge, lineWidth: MB.Stroke.hair)
                }
            }
            .opacity(o.blocked == nil ? 1 : 0.5)
        }
        .buttonStyle(MBPressStyle())
        .disabled(o.blocked != nil)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("contract-pay-\(o.id)")
    }

    private func sheet(_ s: ContractDealSummary) -> some View {
        VStack(spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text(s.paper.heading).mbText(.momentTitle, color: MB.ink)
                Text(s.paper.intro).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                ForEach(s.paper.rows) { (l: ContractRowLine) in ContractLine(line: l) }
                Text("Sign in the box").mbText(.caption, color: MB.inkSoft)
                if sealed == nil {
                    MBSignaturePad(ink: $signing.ink)
                } else {
                    MBSignatureBox(ink: signing.ink)
                        .overlay { if stamped { MBSeal(text: "Signed").mbSealLand(true) } }
                        .accessibilityIdentifier("contract-stamped")
                }
            }
            .padding(MB.Space.page)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.paper))
            .mbPaperInk()
            Text("Draw your signature with a finger, then press the button to sign.")
                .mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func footer(_ s: ContractDealSummary) -> some View {
        VStack(spacing: MB.Space.s) {
            if let why = s.blocked {
                Text(why).mbText(.caption, color: MB.caution)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("contract-why-not")
            }
            if onPaper {
                Button(s.paper.button) { sign(s) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(!signing.canSign || !s.canContinue)
                    .accessibilityIdentifier("contract-sign")
            } else {
                Button(s.actionTitle) { proceed(s) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(!s.canContinue)
                    .accessibilityIdentifier("contract-continue")
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity)
        .background { (palette.isPhone ? palette.look.raised : MB.groundDeep).ignoresSafeArea(edges: .bottom) }
    }

    private func leaveSheet() {
        guard sealed == nil else { return }
        signing = ContractSigning()
        signingSheet = false
    }

    private func proceed(_ s: ContractDealSummary) {
        switch s.action {
        case .sign:
            MBHaptics.play(.pressMain)
            signingSheet = true
        case .buyNow: buyNow()
        case .start: startWorks()
        }
    }

    private func buyNow() {
        guard case .plot(let city, let district, let kind) = purchase else { return }
        store.buildAction("Plot bought.", { (e: inout GameEngine) -> Result<AssetRef, BuildRefusal> in
            e.buyPlot(cityID: city, district: district, intendedKind: kind)
        }, then: { (ref: AssetRef) in store.replaceTop(with: .plot(ref.id)) })
    }

    private func startWorks() {
        let target: ContractPurchase = purchase
        store.buildAction("The work has started.", { (e: inout GameEngine) -> Result<Int, BuildRefusal> in
            switch target {
            case .construction(let plot, let kind, let floors, let luxury):
                return e.startBuild(plot: AssetRef(kind: .plot, id: plot), kind: kind, floors: floors, luxury: luxury, mode: .selfManaged)
            case .upgrade(let building, let work, let luxury):
                return e.upgradeBuilding(AssetRef(kind: .building, id: building), scope: work.scope, luxury: luxury, mode: .selfManaged)
            default:
                return .failure(.notAllowedHere)
            }
        }, then: { (projectID: Int) in store.replaceTop(with: .buildProject(projectID)) })
    }

    private func sign(_ s: ContractDealSummary) {
        let target: ContractPurchase = purchase
        let chosen: ContractPayChoice = s.pay
        var refusal: ContractRefusal?
        let cashBefore: Double = store.engine.map { Payments.liquid($0.state) } ?? 0
        let first: Bool = store.engine.map { (e: GameEngine) -> Bool in !e.state.companies.contains { $0.status.isLive } } ?? false
        let outcome: ContractSignOutcome? = signing.sign { () -> ContractSignOutcome? in
            let result: Result<ContractSignOutcome, ContractRefusal>? = store.act { (e: inout GameEngine) -> Result<ContractSignOutcome, ContractRefusal> in
                target.sign(&e, pay: chosen)
            }
            switch result {
            case .success(let value)?: return value
            case .failure(let why)?: refusal = why; return nil
            case nil: return nil
            }
        }
        guard let outcome else {
            if let refusal {
                MBHaptics.play(.refuse)
                store.show(refusal.message, tone: "warn")
            }
            return
        }
        let ink: String = signing.ink.encoded
        store.act { $0.storeContractSignature(ink, contractID: outcome.contractID) }
        if let other = outcome.premisesContractID { store.act { $0.storeContractSignature(ink, contractID: other) } }
        sealed = s
        MBSound.play(.signature)
        Task { @MainActor in
            await MBMotion.sleep(MBMotion.medium)
            stamped = true
            await MBMotion.sleep(MBMotion.sweep)
            if case .founding(let order) = target, let company = outcome.companyID {
                CompanyFounding.celebrate(companyID: company, tradeID: order.tradeID, cityID: order.cityID, cost: nil, cashBefore: cashBefore, first: first, store: store)
                store.popToRoot(store.tab)
            } else {
                store.replaceTop(with: .contract(outcome.contractID))
            }
        }
    }
}

struct ContractCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(MB.Space.l)
            .mbGlassPanel(radius: MB.Radius.card)
    }
}

struct ContractLine: View {
    var line: ContractRowLine

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(line.label).mbText(.body, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Text(line.value).mbText(.rowFigure, color: line.warns ? MB.caution : MB.ink).multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

struct ContractTile: View {
    @Environment(\.mbAccent) private var accent
    @Environment(\.mbPalette) private var palette
    var option: ContractOption
    var selected: Bool
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.select)
            action()
        } label: {
            VStack(spacing: MB.Space.xxs) {
                Text(option.title).mbText(.name)
                Text(option.subtitle).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.row)
            .padding(MB.Space.s)
            .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(palette.isPhone ? (selected ? palette.look.selected : palette.well) : (selected ? MB.selectedTop : MB.well)))
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).strokeBorder(palette.isPhone ? (selected ? palette.ink(MB.brass, accent) : palette.hair) : (selected ? MB.selectedEdge : MB.hair), lineWidth: MB.Stroke.hair))
            .opacity(option.blocked == nil ? 1 : 0.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .disabled(option.blocked != nil)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

struct ContractTiles: View {
    var figures: [ContractRowLine]

    var body: some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            ForEach(figures) { (f: ContractRowLine) in
                VStack(spacing: MB.Space.xxs) {
                    Text(f.value).mbText(.rowFigure).lineLimit(2).minimumScaleFactor(0.6).multilineTextAlignment(.center)
                    Text(f.label).mbText(.caption, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, MB.Space.s)
                .padding(.horizontal, MB.Space.xs)
                .mbWell()
                .accessibilityElement(children: .combine)
            }
        }
    }
}
