import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct PropertiesSummary {
    let portfolio: PropertyPortfolio
    let listings: [PropertyListing]
    let currency: Currency
    let city: String
    let policyRate: Double

    static func make(_ e: GameEngine, company: Company) -> PropertiesSummary? {
        guard let pf = e.propertyPortfolio(companyID: company.id) else { return nil }
        return PropertiesSummary(portfolio: pf, listings: e.propertyListings(companyID: company.id), currency: e.currency(for: company),
                                 city: e.cityName(company), policyRate: e.state.economy.policyRate)
    }
}

struct PropertyFloor: Identifiable, Equatable {
    var id: Int
    var title: String
    var subtitle: String
    var rent: Double?
    var icon: MBIcon
    var isEmpty: Bool { rent == nil }

    static func amount(_ count: Int, _ unitWord: String) -> String {
        if unitWord == "m2" { return "\(count) m\u{00B2}" }
        return Figures.counted(count, String(unitWord.dropLast()), unitWord)
    }

    static func emptyCount(_ p: PropertyRow) -> Int {
        Int(saturating: (max(0, p.units - p.leasedUnits) * p.vacancy).rounded())
    }

    static func headline(_ p: PropertyRow, unitWord: String) -> String {
        let empty: Int = emptyCount(p)
        if empty == 0 { return "Fully let" }
        return amount(empty, unitWord) + (empty == 1 || unitWord == "m2" ? " is empty" : " are empty")
    }

    static func floors(_ p: PropertyRow, unitWord: String) -> [PropertyFloor] {
        var out: [PropertyFloor] = p.leases.enumerated().map { (i: Int, l: LeaseRow) -> PropertyFloor in
            let left: String = l.weeksLeft < 52 ? Figures.counted(l.weeksLeft, "week", "weeks") : Figures.counted((l.weeksLeft + 51) / 52, "year", "years")
            return PropertyFloor(id: i, title: l.tenant, subtitle: "\(Int(saturating: l.squareMetres.rounded())) m\u{00B2} \u{00B7} " + left + " left",
                                 rent: l.weeklyRent, icon: .store)
        }
        let open: Double = max(0, p.units - p.leasedUnits)
        let empty: Int = emptyCount(p)
        let taken: Int = Int(saturating: open.rounded()) - empty
        if taken > 0 {
            out.append(PropertyFloor(id: -1, title: amount(taken, unitWord) + " let", subtitle: "Open market tenants",
                                     rent: open * (1 - p.vacancy) * p.rentPerUnit, icon: .home))
        }
        if empty > 0 {
            out.append(PropertyFloor(id: -2, title: "Empty", subtitle: amount(empty, unitWord), rent: nil, icon: .building))
        }
        return out
    }
}

struct PropertyPick: Identifiable, Hashable {
    var row: PropertyRow
    var id: Int { row.id }
    static func == (a: PropertyPick, b: PropertyPick) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

private func conditionWord(_ c: Double) -> String {
    c >= 0.9 ? "Like new" : c >= 0.7 ? "Good condition" : c >= 0.5 ? "Worn" : c >= 0.3 ? "Poor condition" : "Barely usable"
}

struct CompanyProperties: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var loanToValue = 0.4
    @State private var pending: PendingAction? = nil
    @State private var detail: PropertyPick? = nil
    @State private var paper: SalePaper?

    var body: some View {
        MBScroll(lazy: false) {
            if let s = store.memo("properties-\(company.id)", { (e: GameEngine) -> PropertiesSummary? in PropertiesSummary.make(e, company: company) }) ?? nil {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    portfolio(s)
                    owned(s)
                    forSale(s)
                }
            }
        }
        .mbConfirm($pending)
        .fullScreenCover(item: $paper) { (p: SalePaper) in
            SalePaperPage(paper: p) { paper = nil }
                .environment(store)
        }
        .navigationDestination(item: $detail) { (p: PropertyPick) in
            PropertyPage(companyID: company.id, snapshot: p.row)
                .modifier(CompanyColours(companyID: company.id))
        }
    }

    private func portfolio(_ s: PropertiesSummary) -> some View {
        let pf = s.portfolio
        let count: String = "\(pf.rows.count) \(pf.rows.count == 1 ? "property" : "properties") \u{00B7} " + PropertyFloor.amount(Int(saturating: pf.totalUnits.rounded()), pf.unitWord)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            TradeHead(height: 220) {
                MBArt(pf.rows.first.map { (p: PropertyRow) -> MBArtKey in TradeArt.property(kind: company.type, propertyID: p.id) } ?? CompanyPictures.premises(engine, company), contentMode: .fit)
            }
            MBHeroFigure(label: "Portfolio value", amount: pf.totalValue, currency: s.currency)
            FactBox(items: [
                MBFigureItem(label: "rent a week", value: s.currency.compact(pf.weeklyRent)),
                MBFigureItem(label: "let", value: Figures.percent(pf.occupancy, decimals: 0), tint: pf.occupancy < 0.8 ? MB.caution : MB.ink),
                MBFigureItem(label: "gross yield", value: Figures.percent(pf.grossYield, decimals: 1)),
            ])
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(count).mbText(.caption, color: MB.inkSoft)
                Text("Mortgages " + s.currency.compact(pf.mortgages)).mbText(.caption, color: pf.mortgages > 0 ? MB.loss : MB.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func owned(_ s: PropertiesSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Properties").mbText(.cardTitle, color: MB.ink).padding(.bottom, MB.Space.s)
            if s.portfolio.rows.isEmpty {
                Text("No property yet. Buy one below to start earning rent.").mbText(.body, color: MB.inkSoft)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(s.portfolio.rows) { (p: PropertyRow) in
                        MBHairline()
                        Button { MBHaptics.play(.tick); detail = PropertyPick(row: p) } label: {
                            PictureRow(art: TradeArt.property(kind: company.type, propertyID: p.id), title: p.name,
                                       subtitle: PropertyFloor.headline(p, unitWord: s.portfolio.unitWord) + " \u{00B7} " + conditionWord(p.condition),
                                       value: s.currency.compact(p.weeklyRent), note: "a week")
                        }
                        .buttonStyle(MBRowButtonStyle())
                        .accessibilityIdentifier("property-\(p.id)")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func forSale(_ s: PropertiesSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("For sale in \(s.city)").mbText(.cardTitle, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text("New list every month").mbText(.caption, color: MB.inkFaint)
            }
            Text("Mortgage").mbText(.caption, color: MB.inkSoft)
            MBSegmented(selection: $loanToValue, items: [0.0, 0.4, 0.6], title: { $0 == 0 ? "No loan" : Figures.percent($0, decimals: 0) + " loan" }, style: .tabs, label: "Mortgage")
            Text("Rate \(Figures.percent(s.policyRate, decimals: 1)) plus a margin.").mbText(.caption, color: MB.inkFaint)
            LazyVStack(spacing: 0) {
                ForEach(s.listings, id: \.id) { (L: PropertyListing) in
                    MBHairline()
                    Button { askToBuy(L, s.currency) } label: {
                        PictureRow(art: TradeArt.property(kind: company.type, propertyID: L.index), title: L.name,
                                   subtitle: PropertyFloor.amount(Int(saturating: L.units.rounded()), s.portfolio.unitWord) + " \u{00B7} " + conditionWord(L.condition),
                                   value: s.currency.compact(L.price), note: "yield " + Figures.percent(L.grossYield, decimals: 1))
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("property-listing-\(L.index)")
                }
            }
        }
    }

    private func askToBuy(_ L: PropertyListing, _ cur: Currency) {
        let loan: String = loanToValue == 0 ? "No loan." : Figures.percent(loanToValue, decimals: 0) + " loan."
        paper = SalePaper(title: "Buy this property", heading: L.name, message: "Plus 2.5% costs. \(loan)",
                          button: "Sign and buy", amount: cur.compact(L.price)) { (signature: String) in buy(L, signature: signature) }
    }

    private func buy(_ L: PropertyListing, signature: String) {
        let companyID: Int = company.id
        let owned: Set<Int> = Set(store.engine?.propertyPortfolio(companyID: companyID)?.rows.map(\.id) ?? [])
        switch store.act({ $0.buyProperty(companyID: companyID, listingIndex: L.index, loanToValue: loanToValue) }) {
        case .ok?:
            let bought: Int = store.engine?.propertyPortfolio(companyID: companyID)?.rows.first { !owned.contains($0.id) }?.id ?? 0
            store.act { (e: inout GameEngine) in
                e.keepSignedDeed(title: "Contract of sale", heading: L.name, party: "The seller", amount: L.price, key: "property.\(companyID).\(bought)", signature: signature)
            }
            MBHaptics.play(.sealThud)
            MBSound.play(.stamp)
        case .notEnoughCash?: MBHaptics.play(.refuse); store.show("You need more cash for the deposit and costs.", tone: "warn")
        case .loanDeclined?: MBHaptics.play(.refuse); store.show("The bank will not lend that much.", tone: "warn")
        default: MBHaptics.play(.refuse); store.show("The property could not be bought now.", tone: "warn")
        }
    }
}

private struct PropertyPage: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let companyID: Int
    let snapshot: PropertyRow

    @State private var pending: PendingAction?
    @State private var offers: [TenantOffer] = []
    @State private var token = 0
    @State private var seal: String?
    @State private var saleNet: Double?

    private var portfolio: PropertyPortfolio? { store.memo("portfolio.\(companyID)") { $0.propertyPortfolio(companyID: companyID) } ?? nil }

    private var row: PropertyRow {
        portfolio?.rows.first(where: { $0.id == snapshot.id }) ?? snapshot
    }

    var body: some View {
        let p: PropertyRow = row
        let company: Company? = store.engine?.state.company(companyID)
        MBScroll(lazy: false) {
            if let e = store.engine, let company, let pf = portfolio {
                let currency: Currency = e.currency(for: company)
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    picture(p, company, currency)
                    TradeSentence(title: PropertyFloor.headline(p, unitWord: pf.unitWord))
                    floors(p, pf.unitWord, currency)
                    FactBox(items: [
                        MBFigureItem(label: "worth", value: currency.compact(p.value)),
                        MBFigureItem(label: "rent a week", value: currency.compact(p.weeklyRent)),
                        MBFigureItem(label: "condition", value: Figures.percent(p.condition, decimals: 0),
                                     tint: p.condition > 0.6 ? MB.ink : p.condition >= 0.35 ? MB.caution : MB.loss),
                    ])
                    if p.mortgage > 0 {
                        MBRow(title: "Mortgage") { MBMoney(amount: p.mortgage, currency: currency, role: .rowFigure) }
                    }
                    actions(p, currency)
                    if p.kind == "com" { tenants(p, currency) }
                    SignedDeedList(title: "Signed paper", key: "property.\(companyID).\(snapshot.id)", older: true)
                }
            }
        }
        .mbScreen(title: p.name, subtitle: company?.name ?? "")
        .mbConfirm($pending)
        .task(id: token) {
            let e = store.engine
            let id = companyID
            let pid = snapshot.id
            offers = await Task.detached(priority: .userInitiated) { e?.tenantOffers(companyID: id, propertyID: pid) ?? [] }.value
        }
    }

    private func picture(_ p: PropertyRow, _ company: Company, _ currency: Currency) -> some View {
        ZStack(alignment: .bottomLeading) {
            TradeHead(height: 270) { MBArt(TradeArt.property(kind: company.type, propertyID: p.id), contentMode: .fit) }
            if let seal {
                MBSeal(text: seal, feel: .sealThud, cue: seal == "Sold" ? nil : .stamp)
                    .padding(MB.Space.m)
                    .transition(.scale(scale: 1.2).combined(with: .opacity))
            }
            if let saleNet, seal == "Sold" {
                MBDeltaLabel(amount: saleNet, text: "+" + currency.compact(saleNet))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(MB.Space.m)
            }
        }
    }

    private func floors(_ p: PropertyRow, _ unitWord: String, _ currency: Currency) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(PropertyFloor.floors(p, unitWord: unitWord)) { (f: PropertyFloor) in
                MBHairline()
                MBRow(title: f.title, subtitle: f.subtitle, leading: {
                    MBIconView(f.icon, size: MB.Icon.l, color: MB.inkSoft)
                }, trailing: {
                    if let rent = f.rent {
                        MBMoney(amount: rent, currency: currency, role: .rowFigure)
                    } else {
                        Button("Let") { MBHaptics.play(.tick); store.openApp(.airStay, request: .airStayLetting(AirStayLettingsPage.placeFocus(p.id))) }
                            .buttonStyle(MBPrimaryButtonStyle(size: .small))
                            .mbFixedUnlessLarge()
                            .accessibilityIdentifier("property-let")
                    }
                })
            }
        }
    }

    private func actions(_ p: PropertyRow, _ currency: Currency) -> some View {
        let cost: Double = store.engine?.renovationCost(companyID: companyID, propertyID: p.id) ?? 0
        return VStack(spacing: MB.Space.s) {
            Button {
                pending = PendingAction(title: "Renovate this property?", message: "The work is paid from your account. Better condition raises its value and rent.",
                                        button: "Renovate", amount: cost, currency: currency, tone: .investment, icon: "paintbrush") { renovate(p) }
            } label: { Text("Renovate \u{00B7} " + currency.compact(cost)).frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            Button("Sell") {
                let tail: String = p.mortgage > 0 ? ", repay the mortgage" : ""
                pending = PendingAction(title: "Sell this property?", message: "Selling on the market costs 2.5% of the value. \(p.name)",
                                        button: "Sell", destructive: true, risk: "About " + currency.compact(p.value * 0.975) + tail + ". This cannot be undone.", tone: .danger, icon: "house") { sell(p) }
            }
            .buttonStyle(MBQuietButtonStyle(role: .cancel))
        }
        .frame(maxWidth: .infinity)
        .disabled(seal == "Sold")
    }

    private func tenants(_ p: PropertyRow, _ currency: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            if offers.isEmpty {
                Text("No space free to let, or nobody interested right now. Offers change every month.").mbText(.caption, color: MB.inkSoft)
            } else {
                Text("Wants to lease").mbText(.cardTitle)
                ForEach(offers) { (o: TenantOffer) in
                    MBHairline()
                    MBRow(title: o.name, subtitle: "\(Int(o.squareMetres)) m\u{00B2} \u{00B7} \(currency.compact(o.squareMetres * o.weeklyRentPerM2)) a week \u{00B7} \(o.years) year lease") {
                        Button("Lease") { if lease(p, o) { token += 1 } }
                            .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    }
                }
                Text("Wants to buy the building").mbText(.cardTitle).padding(.top, MB.Space.s)
                ForEach(Array(offers.prefix(2))) { (o: TenantOffer) in
                    MBHairline()
                    MBRow(title: o.name, subtitle: "Offers " + currency.compact(p.value * o.buyMultiple) + " (\(Figures.percent(abs(o.buyMultiple - 1), decimals: 0)) \(o.buyMultiple < 1 ? "under" : "over") value)") {
                        Button("Sell to them") {
                            pending = PendingAction(title: "Sell the building to this tenant?", message: "The tenant takes over the building and your rental income from it ends.",
                                                    button: "Sell", destructive: true, tone: .danger, icon: "house") { sellBuilding(p, o) }
                        }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    }
                }
            }
        }
    }

    private func sell(_ p: PropertyRow) {
        if let net = store.act({ $0.sellProperty(companyID: companyID, propertyID: p.id) }), net > 0 { finishSale(p, net) }
        else { MBHaptics.play(.refuse); store.show("The property could not be sold.", tone: "warn") }
    }

    private func sellBuilding(_ p: PropertyRow, _ o: TenantOffer) {
        if let net = store.act({ $0.sellBuilding(companyID: companyID, propertyID: p.id, offerIndex: o.index) }), net > 0 { finishSale(p, net) }
        else { MBHaptics.play(.refuse); store.show("A company of yours rents space there. End that first.", tone: "warn") }
    }

    private func finishSale(_ p: PropertyRow, _ net: Double) {
        guard let e = store.engine, let company = e.state.company(companyID) else { return }
        let cur: Currency = e.currency(for: company)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            saleNet = net
            withAnimation(MBMotion.enter) { seal = "Sold" }
            try? await Task.sleep(for: .milliseconds(900))
            dismiss()
            try? await Task.sleep(for: .milliseconds(50))
            store.show("Sold for \(cur.compact(net)).", tone: "good")
        }
    }

    private func renovate(_ p: PropertyRow) {
        switch store.act({ $0.renovateProperty(companyID: companyID, propertyID: p.id) }) {
        case .ok?:
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                MBHaptics.play(.stamp)
                MBSound.play(.stamp)
            }
        case .notEnoughCash?: MBHaptics.play(.refuse); store.show("Not enough in your account.", tone: "warn")
        default: store.show("It cannot be renovated now.", tone: "warn")
        }
    }

    private func lease(_ p: PropertyRow, _ o: TenantOffer) -> Bool {
        guard store.act({ $0.leaseSpace(companyID: companyID, propertyID: p.id, offerIndex: o.index) }) == true else {
            MBHaptics.play(.refuse); store.show("That tenant is no longer interested.", tone: "warn"); return false
        }
        Task { @MainActor in
            withAnimation(MBMotion.enter) { seal = "Signed" }
            try? await Task.sleep(for: .milliseconds(1600))
            withAnimation(MBMotion.fade) { seal = nil }
        }
        return true
    }
}
