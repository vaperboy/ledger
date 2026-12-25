import SwiftUI
import GameCore
import Finance
import Property
import Simulation

struct ContractDealPush: View {
    let purchase: ContractPurchase
    let finish: (NavRoute) -> Void

    var body: some View {
        ContractDealScreen(purchase: purchase, finish: finish)
            .mbPhoneStyle(MBAppLook.contractPaper)
    }
}

struct ContractDealScreen: View {
    let purchase: ContractPurchase
    var finish: ((NavRoute) -> Void)? = nil

    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var paying = false
    @State private var cityRetry: (() -> Void)?
    @State private var pay: ContractPayChoice = .contract
    @State private var signing = ContractSigning()
    @State private var signingSheet = false
    @State private var sealed: ContractDealSummary?
    @State private var stamped = false

    private var summary: ContractDealSummary? {
        let chosenPay: ContractPayChoice = pay
        let target: ContractPurchase = purchase
        return sealed ?? store.summary("deal.\(target).\(chosenPay)") { (e: GameEngine) -> ContractDealSummary in
            ContractDealSummary.make(e, purchase: target, pay: chosenPay)
        }
    }

    private var onPaper: Bool { signingSheet || sealed != nil }

    private var back: (() -> Void)? {
        guard onPaper else { return nil }
        return { leaveSheet() }
    }

    var body: some View {
        let s: ContractDealSummary = summary ?? ContractDealSummary()
        ContractDesk(title: onPaper ? "Sign the contract" : s.desk) {
            if let cityRetry { MBEmptyState.error(title: CityWords.unreachable, retry: cityRetry) }
            if let why = s.failure {
                MBEmptyState.nothingFound(title: why)
            } else if onPaper {
                signPage(s)
            } else {
                readPage(s)
            }
        }
        .mbBack(back)
        .swipeBackEnabled(canStep: { onPaper }, step: { leaveSheet() })
    }

    @ViewBuilder private func readPage(_ s: ContractDealSummary) -> some View {
        PaperTitle(title: s.paper.heading, line: s.paper.about, seal: true)
        (Text("Between ") + Text(s.paper.seller).bold() + Text(", the seller, and ") + Text(s.paper.buyer).bold() + Text(", the buyer."))
            .mbFace(14, 400, MB.ink, .title)
            .fixedSize(horizontal: false, vertical: true)
        VStack(spacing: 0) {
            ForEach(s.paper.lines) { (l: ContractRowLine) in PaperRow(line: l) }
            ForEach(s.paper.rows) { (l: ContractRowLine) in PaperRow(line: l) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("contract-costs")
        ForEach(Array(s.paper.clauses.enumerated()), id: \.element.id) { (index: Int, clause: ContractClause) in
            PaperClause(number: index + 1, clause: clause)
        }
        if !s.pays.isEmpty {
            PaperSwitch(options: s.pays, chosen: s.pay.rawValue, identifier: { (id: String) -> String in "contract-pay-\(id)" }) { (id: String) in
                pay = ContractPayChoice(rawValue: id) ?? .contract
            }
        }
        if !s.note.isEmpty { Text(s.note).mbFace(12, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
        reason(s)
        Button(s.actionTitle) { proceed(s) }
            .buttonStyle(BuildButtonStyle())
            .disabled(!s.canContinue)
            .coachAnchor(.dealNext, enabled: s.canContinue)
            .accessibilityIdentifier("contract-continue")
    }

    @ViewBuilder private func signPage(_ s: ContractDealSummary) -> some View {
        PaperTitle(title: s.paper.heading, line: s.paper.about)
        VStack(spacing: 0) {
            ForEach(s.paper.signRows) { (l: ContractRowLine) in PaperRow(line: l) }
        }
        HStack(spacing: MB.Space.s) {
            Text("Draw your signature").mbFace(14, 600, MB.ink, .title)
            Spacer(minLength: MB.Space.s)
            Button("Start over") { signing.ink = SignatureInk() }
                .mbFace(13, 600, MB.brass)
                .frame(minHeight: MB.Space.touch)
                .disabled(sealed != nil)
                .accessibilityIdentifier("contract-sign-clear")
        }
        if sealed == nil {
            MBSignaturePad(ink: $signing.ink)
                .coachAnchor(.foundSign, enabled: !signing.ink.isReal)
                .mbPaperInk()
        } else {
            PaperSignature(ink: signing.ink)
                .overlay { if stamped { PaperStamp().mbSealLand(true) } }
                .accessibilityIdentifier("contract-stamped")
        }
        HStack(spacing: MB.Space.s) {
            Text("\(s.paper.buyer), buyer").mbFace(14, 400, MB.inkSoft, .title)
            Spacer(minLength: MB.Space.s)
            Text(today).mbFace(14, 400, MB.inkSoft, .title)
        }
        reason(s)
        Button(s.paper.button) { sign(s) }
            .buttonStyle(BuildButtonStyle())
            .disabled(!signing.canSign || !s.canContinue)
            .coachAnchor(.dealSign, enabled: signing.ink.isReal)
            .accessibilityIdentifier("contract-sign")
    }

    private var today: String { store.engine.map { (e: GameEngine) -> String in BuildText.day(e.state.contractDay) } ?? "" }

    @ViewBuilder private func reason(_ s: ContractDealSummary) -> some View {
        if let why = s.blocked {
            Text(why).mbFace(12, 600, MB.caution)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("contract-why-not")
        }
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
            permitThenSign()
        case .buyNow: buyNow()
        }
    }

    private func permitThenSign() {
        guard case .construction(let plot, let kind, let floors, _, _) = purchase else {
            signingSheet = true
            return
        }
        guard !paying else { return }
        paying = true
        cityRetry = nil
        Task { @MainActor in
            defer { paying = false }
            if let why = await store.cityPermit(plot: plot, kind: kind, floors: floors) {
                if why == CityWords.unreachable { cityRetry = { permitThenSign() } } else { store.show(why, tone: "warn") }
                return
            }
            signingSheet = true
        }
    }

    private func land(_ made: NavRoute) {
        if let finish { finish(made) } else { store.replaceFlow(with: made) }
    }

    private func buyNow() {
        if case .cityPlace(let choice, _) = purchase {
            buyFromCity(choice)
            return
        }
        if case .home(let offer) = purchase {
            buyHome(offer)
            return
        }
        guard case .plot(let city, let district, let kind) = purchase else { return }
        store.buildAction("Plot bought.", { (e: inout GameEngine) -> Result<AssetRef, BuildRefusal> in
            e.buyPlot(cityID: city, district: district, intendedKind: kind)
        }, then: { (ref: AssetRef) in land(.plot(ref.id)) })
    }

    private func buyHome(_ offer: String) {
        let result: Result<String, HomeRefusal>? = store.act { (e: inout GameEngine) -> Result<String, HomeRefusal> in e.buyHome(offerID: offer) }
        switch result {
        case .success(let key)?:
            MBHaptics.play(.sealThud)
            land(.house(key))
        case .failure(let why)?:
            MBHaptics.play(.refuse)
            store.show(why.message, tone: "warn")
        case nil: break
        }
    }

    private func buyFromCity(_ choice: CityPlaceChoice) {
        guard !paying else { return }
        paying = true
        cityRetry = nil
        Task { @MainActor in
            defer { paying = false }
            switch await store.cityDeal(.buy, at: choice, online: online) {
            case .done(let ref):
                MBHaptics.play(.outcomeGood)
                store.show("\(choice.address) is yours.", tone: "good")
                if let ref { land(ref.kind == .plot ? .plot(ref.id) : .building(ref.id)) }
            case .refused(let why) where why == CityWords.unreachable: cityRetry = { buyFromCity(choice) }
            case .refused(let why): store.show(why, tone: "warn")
            }
        }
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
            if let company = outcome.companyID, let made = store.engine.flatMap({ (e: GameEngine) -> ContractPurchase.Founded? in target.founded(e) }) {
                CompanyFounding.celebrate(companyID: company, tradeID: made.tradeID, cityID: made.cityID, cost: nil, funded: first, cashBefore: cashBefore, first: first, store: store)
                store.popToRoot(store.tab)
            } else {
                land(.contract(outcome.contractID))
            }
        }
    }
}
