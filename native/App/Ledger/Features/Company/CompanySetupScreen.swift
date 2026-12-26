import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum SetUpWords {
    static func subtitle(_ setUp: CompanySetUp) -> String { "Set-up: \(setUp.doneCount) of \(setUp.needed.count)" }

    static func list(_ names: [String]) -> String {
        guard names.count > 1, let last = names.last else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + last
    }

    static func title(_ step: SetUpStep, place: String) -> String {
        switch step.kind {
        case .place: return step.done ? "Place: \(place)" : "Find a place"
        case .equipment: return step.done ? "Equipment bought" : "Buy equipment"
        case .sell: return step.done ? "You sell \(list(step.names))" : "Pick what to sell"
        case .goods: return step.done ? "Goods ordered" : "Order goods"
        case .team:
            if !step.needed { return "Hire: not needed" }
            return step.done ? "Team hired" : "Hire a \(step.names.first?.lowercased() ?? "worker")"
        case .other: return step.names.first ?? "One more thing"
        }
    }

    static func detail(_ step: SetUpStep, currency: Currency, blocked: Bool) -> String {
        switch step.kind {
        case .place:
            if step.done { return "\(Int(step.squareMetres)) m², \(currency.amount(step.monthlyRent)) rent a month" }
            if step.squareMetres > 0 { return "The fire check of your room: \(currency.amount(step.cost))" }
            return "About \(currency.amount(step.cost)) to get in"
        case .equipment:
            if step.done { return list(step.names) }
            return "\(list(Array(step.names.prefix(3)))): \(currency.amount(step.cost))"
        case .sell: return step.done ? "Change it any time." : list(step.names)
        case .goods:
            if step.done { return "Ready for the first customers." }
            if blocked { return "About \(currency.amount(step.cost)), after you pick" }
            return "About \(currency.amount(step.cost))"
        case .team:
            if !step.needed { return "You serve the customers yourself." }
            return step.done ? "Ready to work." : "You cannot do this work alone."
        case .other: return step.cost > 0 ? currency.amount(step.cost) : ""
        }
    }

    static func action(_ step: SetUpStep) -> String {
        switch step.kind {
        case .place: return step.squareMetres > 0 ? "Pay the fire check" : "Find a place"
        case .equipment: return "Buy equipment"
        case .sell: return "Choose what to sell"
        case .goods: return "Order goods"
        case .team: return "Hire"
        case .other: return "Do this"
        }
    }

    static func anchor(_ step: SetUpStep) -> CoachStop? {
        switch step.kind {
        case .place: return .setUpPlace
        case .equipment: return .setUpGear
        case .sell: return .setUpSell
        case .goods: return .setUpGoods
        case .team, .other: return nil
        }
    }
}

struct CompanySetupScreen: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var selling = false

    private var currency: Currency { engine.currency(for: company) }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let setUp = engine.companySetUp(companyID: company.id) {
                header(setUp)
                if setUp.canOpen {
                    ready(setUp)
                } else {
                    progress(setUp)
                    steps(setUp)
                    if let offer = setUp.offer { loanCard(offer, setUp) }
                }
                figures(setUp)
                openButton(setUp)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .navigationDestination(isPresented: $selling) {
            WhatYouSellPage(companyID: company.id).modifier(CompanyColours(companyID: company.id))
        }
    }

    private var placeName: String {
        let title = engine.state.premises(ofBusiness: company.id).title
        return title.isEmpty ? "rented" : title
    }

    private func header(_ setUp: CompanySetUp) -> some View {
        let sells: SetUpStep? = setUp.steps.first { $0.kind == .sell }
        let line: String = sells.map { $0.done ? "You sell \(SetUpWords.list($0.names))" : "Nothing to sell yet" } ?? "Not open yet"
        return HStack(spacing: MB.Space.m) {
            MBPortrait(look: ProfileLocal.shared.avatar, mood: nil, size: .l, label: ProfileLocal.shared.name, ring: .none)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(company.name).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                Text(line).mbText(.caption, color: sells?.done == false ? MB.caution : MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func progress(_ setUp: CompanySetUp) -> some View {
        HStack(spacing: MB.Space.xs) {
            ForEach(setUp.needed) { (step: SetUpStep) in
                Capsule().fill(step.done ? MB.gain : MB.hair).frame(height: 6)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(setUp.doneCount) of \(setUp.needed.count) done")
    }

    private func steps(_ setUp: CompanySetUp) -> some View {
        let next: String? = setUp.next?.id
        return MBRowStack {
            ForEach(setUp.steps) { (step: SetUpStep) in
                if setUp.guided && step.id == next {
                    lit(step, number: number(step, setUp))
                } else {
                    row(step, setUp: setUp)
                }
            }
        }
    }

    private func number(_ step: SetUpStep, _ setUp: CompanySetUp) -> Int {
        (setUp.needed.firstIndex { $0.id == step.id } ?? 0) + 1
    }

    private func lit(_ step: SetUpStep, number: Int) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text("\(number)").mbText(.cardTitle, color: MB.brass)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(SetUpWords.title(step, place: placeName)).mbText(.cardTitle).fixedSize(horizontal: false, vertical: true)
                    Text(SetUpWords.detail(step, currency: currency, blocked: false)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
            stepButton(step)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func stepButton(_ step: SetUpStep) -> some View {
        Button(SetUpWords.action(step)) { act(step) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .modifier(SetUpAnchor(stop: SetUpWords.anchor(step)))
            .accessibilityIdentifier("setup-\(step.id)")
    }

    @ViewBuilder private func row(_ step: SetUpStep, setUp: CompanySetUp) -> some View {
        let blocked: Bool = setUp.isBlocked(step)
        let opens: Bool = step.needed && !blocked && (step.done ? step.kind == .sell : !setUp.guided)
        let content = MBRow(title: SetUpWords.title(step, place: placeName), subtitle: SetUpWords.detail(step, currency: currency, blocked: blocked), chevron: opens) {
            mark(step, number: number(step, setUp))
        } trailing: {
            EmptyView()
        }
        if opens {
            Button { act(step) } label: { content }
                .buttonStyle(MBRowButtonStyle())
                .modifier(SetUpAnchor(stop: step.done ? nil : SetUpWords.anchor(step)))
                .accessibilityIdentifier("setup-\(step.id)")
        } else {
            content
                .accessibilityValue(step.done ? "Done" : "")
                .accessibilityIdentifier("setup-row-\(step.id)")
        }
    }

    @ViewBuilder private func mark(_ step: SetUpStep, number: Int) -> some View {
        if step.done {
            MBIconView(.check, size: MB.Icon.m, color: MB.gain)
        } else if !step.needed {
            Text("\u{2013}").mbText(.name, color: MB.inkFaint)
        } else {
            Text("\(number)").mbText(.name, color: MB.inkSoft)
        }
    }

    private func loanCard(_ offer: StartLoanOffer, _ setUp: CompanySetUp) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Bank offer, for your start").mbText(.caption, color: MB.inkSoft)
            Text(currency.amount(offer.amount)).mbText(.pageTitle)
            offerLine("Each month, for \(offer.months / 12) years", currency.amount(offer.monthlyPayment))
            offerLine("Interest", "\(Figures.percent(offer.annualRate, decimals: 1)) a year")
            offerLine("You pay back about", currency.amount(offer.totalBack))
            MBHairline()
            Text("You have \(currency.amount(setUp.cash)). Say no and you can still look, but you cannot pay for what is left.")
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if let grant = setUp.grant {
                Text("A start-up grant comes when you open: a gift of up to \(currency.amount(grant)).")
                    .mbText(.caption, color: MB.gain).fixedSize(horizontal: false, vertical: true)
            }
            Button("Take the loan") { takeLoan() }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .coachAnchor(.takeLoan)
                .accessibilityIdentifier("setup-loan")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.m)
        .background(RoundedRectangle(cornerRadius: MBLandShape.paper, style: .continuous).fill(MBPaperTone.sheet).mbPaperShadow())
        .mbPaperInk()
    }

    private func offerLine(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: MB.Space.s)
            Text(value).mbText(.name)
        }
        .accessibilityElement(children: .combine)
    }

    private func ready(_ setUp: CompanySetUp) -> some View {
        VStack(spacing: MB.Space.s) {
            CompanyPageHero(engine: engine, company: company)
            Text("\(company.name) is ready").mbText(.pageTitle).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            ForEach(setUp.steps) { (step: SetUpStep) in
                MBRow(title: SetUpWords.title(step, place: placeName), subtitle: SetUpWords.detail(step, currency: currency, blocked: false)) {
                    mark(step, number: number(step, setUp))
                } trailing: {
                    EmptyView()
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func figures(_ setUp: CompanySetUp) -> some View {
        VStack(spacing: MB.Space.xs) {
            MBHairline()
            if setUp.monthlyRent + setUp.monthlyLoan > 0 {
                offerLine("Rent and loan, each month", currency.amount(setUp.monthlyRent + setUp.monthlyLoan))
            }
            offerLine("In your account", currency.amount(setUp.cash))
            if setUp.canOpen, let grant = setUp.grant { offerLine("Start-up grant when you open", "up to \(currency.amount(grant))") }
            if !setUp.guided { offerLine("Start-up loan and grant", "first company only") }
        }
    }

    private func openButton(_ setUp: CompanySetUp) -> some View {
        Button("Open the doors") { openDoors() }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .disabled(!setUp.canOpen)
            .coachAnchor(.openDoors, enabled: setUp.canOpen)
            .accessibilityIdentifier("setup-open")
    }

    private func act(_ step: SetUpStep) {
        MBHaptics.play(.tick)
        let id: Int = company.id
        switch step.kind {
        case .place:
            if step.squareMetres > 0 { getPaper("fire_safety") } else { store.openAirStay(companyID: id) }
        case .equipment:
            if let equipment = step.equipmentID {
                store.openMachineMarket(companyID: id, equipmentID: equipment)
            } else {
                store.buildAction("The production line is set up.") { (e: inout GameEngine) -> Result<Void, BuildRefusal> in e.setUpProductionLines(companyID: id) }
            }
        case .sell: selling = true
        case .goods: store.openCompany(id, section: .suppliers)
        case .team: store.push(.hire(id))
        case .other:
            if step.id.hasPrefix("doc:") {
                getPaper(String(step.id.dropFirst(4)))
            } else if step.id == "mw" {
                store.push(.ops(id, OpsPart.equipment.rawValue))
            }
        }
    }

    private func getPaper(_ document: String) {
        let id: Int = company.id
        if store.act({ $0.applyForDocument(companyID: id, documentID: document) }) == .notEnoughCash {
            MBHaptics.play(.refuse)
            store.show("Not enough cash for that fee.", tone: "warn")
        }
    }

    private func takeLoan() {
        let id: Int = company.id
        if store.act({ $0.takeStartLoan(companyID: id) }) == true {
            MBHaptics.play(.stamp)
            MBSound.play(.stamp)
        }
    }

    private func openDoors() {
        let id: Int = company.id
        if store.act({ $0.openDoors(companyID: id) }) == .ok {
            MBHaptics.play(.sealThud)
            MBSound.play(.signature)
            store.show("\(company.name) is open.", tone: "good")
        } else {
            MBHaptics.play(.refuse)
            store.show("Something on the list is not done yet.", tone: "warn")
        }
    }
}

private struct SetUpAnchor: ViewModifier {
    var stop: CoachStop?

    func body(content: Content) -> some View {
        if let stop {
            content.coachAnchor(stop)
        } else {
            content
        }
    }
}

struct WhatYouSellPage: View {
    @Environment(GameStore.self) private var store
    var companyID: Int

    var body: some View {
        MBScroll {
            if let e = store.engine, let company = e.state.company(companyID) {
                if e.canStillChooseSalesChannel(companyID: companyID) {
                    SalesChannelPicker(tradeID: company.type, channel: Binding(get: { .consumers }, set: { (channel: SalesChannel) in
                        store.act { (e: inout GameEngine) -> Void in _ = e.chooseSalesChannel(companyID: companyID, channel: channel) }
                    }))
                }
                CompanySales(engine: e, company: company)
            }
        }
        .mbScreen(title: "What you sell", showsBack: true)
    }
}
