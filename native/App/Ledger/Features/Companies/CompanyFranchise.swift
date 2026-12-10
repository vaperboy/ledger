import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct FranchiseHalfTile: View {
    var label: String
    var value: String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            Text(value).mbText(.rowFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct FranchiseeCard: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company

    var body: some View {
        let f = company.value("franchise")
        let cur = engine.currency(for: company)
        let minQ = engine.franchiseMinimumQuality(companyID: company.id)
        let buyout = engine.franchiseBuyout(companyID: company.id)
        let brand = engine.franchiseBrand(f["brandId"].string)
        let below: Bool = company.quality < minQ
        let ratio: Double = minQ > 0 ? min(1, company.quality / minQ) : 1
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                MBCrestWell(art: EmpireArt.trade(brand?.tradeID ?? company.type), size: .s44, label: f["brandName"].string)
                Text(f["brandName"].string).mbText(.cardTitle, color: MB.ink).lineLimit(2)
                Spacer(minLength: MB.Space.s)
                MBRingGauge(value: ratio, label: "Standard", tone: below ? .loss : .gain, size: .s44)
            }
            if below { MBStatusPill(text: "Below standard", state: .bad) }
            VStack(spacing: 0) {
                MBRow(title: "Royalty", subtitle: nil) { Text(NumberStyle.home.percent(f["roy"].double, decimals: 1) + " of revenue").mbText(.rowFigure, color: MB.ink) }
                MBRow(title: "Marketing fund", subtitle: nil) { Text(NumberStyle.home.percent(f["mkt"].double, decimals: 0) + " of revenue").mbText(.rowFigure, color: MB.ink) }
                MBRow(title: "Brand", subtitle: "Your quality keeps it strong or drags it down.") { Text(FranchiseBrands.brandWord(f["brand"].double)).mbText(.rowFigure, color: MB.ink) }
                MBRow(title: "Quality", subtitle: below ? "Below the standard: the franchisor warns, then ends the contract." : nil) {
                    Text(Words.level(company.quality, scale: .quality) + " (asks " + Words.level(minQ, scale: .quality).lowercased() + ")").mbText(.rowFigure, color: below ? MB.loss : MB.ink)
                }
                if !f["end"].isNull {
                    MBRow(title: "Contract ends", subtitle: nil) { Text(GameCalendar.dateString(week: f["end"].int, dayOffset: 0)).mbText(.rowFigure, color: MB.ink) }
                }
                if f["owed"].double > 0.5 {
                    MBRow(title: "Royalties owed", subtitle: "Paid first from your account; unpaid parts pile up.") { Text(cur.short(f["owed"].double)).mbText(.rowFigure, color: MB.loss) }
                }
            }
            Text("Leaving costs \(cur.short(buyout)), including any royalties you owe. You lose much of the brand awareness.").mbText(.caption, color: MB.inkSoft)
            MBHoldButton(title: "Hold to leave", doneTitle: "Left", tone: .danger) { leave() }
        }
        .padding(MB.Space.l)
        .mbCard()
    }

    private func leave() {
        if store.act({ $0.leaveFranchise(companyID: company.id) }) == true {
            store.show("\(company.name) is now independent.", tone: "n")
        } else {
            MBHaptics.play(.refuse)
            store.show("The franchise could not be left now. The company may not have the cash for the buyout.", tone: "warn")
        }
    }
}

struct FranchisingEntry: View {
    @Environment(GameStore.self) var store
    var companyID: Int

    var body: some View {
        if let e = store.engine, e.isFranchisor(companyID: companyID) || e.canFranchise(companyID: companyID) {
            let on: Bool = e.isFranchisor(companyID: companyID)
            let units: Int = e.franchiseSystem(companyID: companyID)["units"].array.count
            let waiting: Int = e.franchiseApplicants(companyID: companyID).count
            Button {
                MBHaptics.play(.tick)
                store.push(.franchising(companyID))
            } label: {
                MBRow(title: on ? "Franchising" : "Franchise this company",
                      subtitle: on ? "Applications, applicants and units" : "Others open units under your name for a fee and a royalty",
                      chevron: true, leading: {
                          MBIconView(.team, size: MB.Icon.m, color: MB.brass)
                      }, trailing: {
                          HStack(spacing: MB.Space.s) {
                              if on { Text("\(units) \(units == 1 ? "unit" : "units")").mbText(.rowFigure, color: MB.ink) }
                              if waiting > 0 { MBBadge(count: waiting) }
                          }
                      })
            }
            .buttonStyle(MBPressStyle())
        }
    }
}

struct FranchisingSummary: ScreenSummary {
    struct Unit: Equatable, Identifiable, Sendable {
        var id: Int
        var name: String
        var city: String
        var revenue: Double
        var profit: Double
        var owed: Double
        var end: Int
        var owedText: String
    }

    struct City: Equatable, Identifiable, Sendable {
        var id: String
        var units: [Unit]
        var revenue: Double
        var caption: String
    }

    struct Person: Equatable, Identifiable, Sendable {
        var id: Int
        var name: String
        var subtitle: String
        var coverage: Double
    }

    struct Master: Equatable, Identifiable, Sendable {
        var id: String
        var title: String
        var subtitle: String
        var waitingWeeks: Int?
    }

    var companyID: Int
    var name: String
    var crest: MBArtKey
    var open: Bool
    var royalty: Double
    var help: Int
    var fee: Double
    var income: Double
    var units: [Unit]
    var cities: [City]
    var applicants: [Person]
    var masters: [Master]
    var canSellMaster: Bool

    static func make(_ e: GameEngine, companyID: Int) -> FranchisingSummary? {
        guard let co = e.state.company(companyID) else { return nil }
        let cur: Currency = e.currency(for: co)
        let f = e.franchiseSystem(companyID: companyID)
        let units: [Unit] = f["units"].array.map { (u: JSONValue) -> Unit in
            let city: String = e.data.countries.city(u["city"].string, preferring: co.countryCode)?.city.name ?? "Elsewhere"
            return Unit(id: u["id"].int, name: u["name"].string, city: city, revenue: u["rev"].double, profit: u["prof"].double,
                        owed: u["owed"].double, end: u["end"].int, owedText: cur.short(u["owed"].double))
        }
        let grouped: [String: [Unit]] = Dictionary(grouping: units, by: { $0.city })
        let cities: [City] = grouped.map { (k: String, v: [Unit]) -> City in
            let sorted: [Unit] = v.sorted { $0.revenue > $1.revenue }
            let total: Double = sorted.reduce(0) { $0 + $1.revenue }
            return City(id: k, units: sorted, revenue: total, caption: "\(sorted.count) \(sorted.count == 1 ? "unit" : "units")" + (total > 0.5 ? " · \(cur.short(total)) a week" : ""))
        }.sorted { $0.revenue > $1.revenue }
        let standard: Franchising.TalkTerms = e.standardTalkTerms(companyID: companyID)
        let people: [Person] = e.franchiseApplicants(companyID: companyID).map { (a: Franchising.Applicant) -> Person in
            var coverage: Double = 1
            if let s = e.talkSums(companyID: companyID, applicantID: a.id, terms: standard), s.need > 0 { coverage = min(1, a.capital / s.need) }
            let city: String = e.data.countries.city(a.cityID, preferring: co.countryCode)?.city.name ?? ""
            let who: String = a.isPlayer ? "Player \(a.profileCode) · " : ""
            return Person(id: a.id, name: a.name, subtitle: who + (city.isEmpty ? "" : city + " · ") + "Has \(cur.short(a.capital)) of own money", coverage: coverage)
        }
        let rawMasters = f["masters"].array
        let masters: [Master] = rawMasters.map { (m: JSONValue) -> Master in
            let c = e.data.countries[m["c"].string]
            let waiting: Bool = e.state.week < m["ready"].int
            return Master(id: m["c"].string, title: "\(c?.flag ?? "") \(c?.name ?? m["c"].string)",
                          subtitle: waiting ? "Registering" : "\(m["n"].int) units" + (m["rev"].double > 0.5 ? " · \(cur.short(m["rev"].double)) a week" : ""),
                          waitingWeeks: waiting ? m["ready"].int - e.state.week : nil)
        }
        let free = e.masterFranchiseCountries(companyID: companyID).filter { (c: Country) -> Bool in !rawMasters.contains { $0["c"].string == c.code } }
        return FranchisingSummary(companyID: companyID, name: co.name, crest: EmpireArt.company(companyID, in: e), open: e.franchiseApplicationsOpen(companyID: companyID),
                                  royalty: f["roy"].double, help: min(1, f["supp"].int), fee: f["fee"].double, income: f["income"].double,
                                  units: units, cities: cities, applicants: people, masters: masters, canSellMaster: !free.isEmpty)
    }
}

struct FranchisingScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    @ObservedObject private var deals: PlayerDealsStore = PlayerDealsStore.shared
    var companyID: Int

    var body: some View {
        let name: String = store.engine?.state.company(companyID)?.name ?? ""
        Group {
            if let e = store.engine, let co = e.state.company(companyID) {
                MBScroll { content(e, co) }
            } else {
                MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                    .frame(maxWidth: .infinity, minHeight: 360)
                    .padding(.top, MB.Space.xxl)
                    .accessibilityIdentifier("empty-companyGone")
            }
        }
        .mbScreen(title: "Franchising", subtitle: name, showsBack: true)
        .task { deals.sync(store) }
    }

    @ViewBuilder private func content(_ e: GameEngine, _ co: Company) -> some View {
        if e.isFranchisor(companyID: co.id) {
            FranchisingBody(companyID: co.id, deals: deals)
                .transition(.mbCard)
        } else if e.levelOpen(.franchise) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text("Others open units under your name for an entry fee and a royalty on their sales. You agree the terms with each applicant.")
                    .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                MBHoldButton(title: "Hold to franchise", doneTitle: "Franchised", tone: .gold, identifier: "franchise-launch") { launch(co) }
            }
            .padding(MB.Space.l)
            .mbCard()
        } else {
            MBLockedCard(title: LevelGates.title(.franchise), requirement: LevelGates.lockLine(.franchise),
                         progress: LevelGates.progress(.franchise, e.state).fraction) { EmptyView() }
        }
    }

    private func launch(_ co: Company) {
        let result: Franchising.LaunchResult? = store.act({ $0.startFranchise(companyID: co.id) }) ?? nil
        if result == .ok {
            withAnimation(MBMotion.enter) { store.show("Franchise launched.", tone: "good") }
        } else {
            MBHaptics.play(.refuse)
            store.show("The franchise could not be launched now.", tone: "warn")
        }
    }
}

private struct FranchiseNetworkCard: View {
    var summary: FranchisingSummary
    @State private var positions: [String: CGPoint] = [:]
    @State private var previousIDs: Set<String> = []
    @State private var fresh: Set<String> = []
    @State private var loaded = false

    private var nodes: [MBNetworkMapSummary.Node] {
        var list: [MBNetworkMapSummary.Node] = [
            MBNetworkMapSummary.Node(id: "head", kind: .head, label: summary.name, detail: "", profit: 0, radius: 11, losing: false, settingUp: false,
                                     caution: false, companyID: summary.companyID, crest: summary.crest)
        ]
        let ranked: [FranchisingSummary.Unit] = summary.units.sorted { $0.profit > $1.profit }
        let n: Int = ranked.count
        for (r, u) in ranked.enumerated() {
            let radius: CGFloat = 18 - 12 * CGFloat(r) / CGFloat(max(1, n - 1))
            list.append(MBNetworkMapSummary.Node(id: "unit:\(u.id)", kind: .unit, label: u.name, detail: u.city, profit: u.profit, radius: radius,
                                                 losing: u.profit < 0, settingUp: false, caution: false, companyID: nil, crest: nil))
        }
        return list
    }

    private var links: [MBNetworkMapSummary.Link] {
        summary.units.map { (u: FranchisingSummary.Unit) -> MBNetworkMapSummary.Link in
            MBNetworkMapSummary.Link(id: "royalty:\(u.id)", from: "unit:\(u.id)", to: "head", flow: .toHead, held: false)
        }
    }

    private var ids: [String] { nodes.map { $0.id }.sorted() }

    var body: some View {
        let list = nodes
        let map = MBNetworkMapSummary(nodes: list, links: links, positions: positions,
                                      spoken: "Franchise map, \(summary.units.count) \(summary.units.count == 1 ? "unit" : "units")")
        Group {
            if positions.isEmpty {
                MBSkeletonCard(kind: .wide)
            } else {
                MBNetworkMap(summary: map, fresh: fresh, ripple: 0, onNode: { _ in })
            }
        }
        .animation(MBMotion.fade, value: ids)
        .task(id: ids) { await layout(list) }
    }

    private func layout(_ list: [MBNetworkMapSummary.Node]) async {
        let edges = links
        let seed: Int = summary.companyID
        let solved: [String: CGPoint] = await Task.detached(priority: .userInitiated) {
            MBNetworkLayout.solve(nodes: list, links: edges, seed: seed)
        }.value
        let now: Set<String> = Set(list.map { $0.id })
        let added: Set<String> = loaded ? now.subtracting(previousIDs) : []
        positions = solved
        previousIDs = now
        loaded = true
        fresh = added
        if !added.isEmpty {
            try? await Task.sleep(for: .seconds(1.2))
            fresh = []
        }
    }
}

struct FranchisingBody: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var deals: PlayerDealsStore
    @State private var pending: PendingAction?

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID),
           let s = store.memo("summary.franchising.\(companyID)", { (g: GameEngine) -> FranchisingSummary? in FranchisingSummary.make(g, companyID: companyID) }) ?? nil {
            let cur: Currency = e.currency(for: co)
            LazyVStack(spacing: MB.Space.gutter) {
                FranchiseNetworkCard(summary: s)
                hero(s, e, co, cur)
                settings(s)
                applicants(s)
                units(s, cur)
                masters(s)
            }
            .animation(MBMotion.exit, value: s.units.map { $0.id })
            .mbConfirm($pending)
        }
    }

    private func hero(_ s: FranchisingSummary, _ e: GameEngine, _ co: Company, _ cur: Currency) -> some View {
        let setupWords: [String] = ["Franchisee pays", "Half covered", "Fully covered"]
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("\(s.units.count) \(s.units.count == 1 ? "franchisee" : "franchisees")").mbText(.cardTitle, color: MB.ink)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                MBRollingFigure(value: s.income, currency: cur, role: .cardFigure, feedback: false)
                Text("income last week").mbText(.caption, color: MB.inkSoft)
            }
            HStack(alignment: .top, spacing: MB.Space.m) {
                FranchiseHalfTile(label: "Royalty", value: NumberStyle.home.percent(s.royalty, decimals: 0))
                FranchiseHalfTile(label: "Entry fee", value: cur.short(s.fee))
                FranchiseHalfTile(label: "Set-up", value: setupWords[min(2, max(0, s.help))])
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func settings(_ s: FranchisingSummary) -> some View {
        let royalties: [Double] = [0.04, 0.06, 0.08, 0.10]
        let royalty: Double = royalties.min(by: { abs($0 - s.royalty) < abs($1 - s.royalty) }) ?? 0.06
        let openBinding = Binding<Bool>(get: { s.open }, set: { (v: Bool) in setOpen(v) })
        let royaltyBinding = Binding<Double>(get: { royalty }, set: { (v: Double) in setTerms(royalty: v, help: s.help) })
        let helpBinding = Binding<Int>(get: { s.help }, set: { (v: Int) in setTerms(royalty: royalty, help: v) })
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Settings").mbText(.cardTitle, color: MB.ink)
            HStack {
                Text("Take applications").mbText(.name, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                MBSwitch(isOn: openBinding, label: "Take applications")
                    .accessibilityIdentifier("franchise-applications-toggle")
            }
            Text(s.open ? "Open: other players can find this brand under Group, Add, Apply to franchises, and apply." : "Closed: players cannot apply. Applicants already waiting and your units stay.")
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Text("Royalty of sales").mbText(.caption, color: MB.inkSoft)
            MBSegmented(selection: royaltyBinding, items: royalties, title: { (r: Double) -> String in "\(Int((r * 100).rounded()))%" }, style: .range, label: "Royalty of sales")
            Text("Help with the set-up").mbText(.caption, color: MB.inkSoft)
            MBSegmented(selection: helpBinding, items: [0, 1], title: { (h: Int) -> String in h == 0 ? "They pay" : "You cover half" }, style: .range, label: "Help with the set-up")
            Text("These are where every talk starts. You still agree the terms with each applicant.")
                .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func setOpen(_ open: Bool) {
        let ok: Bool? = store.act { $0.setFranchiseApplications(companyID: companyID, open: open) }
        store.settle(ok == true ? .applied : .refused("This could not be changed now."), open ? "Applications are open." : "Applications are closed.", tone: "good")
        deals.sync(store)
    }

    private func setTerms(royalty: Double, help: Int) {
        let ok: Bool? = store.act { $0.setFranchiseTerms(companyID: companyID, royalty: royalty, support: help) }
        store.settle(ok == true ? .applied : .refused("This could not be changed now."), "Starting terms saved.", tone: "good")
        deals.sync(store)
    }

    private func applicants(_ s: FranchisingSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Applicants").mbText(.cardTitle, color: MB.ink)
                Spacer()
                Text("\(s.applicants.count) waiting").mbText(.caption, color: MB.inkSoft)
            }
            if s.applicants.isEmpty {
                Text("No applicants right now. Brand strength attracts more.").mbText(.caption, color: MB.inkSoft).padding(.top, MB.Space.s)
            }
            ForEach(s.applicants) { (a: FranchisingSummary.Person) in
                NavigationLink { FranchiseTalkView(companyID: companyID, applicantID: a.id) } label: {
                    MBRow(title: a.name, subtitle: a.subtitle, chevron: true, leading: {
                        MBPortrait(face: nil, name: a.name, mood: nil, size: .s, label: a.name)
                    }, trailing: {
                        MBRingGauge(value: a.coverage, label: "Own money", tone: a.coverage >= 1 ? .gain : .caution, size: .s28)
                    })
                }
                .buttonStyle(MBPressStyle())
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    @ViewBuilder private func units(_ s: FranchisingSummary, _ cur: Currency) -> some View {
        if s.units.isEmpty {
            Text("No unit has opened yet. Each applicant who signs opens a unit under your name.")
                .mbText(.caption, color: MB.inkSoft)
                .padding(MB.Space.l)
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
        } else {
            ForEach(s.cities) { (g: FranchisingSummary.City) in
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    HStack {
                        Text(g.id).mbText(.cardTitle, color: MB.ink)
                        Spacer()
                        Text(g.caption).mbText(.caption, color: MB.inkSoft)
                    }
                    LazyVStack(spacing: MB.Space.s) {
                        ForEach(g.units) { (u: FranchisingSummary.Unit) in
                            unitRow(u, cur).transition(.mbCard)
                        }
                    }
                }
            }
        }
    }

    private func unitRow(_ u: FranchisingSummary.Unit, _ cur: Currency) -> some View {
        let owes: Bool = u.owed > 0.5
        let line: String = (owes ? "Owes you \(u.owedText) · " : "") + "contract until \(GameCalendar.dateString(week: u.end, dayOffset: 0))"
        return HStack(spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(u.name).mbText(.name, color: MB.ink).lineLimit(2)
                Text(line).mbText(.caption, color: owes ? MB.loss : MB.inkSoft).lineLimit(2)
            }
            Spacer(minLength: MB.Space.s)
            VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                if u.revenue > 0.5 {
                    HStack(spacing: MB.Space.xs) {
                        MBMoney(amount: u.revenue, currency: cur, role: .rowFigure)
                        Text("a week").mbText(.caption, color: MB.inkSoft)
                    }
                } else {
                    Text("No sales yet").mbText(.caption, color: MB.inkSoft)
                }
                MBMoney(amount: u.profit, currency: cur, role: .smallFigure, kind: .change)
            }
            MBRoundButton(icon: .close, label: "End contract") { askToEnd(u, cur) }
        }
        .padding(MB.Space.m)
        .mbCard(lift: .flat)
    }

    private func askToEnd(_ u: FranchisingSummary.Unit, _ cur: Currency) {
        let message: String = "The unit loses your brand and stops paying royalties. A lawyer costs \(cur.short(cur.scaledPrice(15000))) and may recover part of any arrears."
        pending = PendingAction(title: "End this contract?", message: message, button: "End contract", destructive: true) {
            if store.act({ $0.terminateFranchiseUnit(companyID: companyID, unitID: u.id) }) == true {
                MBHaptics.play(.dealLost)
                MBSound.play(.dealLost)
                withAnimation(MBMotion.exit) { store.show("The contract is ended. The unit loses your brand.", tone: "n") }
            } else {
                MBHaptics.play(.refuse)
                store.show("The contract could not be ended.", tone: "warn")
            }
        }
    }

    @ViewBuilder private func masters(_ s: FranchisingSummary) -> some View {
        if !s.masters.isEmpty || s.canSellMaster {
            VStack(alignment: .leading, spacing: 0) {
                Text("Master franchise").mbText(.cardTitle, color: MB.ink)
                ForEach(s.masters) { (m: FranchisingSummary.Master) in
                    MBRow(title: m.title, subtitle: m.subtitle, leading: {
                        MBIconView(.globe, size: MB.Icon.m, color: MB.brass)
                    }, trailing: {
                        if let w = m.waitingWeeks { MBStatusPill(text: "Registering · \(w) wk", state: .tight) }
                    })
                }
                if s.canSellMaster {
                    Button("Sell master rights") { sellMaster() }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .padding(.top, MB.Space.m)
                }
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    private func sellMaster() {
        guard let list = GroupEntities.cached(store), let entity = GroupEntities.find(list, companyID: companyID) else { return }
        MBHaptics.play(.tick)
        store.push(.entity(entity.id, .owners))
    }
}

struct FranchiseTalkSummary: ScreenSummary {
    var companyID: Int
    var applicantID: Int
    var name: String
    var cityName: String
    var isPlayer: Bool
    var profileCode: String
    var opening: String
    var feeBase: Double
    var currencyCode: String
    var patienceTotal: Int
    var patience: Int
    var terms: Franchising.TalkTerms

    static func make(_ e: GameEngine, companyID: Int, applicantID: Int) -> FranchiseTalkSummary? {
        guard let co = e.state.company(companyID), let a = e.franchiseApplicants(companyID: companyID).first(where: { $0.id == applicantID }) else { return nil }
        let cur: Currency = e.currency(for: co)
        let standard: Franchising.TalkTerms = e.standardTalkTerms(companyID: companyID)
        let setup: Double = e.talkSums(companyID: companyID, applicantID: applicantID, terms: standard)?.setup ?? 0
        let city: String = e.data.countries.city(a.cityID, preferring: co.countryCode)?.city.name ?? ""
        let trade: String = e.tradeName(co).lowercased()
        let history: String = a.experience > 0 ? "I have \(a.experience) \(a.experience == 1 ? "year" : "years") in \(trade)" : "I am new to \(trade), but I learn fast"
        let opening: String = "Hello. \(history) and would like to open a \(co.name) in \(city). I have \(cur.short(a.capital)) of my own; the setup is about \(cur.short(setup))."
        return FranchiseTalkSummary(companyID: companyID, applicantID: applicantID, name: a.name, cityName: city, isPlayer: a.isPlayer, profileCode: a.profileCode,
                                    opening: opening, feeBase: co.value("fr")["fee"].double, currencyCode: cur.country.currencyCode,
                                    patienceTotal: Franchising.patienceDots(for: a.personality), patience: a.patience, terms: standard)
    }
}

private enum FranchiseTalkTerm: String, CaseIterable {
    case fee, royalty, help, share, years

    static let helps: [String] = ["none", "l25", "l50", "c50"]

    var name: String {
        switch self {
        case .fee: return "Entry fee"
        case .royalty: return "Royalty"
        case .help: return "Help"
        case .share: return "Profit share"
        case .years: return "Length"
        }
    }

    var values: [Double] {
        switch self {
        case .fee: return [1.0, 0.5, 0.0]
        case .royalty: return [0.04, 0.05, 0.06, 0.07, 0.08, 0.10]
        case .help: return [0, 1, 2, 3]
        case .share: return [0.25, 0.45, 0.6]
        case .years: return [5, 10]
        }
    }

    func value(_ t: Franchising.TalkTerms) -> Double {
        switch self {
        case .fee: return t.feeFactor
        case .royalty: return t.royalty
        case .help: return Double(Self.helps.firstIndex(of: t.help) ?? 0)
        case .share: return t.profitShare
        case .years: return Double(t.years)
        }
    }

    func apply(_ t: inout Franchising.TalkTerms, _ v: Double) {
        switch self {
        case .fee: t.feeFactor = v
        case .royalty: t.royalty = v
        case .help: t.help = Self.helps[min(Self.helps.count - 1, max(0, Int(v)))]
        case .share: t.profitShare = v
        case .years: t.years = Int(v)
        }
    }

    func label(_ v: Double) -> String {
        switch self {
        case .fee: return v >= 1 ? "Full" : v > 0 ? "Half" : "Waived"
        case .royalty, .share: return "\(Int((v * 100).rounded()))%"
        case .help: return ["None", "Lend 25%", "Lend 50%", "Cover half"][min(3, max(0, Int(v)))]
        case .years: return "\(Int(v)) years"
        }
    }

    func index(_ t: Franchising.TalkTerms) -> Int {
        let current: Double = value(t)
        return values.firstIndex(where: { abs($0 - current) < 0.0001 }) ?? 0
    }
}

@MainActor
private final class FranchiseTalkSession {
    let summary: FranchiseTalkSummary
    var terms: Franchising.TalkTerms
    var patience: Int
    var outcome: (text: String, tone: String)?
    private var counter = 0

    init(_ s: FranchiseTalkSummary) {
        summary = s
        terms = s.terms
        patience = s.patience
    }

    var party: MBTalkParty { MBTalkParty(name: summary.name, role: "Applicant") }

    private func nextID() -> String {
        counter += 1
        return "franchise.\(summary.companyID).\(summary.applicantID).\(counter)"
    }

    private func offer(_ decision: MBChatOffer.Decision?) -> MBChatMessage {
        let t = terms
        var details: [MBChatOffer.Detail] = [
            MBChatOffer.Detail(label: "Royalty", value: FranchiseTalkTerm.royalty.label(t.royalty)),
            MBChatOffer.Detail(label: "Help", value: FranchiseTalkTerm.help.label(FranchiseTalkTerm.help.value(t))),
        ]
        if t.help == "c50" { details.append(MBChatOffer.Detail(label: "Profit share", value: FranchiseTalkTerm.share.label(t.profitShare))) }
        details.append(MBChatOffer.Detail(label: "Length", value: FranchiseTalkTerm.years.label(Double(t.years))))
        let offer = MBChatOffer(kindLine: "Your terms", amount: summary.feeBase * t.feeFactor, details: details,
                                termTotal: summary.patienceTotal, termDone: max(0, patience), decision: decision)
        return MBChatMessage(id: nextID(), kind: .offer, sender: nil, offer: offer)
    }

    private func figures(_ e: GameEngine) -> MBChatMessage? {
        guard let s = e.talkSums(companyID: summary.companyID, applicantID: summary.applicantID, terms: terms) else { return nil }
        let code: String = summary.currencyCode
        let list: [MBChatFigure] = [
            MBChatFigure(label: "They need", value: max(0, s.need), currency: code, tone: .neutral),
            MBChatFigure(label: "Their profit", value: s.theirs, currency: code, tone: s.theirs < 0 ? .loss : .neutral),
            MBChatFigure(label: "Yours", value: s.yours, currency: code, tone: .gain),
        ]
        return MBChatMessage(id: nextID(), kind: .figures, sender: party, figures: list)
    }

    private func line(_ text: String) -> MBChatMessage {
        MBChatMessage(id: nextID(), kind: .theirs, sender: party, text: text)
    }

    private func system(_ text: String) -> MBChatMessage {
        MBChatMessage(id: nextID(), kind: .system, text: text)
    }

    func menu() -> [MBChatOption] {
        var list: [MBChatOption] = []
        for term in FranchiseTalkTerm.allCases where term != .share || terms.help == "c50" {
            list.append(MBChatOption(id: "term.\(term.rawValue)", title: term.name, consequence: term.label(term.value(terms)), role: .neutral))
        }
        list.append(MBChatOption(id: "send", title: "Send offer", role: .positive))
        return list
    }

    private func steps(_ term: FranchiseTalkTerm) -> [MBChatOption] {
        let i: Int = term.index(terms)
        let values: [Double] = term.values
        var list: [MBChatOption] = []
        let lower: Bool = i > 0
        let higher: Bool = i < values.count - 1
        list.append(MBChatOption(id: "set.\(term.rawValue).\(i - 1)", title: lower ? "\(term.name) \(term.label(values[i - 1]))" : "Lowest \(term.name.lowercased()) reached",
                                 consequence: lower ? "Lower" : "", role: .neutral, blockedReason: lower ? nil : "That is the lowest step."))
        list.append(MBChatOption(id: "set.\(term.rawValue).\(i + 1)", title: higher ? "\(term.name) \(term.label(values[i + 1]))" : "Highest \(term.name.lowercased()) reached",
                                 consequence: higher ? "Higher" : "", role: .neutral, blockedReason: higher ? nil : "That is the highest step."))
        list.append(MBChatOption(id: "keep", title: "Keep \(term.label(values[i]))", role: .neutral))
        return list
    }

    func start(_ e: GameEngine) -> MBTalk {
        var talk: MBTalk = MBTalkRouter.franchiseTalk(summary)
        talk.messages.append(offer(nil))
        if let f = figures(e) { talk.messages.append(f) }
        talk.options = menu()
        return talk
    }

    func answer(_ o: MBChatOption, store: GameStore) -> MBTalkStep? {
        guard let e = store.engine else { return nil }
        if o.id == "keep" { return MBTalkStep(messages: [], options: menu(), status: .needsAnswer) }
        if o.id.hasPrefix("term."), let term = FranchiseTalkTerm(rawValue: String(o.id.dropFirst(5))) {
            return MBTalkStep(messages: [], options: steps(term), status: .needsAnswer)
        }
        if o.id.hasPrefix("set.") {
            let parts: [Substring] = o.id.split(separator: ".")
            guard parts.count == 3, let term = FranchiseTalkTerm(rawValue: String(parts[1])), let index = Int(parts[2]), term.values.indices.contains(index) else { return nil }
            term.apply(&terms, term.values[index])
            let reply: [MBChatMessage] = figures(e).map { [$0] } ?? []
            return MBTalkStep(messages: reply, options: steps(term), status: .needsAnswer)
        }
        if o.id == "send" { return send(store) }
        return nil
    }

    private func send(_ store: GameStore) -> MBTalkStep? {
        let s = summary
        guard let r = store.act({ $0.offerToApplicant(companyID: s.companyID, applicantID: s.applicantID, terms: terms) }) ?? nil else { return nil }
        if s.isPlayer, r.signed || r.walkedAway {
            PlayerDealsStore.shared.service.answer(applicant: s.profileCode, companyID: s.companyID, accepted: r.signed)
        }
        var messages: [MBChatMessage] = [line(r.answer.text)]
        if let n = r.note { messages.append(system(n)) }
        if r.signed {
            messages.append(offer(.signed))
            outcome = ("\(s.name) signs. A unit opens under your name.", "good")
            return MBTalkStep(messages: messages, options: [], status: .resolved)
        }
        patience -= 1
        if let hint = r.answer.hint { terms.help = hint }
        if r.walkedAway {
            messages.append(system("\(s.name) walked away."))
            outcome = ("\(s.name) walked away.", "bad")
            MBHaptics.play(.dealLost)
            MBSound.play(.dealLost)
            return MBTalkStep(messages: messages, options: [], status: .closed)
        }
        messages.append(offer(.countered))
        if let e = store.engine, let f = figures(e) { messages.append(f) }
        return MBTalkStep(messages: messages, options: menu(), status: .needsAnswer)
    }
}

extension MBTalkRouter {
    static func franchiseTalk(_ s: FranchiseTalkSummary) -> MBTalk {
        let party = MBTalkParty(name: s.name, role: "Applicant")
        let opening = MBChatMessage(id: "franchise.\(s.companyID).\(s.applicantID).0", kind: .theirs, sender: party, text: s.opening)
        return MBTalk(id: "franchise.\(s.companyID).\(s.applicantID)", kind: .franchise, party: party, title: "Franchise talk",
                      status: .needsAnswer, messages: [opening])
    }
}

struct FranchiseTalkView: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    var applicantID: Int
    @State private var session: FranchiseTalkSession?
    @State private var talk: MBTalk?
    @State private var loaded = false

    var body: some View {
        Group {
            if let session, let talk {
                MBChatScreen(talk: talk, onAnswer: { (o: MBChatOption) -> MBTalkStep? in session.answer(o, store: store) }, onSend: nil, onBack: { leave(session) })
            } else if loaded {
                MBEmptyState.nothingYet(title: "This applicant has moved on.")
                    .mbScreen(title: "Franchise talk", showsBack: true)
            } else {
                Color.clear
            }
        }
        .onAppear { load() }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let e = store.engine,
              let s = store.memo("summary.franchiseTalk.\(companyID).\(applicantID)", { (g: GameEngine) -> FranchiseTalkSummary? in
                  FranchiseTalkSummary.make(g, companyID: companyID, applicantID: applicantID)
              }) ?? nil else { return }
        let made = FranchiseTalkSession(s)
        session = made
        talk = made.start(e)
    }

    private func leave(_ session: FranchiseTalkSession) {
        dismiss()
        if let o = session.outcome { store.show(o.text, tone: o.tone) }
    }
}
