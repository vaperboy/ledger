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
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                CompanyCrest(art: EmpireArt.trade(brand?.tradeID ?? company.type), size: .s44, label: f["brandName"].string)
                Text(f["brandName"].string).mbText(.cardTitle, color: MB.ink).lineLimit(2)
                Spacer(minLength: MB.Space.s)
            }
            if below { MBStatusPill(text: "Below standard", state: .bad) }
            VStack(spacing: 0) {
                MBRow(title: "Royalty", subtitle: nil) { Text(Figures.percent(f["roy"].double, decimals: 1) + " of revenue").mbText(.rowFigure, color: MB.ink) }
                MBRow(title: "Marketing fund", subtitle: nil) { Text(Figures.percent(f["mkt"].double, decimals: 0) + " of revenue").mbText(.rowFigure, color: MB.ink) }
                MBRow(title: "Brand", subtitle: "Your quality keeps it strong or drags it down.") { Text(FranchiseBrands.brandWord(f["brand"].double)).mbText(.rowFigure, color: MB.ink) }
                MBRow(title: "Quality", subtitle: below ? "Below the standard: the franchisor warns, then ends the contract." : nil) {
                    Text(Words.level(company.quality, scale: .quality) + " (asks " + Words.level(minQ, scale: .quality).lowercased() + ")").mbText(.rowFigure, color: below ? MB.loss : MB.ink)
                }
                if !f["end"].isNull {
                    MBRow(title: "Contract ends", subtitle: nil) { Text(GameCalendar.dateString(week: f["end"].int, dayOffset: 0)).mbText(.rowFigure, color: MB.ink) }
                }
                if f["owed"].double > 0.5 {
                    MBRow(title: "Royalties owed", subtitle: "Paid first from your account; unpaid parts pile up.") { Text(cur.compact(f["owed"].double)).mbText(.rowFigure, color: MB.loss) }
                }
            }
            Text("Leaving costs \(cur.compact(buyout)), including any royalties you owe. You lose much of the brand awareness.").mbText(.caption, color: MB.inkSoft)
            MBConfirmButton(title: "Leave", doneTitle: "Left", tone: .danger) { leave() }
        }
        .mbCard()
    }

    private func leave() {
        if store.act({ $0.leaveFranchise(companyID: company.id) }) == true {
            store.show("\(company.name) is now independent.", tone: "n")
        } else {
            MBHaptics.play(.refuse)
            store.show("The franchise could not be left now. You may not have the cash for the buyout.", tone: "warn")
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
        var quality: Double
        var income: Double

        var qualityLine: String {
            let score: String = NumberStyle.home.number(quality / 20, decimals: 1)
            return "Quality \(score) of 5" + (hurtsName ? ", hurts the name" : "")
        }

        var hurtsName: Bool { quality < 55 }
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
        var cityName: String
        var face: String?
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
    var joinFee: Double
    var income: Double
    var pictures: [MBArtKey]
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
                        owed: u["owed"].double, end: u["end"].int, owedText: cur.compact(u["owed"].double), quality: u["q"].double,
                        income: e.franchiseUnitIncome(companyID: companyID, unitID: u["id"].int))
        }
        let grouped: [String: [Unit]] = Dictionary(grouping: units, by: { $0.city })
        let cities: [City] = grouped.map { (k: String, v: [Unit]) -> City in
            let sorted: [Unit] = v.sorted { $0.revenue > $1.revenue }
            let total: Double = sorted.reduce(0) { $0 + $1.revenue }
            return City(id: k, units: sorted, revenue: total, caption: "\(sorted.count) \(sorted.count == 1 ? "unit" : "units")" + (total > 0.5 ? " · \(cur.compact(total)) a week" : ""))
        }.sorted { $0.revenue > $1.revenue }
        let standard: Franchising.TalkTerms = e.standardTalkTerms(companyID: companyID)
        let people: [Person] = e.franchiseApplicants(companyID: companyID).map { (a: Franchising.Applicant) -> Person in
            var coverage: Double = 1
            if let s = e.talkSums(companyID: companyID, applicantID: a.id, terms: standard), s.need > 0 { coverage = min(1, a.capital / s.need) }
            let city: String = e.data.countries.city(a.cityID, preferring: co.countryCode)?.city.name ?? ""
            let who: String = a.isPlayer ? "Player \(a.profileCode) · " : ""
            return Person(id: a.id, name: a.name, subtitle: who + (city.isEmpty ? "" : city + " · ") + "Has \(cur.compact(a.capital)) of own money", coverage: coverage,
                          cityName: city, face: e.franchiseApplicantFace(companyID: companyID, applicantID: a.id))
        }
        let rawMasters = f["masters"].array
        let masters: [Master] = rawMasters.map { (m: JSONValue) -> Master in
            let c = e.data.countries[m["c"].string]
            let waiting: Bool = e.state.week < m["ready"].int
            return Master(id: m["c"].string, title: "\(c?.flag ?? "") \(c?.name ?? m["c"].string)",
                          subtitle: waiting ? "Registering" : "\(m["n"].int) units" + (m["rev"].double > 0.5 ? " · \(cur.compact(m["rev"].double)) a week" : ""),
                          waitingWeeks: waiting ? m["ready"].int - e.state.week : nil)
        }
        let free = e.masterFranchiseCountries(companyID: companyID).filter { (c: Country) -> Bool in !rawMasters.contains { $0["c"].string == c.code } }
        let premises = e.state.premises(of: co)
        let trade = e.tradeInfo(companyID: companyID)
        let kind: String? = premises.kind ?? trade?.premisesKind
        let squareMetres: Double = premises.squareMetres > 0 ? premises.squareMetres : (trade?.premisesM2 ?? 0)
        let shown: [Int] = units.isEmpty ? [companyID] : units.prefix(4).map { (u: Unit) -> Int in u.id }
        let pictures: [MBArtKey] = shown.map { (id: Int) -> MBArtKey in TradeArt.hero(tradeID: co.type, premisesKind: kind, squareMetres: squareMetres, companyID: id) }
        return FranchisingSummary(companyID: companyID, name: co.name, crest: EmpireArt.company(companyID, in: e), open: e.franchiseApplicationsOpen(companyID: companyID),
                                  royalty: f["roy"].double, help: min(1, f["supp"].int), fee: f["fee"].double,
                                  joinFee: e.franchiseJoinFee(companyID: companyID, feeFactor: 1), income: f["income"].double, pictures: pictures,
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
                MBConfirmButton(title: "Franchise", doneTitle: "Franchised", tone: .gold, identifier: "franchise-launch") { launch(co) }
            }
            .mbCard()
        } else {
            MBLockedCard(title: LevelGates.title(.franchise), requirement: LevelGates.explained(.franchise),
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

private struct FranchiseFact: Identifiable {
    var value: String
    var caption: String
    var id: String { caption }
}

private struct FranchiseFacts: View {
    var facts: [FranchiseFact]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: MB.Space.m) { cells }
            VStack(alignment: .leading, spacing: MB.Space.m) { cells }
        }
    }

    private var cells: some View {
        ForEach(facts) { (f: FranchiseFact) in
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(f.value).mbText(.cardFigure, color: MB.ink).lineLimit(1)
                Text(f.caption).mbText(.caption, color: MB.inkSoft).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}

struct FranchisingBody: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbCompanyBackdrop) private var ground
    var companyID: Int
    var deals: PlayerDealsStore
    @State private var pending: PendingAction?
    @State private var openUnit: Int?
    @State private var showsMap = false

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID),
           let s = store.memo("summary.franchising.\(companyID)", { (g: GameEngine) -> FranchisingSummary? in FranchisingSummary.make(g, companyID: companyID) }) ?? nil {
            let cur: Currency = e.currency(for: co)
            LazyVStack(alignment: .leading, spacing: MB.Space.l) {
                pictures(s)
                headline(s, cur)
                units(s, cur)
                applicants(s)
                terms(s)
                masters(s)
                map(s)
            }
            .animation(MBMotion.exit, value: s.units.map { $0.id })
            .mbConfirm($pending)
        }
    }

    private func pictures(_ s: FranchisingSummary) -> some View {
        CompanyPageArt(height: 170) {
            HStack(spacing: MB.Space.xs) {
                ForEach(s.pictures.indices, id: \.self) { (i: Int) in
                    MBArt(s.pictures[i], contentMode: .fit)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, MB.Space.page)
        }
    }

    private func headline(_ s: FranchisingSummary, _ cur: Currency) -> some View {
        let n: Int = s.units.count
        let title: String = n == 0 ? "No place carries your name yet" : n == 1 ? "1 place carries your name" : "\(n) places carry your name"
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(title).mbText(.pageTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text("Others open them. You earn a share of every sale.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if !s.open { Text("Applications are closed to players.").mbText(.caption, color: MB.inkSoft) }
            }
            FranchiseFacts(facts: [
                FranchiseFact(value: cur.compact(s.income), caption: "earned last week"),
                FranchiseFact(value: Figures.percent(s.royalty, decimals: 0), caption: "of their sales"),
                FranchiseFact(value: cur.compact(s.joinFee), caption: "to join"),
            ])
        }
    }

    @ViewBuilder private func units(_ s: FranchisingSummary, _ cur: Currency) -> some View {
        if !s.cities.isEmpty {
            LazyVStack(spacing: 0) {
                ForEach(s.cities) { (g: FranchisingSummary.City) in
                    if s.cities.count > 1 {
                        Text("\(g.id) \u{00B7} \(g.caption)")
                            .mbText(.caption, color: MB.inkSoft)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, MB.Space.m)
                            .padding(.bottom, MB.Space.xs)
                            .accessibilityAddTraits(.isHeader)
                    }
                    ForEach(g.units) { (u: FranchisingSummary.Unit) in
                        MBHairline()
                        unitRow(u, s, cur).transition(.mbCard)
                    }
                }
            }
        }
    }

    private func unitRow(_ u: FranchisingSummary.Unit, _ s: FranchisingSummary, _ cur: Currency) -> some View {
        let shown: Bool = openUnit == u.id
        let picture: MBArtKey = s.pictures.isEmpty ? s.crest : s.pictures[abs(u.id) % s.pictures.count]
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Button {
                MBHaptics.play(.tick)
                withAnimation(MBMotion.enter) { openUnit = shown ? nil : u.id }
            } label: {
                HStack(spacing: MB.Space.m) {
                    MBArt(picture)
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.well))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("\(u.city), run by \(u.name)").mbText(.name, color: MB.ink).lineLimit(2)
                        Text(u.qualityLine).mbText(.caption, color: u.hurtsName ? MB.loss : MB.inkSoft).lineLimit(2)
                        if u.owed > 0.5 { Text("Owes you \(u.owedText)").mbText(.caption, color: MB.loss) }
                    }
                    Spacer(minLength: MB.Space.s)
                    MBMoney(amount: u.income, currency: cur, role: .rowFigure, kind: .change)
                }
                .frame(minHeight: MB.Space.touch)
                .padding(.vertical, MB.Space.s)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("franchise-unit-\(u.id)")
            if shown { unitDetail(u, cur) }
        }
    }

    private func unitDetail(_ u: FranchisingSummary.Unit, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBRow(title: "Sales a week", subtitle: nil) {
                Text(u.revenue > 0.5 ? cur.compact(u.revenue) : "No sales yet").mbText(.rowFigure, color: MB.ink)
            }
            MBRow(title: "Their profit a week", subtitle: nil) { MBMoney(amount: u.profit, currency: cur, role: .rowFigure, kind: .change) }
            MBRow(title: "Contract until", subtitle: nil) { Text(GameCalendar.dateString(week: u.end, dayOffset: 0)).mbText(.rowFigure, color: MB.ink) }
            Button("End contract") { askToEnd(u, cur) }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .accessibilityIdentifier("franchise-end-\(u.id)")
        }
        .padding(.bottom, MB.Space.s)
    }

    private func askToEnd(_ u: FranchisingSummary.Unit, _ cur: Currency) {
        let message: String = "The unit loses your brand and stops paying royalties. A lawyer costs \(cur.compact(cur.scaledPrice(15000))) and may recover part of any arrears."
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

    private func talk(_ applicantID: Int) -> some View {
        FranchiseTalkView(companyID: companyID, applicantID: applicantID)
            .environment(\.mbCompanyBackdrop, ground)
    }

    @ViewBuilder private func applicants(_ s: FranchisingSummary) -> some View {
        if let first = s.applicants.first {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(spacing: MB.Space.m) {
                    Text(first.cityName.isEmpty ? "\(first.name) wants to open one" : "\(first.name) wants to open one in \(first.cityName)")
                        .mbText(.name, color: MB.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MB.Space.s)
                    NavigationLink { talk(first.id) } label: { Text("Meet") }
                        .buttonStyle(MBPrimaryButtonStyle(size: .compact))
                        .mbFixedUnlessLarge()
                        .accessibilityIdentifier("franchise-meet")
                }
                .mbCard()
                ForEach(s.applicants.dropFirst()) { (a: FranchisingSummary.Person) in
                    NavigationLink { talk(a.id) } label: {
                        MBRow(title: a.name, subtitle: a.subtitle, chevron: true, leading: {
                            MBPortrait(face: a.face.map { MBArtKey.face($0) }, name: a.name, mood: nil, size: .s, label: a.name, ring: .none)
                        }, trailing: {
                            MBRingGauge(value: a.coverage, label: "Own money", tone: a.coverage >= 1 ? .gain : .caution, size: .s28)
                        })
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("franchise-applicant-\(a.id)")
                }
            }
        } else {
            Text("No applicants right now. Brand strength attracts more.").mbText(.caption, color: MB.inkSoft)
        }
    }

    private func terms(_ s: FranchisingSummary) -> some View {
        NavigationLink {
            FranchiseTermsPage(companyID: companyID, deals: deals)
                .environment(\.mbCompanyBackdrop, ground)
        } label: {
            Text("Change the terms").frame(maxWidth: .infinity)
        }
        .buttonStyle(MBPrimaryButtonStyle(size: .large))
        .accessibilityIdentifier("franchise-terms")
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
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
    }

    @ViewBuilder private func map(_ s: FranchisingSummary) -> some View {
        if !s.units.isEmpty {
            Button(showsMap ? "Hide the map" : "Map of your places") { withAnimation(MBMotion.enter) { showsMap.toggle() } }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("franchise-map")
            if showsMap { FranchiseNetworkCard(summary: s) }
        }
    }

    private func sellMaster() {
        guard let list = GroupEntities.cached(store), let entity = GroupEntities.find(list, companyID: companyID) else { return }
        MBHaptics.play(.tick)
        store.push(.entityOwners(entity.id), here: true)
    }
}

struct FranchiseTermsPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var deals: PlayerDealsStore

    var body: some View {
        MBScroll {
            if let s = store.memo("summary.franchising.\(companyID)", { (g: GameEngine) -> FranchisingSummary? in FranchisingSummary.make(g, companyID: companyID) }) ?? nil {
                settings(s)
            }
        }
        .mbScreen(title: "The terms", subtitle: store.engine?.state.company(companyID)?.name ?? "", showsBack: true)
    }

    private func settings(_ s: FranchisingSummary) -> some View {
        let royalties: [Double] = [0.04, 0.06, 0.08, 0.10]
        let royalty: Double = royalties.min(by: { abs($0 - s.royalty) < abs($1 - s.royalty) }) ?? 0.06
        let openBinding = Binding<Bool>(get: { s.open }, set: { (v: Bool) in setOpen(v) })
        let royaltyBinding = Binding<Double>(get: { royalty }, set: { (v: Double) in setTerms(royalty: v, help: s.help) })
        let helpBinding = Binding<Int>(get: { s.help }, set: { (v: Int) in setTerms(royalty: royalty, help: v) })
        let setupWords: [String] = ["Franchisee pays", "Half covered", "Fully covered"]
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            FranchiseFacts(facts: [
                FranchiseFact(value: Figures.percent(s.royalty, decimals: 0), caption: "royalty"),
                FranchiseFact(value: store.engine.flatMap { (e: GameEngine) -> String? in e.state.company(companyID).map { e.currency(for: $0).compact(s.fee) } } ?? "", caption: "entry fee"),
                FranchiseFact(value: setupWords[min(2, max(0, s.help))], caption: "set-up"),
            ])
            MBHairline()
            HStack {
                Text("Take applications").mbText(.name, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                MBSwitch(isOn: openBinding, label: "Take applications")
                    .accessibilityIdentifier("franchise-applications-toggle")
            }
            Text(s.open ? "Open: other players can find this brand under Group, Add, Apply to franchises, and apply." : "Closed: players cannot apply. Applicants already waiting and your units stay.")
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Text("Royalty of sales").mbText(.caption, color: MB.inkSoft)
            MBSegmented(selection: royaltyBinding, items: royalties, title: { (r: Double) -> String in "\(Figures.percent(r, decimals: 0))" }, style: .range, label: "Royalty of sales")
            Text("Help with the set-up").mbText(.caption, color: MB.inkSoft)
            MBSegmented(selection: helpBinding, items: [0, 1], title: { (h: Int) -> String in h == 0 ? "They pay" : "You cover half" }, style: .range, label: "Help with the set-up")
            Text("These are where every talk starts. You still agree the terms with each applicant.")
                .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
}

struct FranchiseTalkSummary: ScreenSummary {
    var companyID: Int
    var applicantID: Int
    var companyName: String
    var name: String
    var cityName: String
    var isPlayer: Bool
    var profileCode: String
    var face: String?
    var personality: String
    var age: Int
    var experience: Int
    var capital: Double
    var currency: Currency
    var opening: String
    var patienceTotal: Int
    var patience: Int
    var terms: Franchising.TalkTerms

    var headline: String { cityName.isEmpty ? name : "\(name), \(cityName)" }
    var brings: String { [personality, age > 0 ? "Age \(age)" : ""].filter { !$0.isEmpty }.joined(separator: ". ") + "." }

    static func make(_ e: GameEngine, companyID: Int, applicantID: Int) -> FranchiseTalkSummary? {
        guard let co = e.state.company(companyID), let a = e.franchiseApplicants(companyID: companyID).first(where: { $0.id == applicantID }) else { return nil }
        let cur: Currency = e.currency(for: co)
        let standard: Franchising.TalkTerms = e.standardTalkTerms(companyID: companyID)
        let setup: Double = e.talkSums(companyID: companyID, applicantID: applicantID, terms: standard)?.setup ?? 0
        let city: String = e.data.countries.city(a.cityID, preferring: co.countryCode)?.city.name ?? ""
        let trade: String = e.tradeName(co).lowercased()
        let history: String = a.experience > 0 ? "I have \(a.experience) \(a.experience == 1 ? "year" : "years") in \(trade)" : "I am new to \(trade), but I learn fast"
        let opening: String = "Hello. \(history) and would like to open a \(co.name) in \(city). I have \(cur.compact(a.capital)) of my own; the setup is about \(cur.compact(setup))."
        return FranchiseTalkSummary(companyID: companyID, applicantID: applicantID, companyName: co.name, name: a.name, cityName: city, isPlayer: a.isPlayer,
                                    profileCode: a.profileCode, face: e.franchiseApplicantFace(companyID: companyID, applicantID: applicantID),
                                    personality: a.personalityText, age: a.age, experience: a.experience, capital: a.capital, currency: cur, opening: opening,
                                    patienceTotal: Franchising.patienceDots(for: a.personality), patience: a.patience, terms: standard)
    }
}

private enum FranchiseTalkTerm: String, CaseIterable {
    case fee, royalty, help, share, years

    static let helps: [String] = ["none", "l25", "l50", "c50"]

    var name: String {
        switch self {
        case .fee: return "Entry fee"
        case .royalty: return "Share of sales"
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
        case .royalty, .share: return "\(Figures.percent(v, decimals: 0))"
        case .help: return ["None", "Lend 25%", "Lend 50%", "Cover half"][min(3, max(0, Int(v)))]
        case .years: return "\(Int(v)) years"
        }
    }

    func index(_ t: Franchising.TalkTerms) -> Int {
        let current: Double = value(t)
        return values.firstIndex(where: { abs($0 - current) < 0.0001 }) ?? 0
    }
}

private struct FranchiseTalkState {
    var summary: FranchiseTalkSummary
    var terms: Franchising.TalkTerms
    var patience: Int
    var said: String
    var note: String? = nil
    var paid: Double? = nil
    var earlier: [String] = []
    var outcome: (text: String, tone: String)? = nil
}

struct FranchiseTalkView: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    var applicantID: Int
    @State private var state: FranchiseTalkState?
    @State private var loaded = false
    @State private var pending: PendingAction?

    var body: some View {
        MBScroll(lazy: false) {
            if let state {
                content(state)
            } else if loaded {
                MBEmptyState.nothingYet(title: "This applicant has moved on.")
            }
        }
        .mbScreen(title: "Franchise talk", subtitle: state?.summary.companyName ?? "", showsBack: true)
        .mbConfirm($pending)
        .onAppear {
            store.events.beginTask(taskID)
            load()
        }
        .onDisappear {
            store.events.endTask(taskID)
            if let o = state?.outcome { store.show(o.text, tone: o.tone) }
        }
    }

    private var taskID: String { "franchise.\(companyID).\(applicantID)" }

    @ViewBuilder private func history(_ t: FranchiseTalkState) -> some View {
        if !t.earlier.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Your offers").mbText(.caption, color: MB.inkSoft)
                ForEach(t.earlier.indices, id: \.self) { (i: Int) in
                    Text(t.earlier[i]).mbText(.caption, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    private func offerLine(_ t: FranchiseTalkState, fee: Double) -> String {
        var parts: [String] = [
            "\(FranchiseTalkTerm.royalty.label(t.terms.royalty)) of sales",
            "entry fee \(t.summary.currency.compact(fee))",
            "help \(FranchiseTalkTerm.help.label(FranchiseTalkTerm.help.value(t.terms)).lowercased())",
        ]
        if t.terms.help == "c50" { parts.append("profit share \(FranchiseTalkTerm.share.label(t.terms.profitShare))") }
        parts.append(FranchiseTalkTerm.years.label(Double(t.terms.years)))
        return parts.joined(separator: ", ")
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let s = store.memo("summary.franchiseTalk.\(companyID).\(applicantID)", { (g: GameEngine) -> FranchiseTalkSummary? in
                  FranchiseTalkSummary.make(g, companyID: companyID, applicantID: applicantID)
              }) ?? nil else { return }
        state = FranchiseTalkState(summary: s, terms: s.terms, patience: s.patience, said: s.opening)
    }

    private func content(_ t: FranchiseTalkState) -> some View {
        let s: FranchiseTalkSummary = t.summary
        let outlook: FranchiseOutlook? = store.engine?.franchiseOutlook(companyID: companyID, applicantID: applicantID, terms: t.terms)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            portrait(s)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(s.headline).mbText(.pageTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(s.brings).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            FranchiseFacts(facts: [
                FranchiseFact(value: s.currency.compact(s.capital), caption: "own money"),
                FranchiseFact(value: "\(s.experience) \(s.experience == 1 ? "year" : "years")", caption: "experience"),
                FranchiseFact(value: s.currency.compact(t.paid ?? outlook?.paysNow ?? 0), caption: "pays you now"),
            ])
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(t.said).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                if let n = t.note { Text(n).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            history(t)
            if t.outcome == nil {
                offer(t, outlook)
            } else {
                Button { dismiss() } label: { Text("Done").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("franchise-done")
            }
        }
    }

    private func portrait(_ s: FranchiseTalkSummary) -> some View {
        Group {
            if let face = s.face {
                MBArt(MBArtKey.face(face), contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .frame(height: 260)
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.75), .init(color: .clear, location: 1)],
                                         startPoint: .top, endPoint: .bottom))
                    .accessibilityLabel(s.name)
            } else {
                MBPortrait(face: nil, name: s.name, mood: nil, size: .hero, label: s.name, ring: .none)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func offer(_ t: FranchiseTalkState, _ outlook: FranchiseOutlook?) -> some View {
        let royalty: FranchiseTalkTerm = .royalty
        let values: [Double] = royalty.values
        let position = Binding<Double>(get: { Double(royalty.index(t.terms)) }, set: { (v: Double) in
            choose(royalty, values[min(values.count - 1, max(0, Int(v.rounded())))])
        })
        let shareText: String = royalty.label(t.terms.royalty)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack {
                Text(royalty.name).mbText(.name, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text(shareText).mbText(.rowFigure, color: MB.ink)
            }
            VStack(spacing: MB.Space.xxs) {
                MBSlider(value: position, range: 0...Double(values.count - 1), step: 1, label: royalty.name)
                HStack {
                    Text(royalty.label(values[0])).mbText(.caption, color: MB.inkSoft)
                    Spacer()
                    Text(royalty.label(values[values.count - 1])).mbText(.caption, color: MB.inkSoft)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("franchise-royalty")
            reading(outlook?.reading ?? .either)
            if outlook?.cashShort == true {
                Text("\(t.summary.companyName) does not have the cash for its part.").mbText(.caption, color: MB.caution)
            }
            otherTerms(t)
            figures(t)
            Text("Patience: \(max(0, t.patience)) of \(t.summary.patienceTotal)").mbText(.caption, color: MB.inkSoft)
            Button { dismiss() } label: { Text("Walk away").frame(maxWidth: .infinity) }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("franchise-walk-away")
            HStack(spacing: MB.Space.m) {
                Button { askToDecline(t.summary) } label: { Text("Say no").frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                    .accessibilityIdentifier("franchise-decline")
                Button { send() } label: { Text("Offer \(shareText)").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("franchise-offer")
            }
        }
    }

    private func reading(_ r: Franchising.TalkReading) -> some View {
        let word: String = r == .likely ? "Likely" : r == .unlikely ? "Unlikely" : "Could go either way"
        let filled: Int = r == .likely ? 3 : r == .unlikely ? 1 : 2
        return VStack(spacing: MB.Space.xs) {
            HStack {
                Text("Chance of a yes").mbText(.body, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text(word).mbText(.rowFigure, color: MB.ink)
            }
            HStack(spacing: MB.Space.xxs) {
                ForEach(0..<3, id: \.self) { (i: Int) in
                    Capsule().fill(MBPageInk(i < filled ? MB.brassHi : MB.hairStrong)).frame(height: 8)
                }
            }
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("franchise-chance")
        .animation(MBMotion.fade, value: filled)
    }

    private func otherTerms(_ t: FranchiseTalkState) -> some View {
        let shown: [FranchiseTalkTerm] = [.fee, .help, .share, .years].filter { (x: FranchiseTalkTerm) -> Bool in x != .share || t.terms.help == "c50" }
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            ForEach(shown, id: \.rawValue) { (term: FranchiseTalkTerm) in
                let selection = Binding<Int>(get: { term.index(t.terms) }, set: { (i: Int) in choose(term, term.values[i]) })
                Text(term.name).mbText(.caption, color: MB.inkSoft)
                MBSegmented(selection: selection, items: Array(term.values.indices), title: { (i: Int) -> String in term.label(term.values[i]) }, style: .range, label: term.name)
            }
        }
    }

    @ViewBuilder private func figures(_ t: FranchiseTalkState) -> some View {
        if let sums = store.engine?.talkSums(companyID: companyID, applicantID: applicantID, terms: t.terms) {
            FranchiseFacts(facts: [
                FranchiseFact(value: t.summary.currency.compact(max(0, sums.need)), caption: "they need"),
                FranchiseFact(value: t.summary.currency.compact(sums.theirs), caption: "their profit a year"),
                FranchiseFact(value: t.summary.currency.compact(sums.yours), caption: "yours a year"),
            ])
        }
    }

    private func choose(_ term: FranchiseTalkTerm, _ value: Double) {
        guard var t = state else { return }
        term.apply(&t.terms, value)
        state = t
    }

    private func send() {
        guard var t = state else { return }
        let s: FranchiseTalkSummary = t.summary
        let terms: Franchising.TalkTerms = t.terms
        let paysNow: Double? = store.engine?.franchiseOutlook(companyID: companyID, applicantID: applicantID, terms: terms)?.paysNow
        let offered: String = offerLine(t, fee: paysNow ?? 0)
        guard let r = store.act({ $0.offerToApplicant(companyID: s.companyID, applicantID: s.applicantID, terms: terms) }) ?? nil else {
            MBHaptics.play(.refuse)
            store.show("The offer could not be made now.", tone: "warn")
            return
        }
        if s.isPlayer, r.signed || r.walkedAway {
            PlayerDealsStore.shared.service.answer(applicant: s.profileCode, companyID: s.companyID, accepted: r.signed)
        }
        t.earlier.append(offered)
        t.said = r.answer.text
        t.note = r.note
        if r.signed {
            MBHaptics.play(.outcomeGood)
            MBSound.play(.outcomeGood)
            t.paid = paysNow
            t.outcome = ("\(s.name) signs. A unit opens under your name.", "good")
        } else {
            t.patience -= 1
            if let hint = r.answer.hint { t.terms.help = hint }
            if r.walkedAway {
                t.note = "\(s.name) walked away."
                t.outcome = ("\(s.name) walked away.", "bad")
                MBHaptics.play(.dealLost)
                MBSound.play(.dealLost)
            }
        }
        withAnimation(MBMotion.enter) { state = t }
    }

    private func askToDecline(_ s: FranchiseTalkSummary) {
        pending = PendingAction(title: "Say no to \(s.name)?", message: "The application is turned down and leaves your list.", button: "Say no", destructive: true) {
            guard store.act({ $0.declineFranchiseApplicant(companyID: s.companyID, applicantID: s.applicantID) }) == true else {
                MBHaptics.play(.refuse)
                store.show("The application could not be turned down.", tone: "warn")
                return
            }
            if s.isPlayer { PlayerDealsStore.shared.service.answer(applicant: s.profileCode, companyID: s.companyID, accepted: false) }
            state?.outcome = ("You said no to \(s.name).", "n")
            dismiss()
        }
    }
}
