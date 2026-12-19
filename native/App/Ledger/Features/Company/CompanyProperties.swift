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

struct CompanyProperties: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var loanToValue = 0.4
    @State private var pending: PendingAction? = nil
    @State private var detail: PropertyRow? = nil
    @State private var seal: String? = nil
    @State private var saleNet: Double? = nil
    @State private var retained: PropertyRow? = nil

    var body: some View {
        if let s = PropertiesSummary.make(engine, company: company) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                portfolioCard(s)
                owned(s)
                forSale(s)
            }
            .mbConfirm($pending)
            .mbSheet(item: $detail, detent: .half) { (p: PropertyRow) in
                PropertySheet(company: company, snapshot: p, currency: s.currency, seal: seal, saleNet: saleNet,
                              ask: { pending = $0 }, sellAction: { sell($0) }, renovate: { renovate($0) }, lease: { lease($0, $1) }, sellBuilding: { sellBuilding($0, $1) })
            }
        }
    }

    private func portfolioCard(_ s: PropertiesSummary) -> some View {
        let pf = s.portfolio
        let count = "\(pf.rows.count) \(pf.rows.count == 1 ? "property" : "properties") \u{00B7} \(Int(saturating: pf.totalUnits.rounded())) \(pf.unitWord)"
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MBHeroFigure(label: "Portfolio value", amount: pf.totalValue, currency: s.currency)
            HStack(alignment: .top, spacing: MB.Space.m) {
                figure("Rent a week") { MBMoney(amount: pf.weeklyRent, currency: s.currency, role: .rowFigure) }
                figure("Gross yield") { Text(NumberStyle.home.percent(pf.grossYield, decimals: 1)).mbText(.rowFigure, color: MB.inkBright) }
                figure("Let") { MBRingGauge(value: pf.occupancy, label: "Let", tone: pf.occupancy < 0.8 ? .caution : .gain, size: .s44) }
            }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(count).mbText(.caption, color: MB.inkSoft)
                Text("Mortgages " + s.currency.short(pf.mortgages)).mbText(.caption, color: pf.mortgages > 0 ? MB.loss : MB.inkSoft)
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func figure<V: View>(_ label: String, @ViewBuilder _ value: () -> V) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(label).mbText(.micro, color: MB.inkFaint)
            value()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func shownRows(_ pf: PropertyPortfolio) -> [PropertyRow] {
        guard let r = retained, !pf.rows.contains(where: { $0.id == r.id }) else { return pf.rows }
        return pf.rows + [r]
    }

    private func owned(_ s: PropertiesSummary) -> some View {
        let rows = shownRows(s.portfolio)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Properties").mbText(.cardTitle, color: MB.ink)
            if rows.isEmpty {
                Text("No property yet. Buy one below to start earning rent.").mbText(.body, color: MB.inkSoft)
            } else {
                LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
                    ForEach(rows, id: \.id) { (p: PropertyRow) in
                        let st: (text: String, state: MBStatusPill.State) = conditionStatus(p.condition)
                        MBObjectCard(picture: TradeArt.property(kind: company.type, propertyID: p.id), name: p.name,
                                     detail: "\(Int(saturating: p.units.rounded())) \(s.portfolio.unitWord) \u{00B7} rent \(s.currency.short(p.rentPerUnit)) each",
                                     gauge: MBObjectGauge(value: p.units > 0 ? p.leasedUnits / p.units : 0, label: "Let", tone: p.vacancy > 0.2 ? .caution : .gain),
                                     statusText: st.text, statusState: st.state, action: { detail = p })
                            .transition(.mbCard)
                    }
                }
            }
        }
    }

    private func forSale(_ s: PropertiesSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("For sale in \(s.city)").mbText(.cardTitle, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text("New list every month").mbText(.caption, color: MB.inkFaint)
            }
            Text("Mortgage").mbText(.caption, color: MB.inkSoft)
            MBSegmented(selection: $loanToValue, items: [0.0, 0.4, 0.6], title: { $0 == 0 ? "No loan" : NumberStyle.home.percent($0, decimals: 0) + " loan" }, style: .tabs, label: "Mortgage")
            Text("Rate \(NumberStyle.home.percent(s.policyRate, decimals: 1)) plus a margin.").mbText(.caption, color: MB.inkFaint)
            LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
                ForEach(s.listings, id: \.id) { (L: PropertyListing) in
                    let st: (text: String, state: MBStatusPill.State) = conditionStatus(L.condition)
                    MBObjectCard(picture: TradeArt.property(kind: company.type, propertyID: L.index), name: L.name,
                                 detail: "\(s.currency.short(L.price)) \u{00B7} yield \(NumberStyle.home.percent(L.grossYield, decimals: 1))",
                                 gauge: nil, statusText: st.text, statusState: st.state, action: { askToBuy(L, s.currency) })
                }
            }
        }
    }

    private var columns: [GridItem] {
        [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible(), spacing: MB.Space.gutter)]
    }

    private func conditionStatus(_ c: Double) -> (text: String, state: MBStatusPill.State) {
        (conditionWord(c), c > 0.6 ? .ok : c >= 0.35 ? .tight : .bad)
    }

    private func askToBuy(_ L: PropertyListing, _ cur: Currency) {
        let loan: String = loanToValue == 0 ? "No loan." : NumberStyle.home.percent(loanToValue, decimals: 0) + " loan."
        pending = PendingAction(title: "Buy this property?", message: "\(L.name)\nPlus 2.5% costs. \(loan)",
                                button: "Buy for " + cur.short(L.price), amount: L.price, currency: cur, tone: .investment, icon: "house") { buy(L) }
    }

    private func buy(_ L: PropertyListing) {
        switch store.act({ $0.buyProperty(companyID: company.id, listingIndex: L.index, loanToValue: loanToValue) }) {
        case .ok?:
            MBHaptics.play(.sealThud)
            MBSound.play(.stamp)
        case .notEnoughCash?: MBHaptics.play(.refuse); store.show("The company needs more cash for the deposit and costs. Put money in under Finances.", tone: "warn")
        case .loanDeclined?: MBHaptics.play(.refuse); store.show("The bank will not lend that much.", tone: "warn")
        default: MBHaptics.play(.refuse); store.show("The property could not be bought now.", tone: "warn")
        }
    }

    private func sell(_ p: PropertyRow) {
        if let net = store.act({ $0.sellProperty(companyID: company.id, propertyID: p.id) }), net > 0 { finishSale(p, net) }
        else { MBHaptics.play(.refuse); store.show("The property could not be sold.", tone: "warn") }
    }

    private func sellBuilding(_ p: PropertyRow, _ o: TenantOffer) {
        if let net = store.act({ $0.sellBuilding(companyID: company.id, propertyID: p.id, offerIndex: o.index) }), net > 0 { finishSale(p, net) }
        else { MBHaptics.play(.refuse); store.show("A company of yours rents space there. End that first.", tone: "warn") }
    }

    private func finishSale(_ p: PropertyRow, _ net: Double) {
        let cur = engine.currency(for: company)
        retained = p
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            saleNet = net
            withAnimation(MBMotion.enter) { seal = "Sold" }
            try? await Task.sleep(for: .milliseconds(900))
            detail = nil
            seal = nil
            saleNet = nil
            withAnimation(MBMotion.exit) { retained = nil }
            try? await Task.sleep(for: .milliseconds(50))
            store.show("Sold for \(cur.short(net)).", tone: "good")
        }
    }

    private func renovate(_ p: PropertyRow) {
        switch store.act({ $0.renovateProperty(companyID: company.id, propertyID: p.id) }) {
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
        guard store.act({ $0.leaseSpace(companyID: company.id, propertyID: p.id, offerIndex: o.index) }) == true else {
            MBHaptics.play(.refuse); store.show("That tenant is no longer interested.", tone: "warn"); return false
        }
        Task { @MainActor in
            withAnimation(MBMotion.enter) { seal = "Signed" }
            try? await Task.sleep(for: .milliseconds(1600))
            withAnimation(MBMotion.fade) { seal = nil }
        }
        return true
    }

    private func conditionWord(_ c: Double) -> String {
        c >= 0.9 ? "Like new" : c >= 0.7 ? "Good condition" : c >= 0.5 ? "Worn" : c >= 0.3 ? "Poor condition" : "Barely usable"
    }
}

private struct PropertySheet: View {
    @Environment(GameStore.self) private var store
    let company: Company
    let snapshot: PropertyRow
    let currency: Currency
    let seal: String?
    let saleNet: Double?
    let ask: (PendingAction) -> Void
    let sellAction: (PropertyRow) -> Void
    let renovate: (PropertyRow) -> Void
    let lease: (PropertyRow, TenantOffer) -> Bool
    let sellBuilding: (PropertyRow, TenantOffer) -> Void

    @State private var offers: [TenantOffer] = []
    @State private var token = 0
    @State private var showTenants = false

    private var row: PropertyRow {
        store.engine?.propertyPortfolio(companyID: company.id)?.rows.first(where: { $0.id == snapshot.id }) ?? snapshot
    }

    var body: some View {
        let p = row
        let share: Double = p.units > 0 ? p.leasedUnits / p.units : 0
        ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                band(p)
                HStack(spacing: MB.Space.xl) {
                    MBRingGauge(value: share, label: "Let", tone: share < 0.8 ? .caution : .gain, size: .s64, centre: NumberStyle.home.percent(share, decimals: 0))
                    MBRingGauge(value: p.condition, label: "Condition", tone: p.condition > 0.6 ? .gain : p.condition >= 0.35 ? .caution : .loss, size: .s64,
                                centre: NumberStyle.home.percent(p.condition, decimals: 0))
                    Spacer(minLength: 0)
                }
                HStack(alignment: .top, spacing: MB.Space.m) {
                    figure("Value", p.value)
                    figure("Mortgage", p.mortgage)
                    figure("Rent a week", p.weeklyRent)
                }
                actions(p)
                if showTenants { tenants(p) }
            }
            .padding(.horizontal, MB.Space.l)
            .padding(.bottom, MB.Space.l)
        }
        .mbSheetTitle(p.name)
        .task(id: token) {
            let e = store.engine
            let id = company.id
            let pid = snapshot.id
            offers = await Task.detached(priority: .userInitiated) { e?.tenantOffers(companyID: id, propertyID: pid) ?? [] }.value
        }
    }

    private func band(_ p: PropertyRow) -> some View {
        ZStack(alignment: .bottomLeading) {
            MBArt(TradeArt.property(kind: company.type, propertyID: p.id))
                .frame(maxWidth: .infinity)
                .frame(height: 120)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
            if let seal {
                MBSeal(text: seal, feel: .sealThud, cue: seal == "Sold" ? nil : .stamp)
                    .padding(MB.Space.m)
                    .transition(.scale(scale: 1.2).combined(with: .opacity))
            }
            if let saleNet, seal == "Sold" {
                MBDeltaLabel(amount: saleNet, text: "+" + currency.short(saleNet))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(MB.Space.m)
            }
        }
    }

    private func figure(_ label: String, _ amount: Double) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(label).mbText(.micro, color: MB.inkFaint)
            MBMoney(amount: amount, currency: currency, role: .rowFigure)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func actions(_ p: PropertyRow) -> some View {
        let cost: Double = store.engine?.renovationCost(companyID: company.id, propertyID: p.id) ?? 0
        return VStack(spacing: MB.Space.s) {
            Button("Renovate \u{00B7} " + currency.short(cost)) {
                ask(PendingAction(title: "Renovate this property?", message: "The work is paid from your account. Better condition raises its value and rent.",
                                  button: "Renovate", amount: cost, currency: currency, tone: .investment, icon: "paintbrush") { renovate(p) })
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            if p.kind == "com" {
                Button(showTenants ? "Hide tenants" : "Tenants") { withAnimation(MBMotion.enter) { showTenants.toggle() } }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            }
            Button("Sell") {
                let tail: String = p.mortgage > 0 ? ", repay the mortgage" : ""
                ask(PendingAction(title: "Sell this property?", message: "Selling on the market costs 2.5% of the value. \(p.name)",
                                  button: "Sell", destructive: true, risk: "About " + currency.short(p.value * 0.975) + tail + ". This cannot be undone.", tone: .danger, icon: "house") { sellAction(p) })
            }
            .buttonStyle(MBQuietButtonStyle(role: .cancel))
        }
        .frame(maxWidth: .infinity)
    }

    private func tenants(_ p: PropertyRow) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            if !p.leases.isEmpty {
                Text("Current tenants").mbText(.overline, color: MB.inkFaint)
                ForEach(Array(p.leases.enumerated()), id: \.offset) { i, l in
                    MBRow(title: l.tenant, subtitle: "\(Int(l.squareMetres)) m\u{00B2}") {
                        VStack(alignment: .trailing, spacing: MB.Space.xs) {
                            MBMoney(amount: l.weeklyRent, currency: currency, role: .smallFigure)
                            let years = (l.weeksLeft + 51) / 52
                            if years > 0 && years <= 12 { MBTermCapsules(total: years, done: 0, unit: "year") }
                        }
                    }
                    .mbStagger(i)
                }
            }
            if offers.isEmpty {
                Text("No space free to let, or nobody interested right now. Offers change every month.").mbText(.caption, color: MB.inkSoft)
            } else {
                Text("Wants to lease").mbText(.overline, color: MB.inkFaint)
                ForEach(Array(offers.enumerated()), id: \.element.id) { i, o in
                    MBRow(title: o.name, subtitle: "\(Int(o.squareMetres)) m\u{00B2} \u{00B7} \(currency.short(o.squareMetres * o.weeklyRentPerM2)) a week \u{00B7} \(o.years) year lease") {
                        Button("Lease") { if lease(p, o) { token += 1 } }
                            .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    }
                    .mbStagger(i)
                }
                Text("Wants to buy the building").mbText(.overline, color: MB.inkFaint).padding(.top, MB.Space.s)
                ForEach(Array(offers.prefix(2).enumerated()), id: \.element.id) { i, o in
                    MBRow(title: o.name, subtitle: "Offers " + currency.short(p.value * o.buyMultiple) + " (\(NumberStyle.home.percent(abs(o.buyMultiple - 1), decimals: 0)) \(o.buyMultiple < 1 ? "under" : "over") value)") {
                        Button("Sell to them") {
                            ask(PendingAction(title: "Sell the building to this tenant?", message: "The tenant takes over the building and your rental income from it ends.",
                                              button: "Sell", destructive: true, tone: .danger, icon: "house") { sellBuilding(p, o) })
                        }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    }
                    .mbStagger(i)
                }
            }
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }
}
