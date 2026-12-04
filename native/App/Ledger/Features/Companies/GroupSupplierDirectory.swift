import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct SupplierDirectorySummary: ScreenSummary {
    struct Match: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var detail: String
        var logoID: String
        var offered: Bool
    }

    struct Need: Equatable, Sendable, Identifiable {
        var id: String
        var lineID: String
        var title: String
        var now: String?
        var matches: [Match]
    }

    struct Line: Equatable, Sendable, Identifiable {
        var id: Int
        var name: String
        var crest: MBArtKey
        var needs: [Need]
    }

    var companies: [Line]
    var hasRules: Bool

    @MainActor static func make(_ e: GameEngine, market: SupplyMarketStore) -> SupplierDirectorySummary {
        let hasRules: Bool = e.groupSupplierInputs().contains { e.groupSupplierRule(input: $0.id) != nil }
        let today: Int = SupplyMarketStore.today(e)
        let lines: [Line] = e.state.liveCompanies.map { (c: Company) -> Line in
            let open: [SupplyOffers.Offer] = e.supplyOffers(companyID: c.id).filter { (o: SupplyOffers.Offer) -> Bool in o.isOpen }
            let needs: [Need] = e.supplyLines(companyID: c.id).flatMap { (g: SupplyGroup) -> [SupplyRow] in g.rows }
                .filter { (r: SupplyRow) -> Bool in r.governed == nil && r.isGoods }
                .map { (r: SupplyRow) -> Need in
                    let listed: [SupplyListing] = market.service.listings(lineID: r.id)
                        .filter { (l: SupplyListing) -> Bool in
                            !l.paused && l.stopsDay == nil && e.playerSupplyAllowed(companyID: c.id, listing: l) && e.playerSupplyFit(companyID: c.id, listing: l, today: today) != .cannot
                        }
                        .sorted { (a: SupplyListing, b: SupplyListing) -> Bool in
                            let aNear: Bool = a.country == c.countryCode
                            let bNear: Bool = b.country == c.countryCode
                            return aNear != bNear ? aNear : a.priceFactor < b.priceFactor
                        }
                    let sent: Set<String> = Set(open.filter { (o: SupplyOffers.Offer) -> Bool in o.lineID == r.id }.map { (o: SupplyOffers.Offer) -> String in o.listingID })
                    let matches: [Match] = listed.prefix(1).map { (l: SupplyListing) -> Match in
                        let name: String = l.companyName.isEmpty ? l.ownerName : l.companyName
                        let detail: String = [l.ownerName, SupplyMarketWords.place(l), SupplyMarketWords.priceGap(l.priceFactor)]
                            .filter { (t: String) -> Bool in !t.isEmpty && t != name }.joined(separator: " \u{00B7} ")
                        return Match(id: l.id, name: name, detail: detail, logoID: l.logoID, offered: sent.contains(l.id))
                    }
                    let now: String? = r.now.flatMap { (o: SupplyOfferRow) -> String? in o.isNone ? nil : o.name }
                    return Need(id: "\(c.id).\(r.id)", lineID: r.id, title: r.title, now: now, matches: matches)
                }
            return Line(id: c.id, name: c.name, crest: EmpireArt.company(c.id, in: e), needs: needs)
        }
        return SupplierDirectorySummary(companies: lines, hasRules: hasRules)
    }
}

struct GroupSupplierDirectory: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var market: SupplyMarketStore = SupplyMarketStore.shared
    var embedded: Bool = false
    @State private var pending: PendingAction?
    @State private var wantsShared: Bool = false
    @State private var offering: OfferTarget?

    struct OfferTarget: Identifiable, Equatable {
        var companyID: Int
        var lineID: String
        var listingID: String
        var id: String { "\(companyID).\(lineID).\(listingID)" }
    }

    var body: some View {
        if let e = store.engine {
            let sum: SupplierDirectorySummary? = store.summary("supplierDirectory.\(market.revision)") { (g: GameEngine) -> SupplierDirectorySummary in SupplierDirectorySummary.make(g, market: market) }
            Group {
                if embedded {
                    VStack(spacing: MB.Space.gutter) { content(e, sum) }
                } else {
                    MBScroll { content(e, sum) }
                        .mbScreen(title: "Suppliers", showsBack: true)
                }
            }
            .mbConfirm($pending)
            .mbSheet(item: $offering) { (t: OfferTarget) in
                SupplierPopup(companyID: t.companyID, subject: .line(t.lineID), onClose: { offering = nil }, onOpenOwner: { (ref: SupplierOwnerRef) in
                    offering = nil
                    store.push(.supplierOwner(ref))
                }, startingWith: t.listingID).environment(store)
            }
            .task { market.sync(store) }
        }
    }

    @ViewBuilder private func content(_ e: GameEngine, _ sum: SupplierDirectorySummary?) -> some View {
        if let sum {
            let sameForAll: Bool = sum.companies.count > 1 && (sum.hasRules || wantsShared)
            if sum.companies.isEmpty {
                MBEmptyState.nothingYet(title: "No companies yet. Open a company and its suppliers show here.")
            } else {
                if sum.companies.count > 1 {
                    MBSegmented(selection: Binding<Bool>(get: { sameForAll }, set: { (b: Bool) in choose(b, e, sum.hasRules) }),
                                items: [true, false], title: { (b: Bool) -> String in b ? "Same for all" : "Per company" }, style: .tabs,
                                label: "Supplier scope", identifier: { (b: Bool) -> String in b ? "group-supply-same" : "group-supply-each" })
                }
                Group {
                    if sameForAll {
                        GroupSupplierScope(pending: $pending, engine: e)
                    } else {
                        ForEach(sum.companies) { (c: SupplierDirectorySummary.Line) in companyCard(c) }
                    }
                }
                .id(sameForAll)
                .transition(.opacity)
                .animation(MBMotion.fade, value: sameForAll)
            }
        }
    }

    private func choose(_ same: Bool, _ e: GameEngine, _ hasRules: Bool) {
        MBHaptics.play(.tick)
        if same { wantsShared = true; return }
        wantsShared = false
        if !hasRules { return }
        pending = PendingAction(title: "Let each company choose?", message: "The shared suppliers are released. Companies keep what they have now.", button: "Release") {
            for i in e.groupSupplierInputs() where e.groupSupplierRule(input: i.id) != nil {
                _ = store.act { $0.releaseGroupSupplier(input: i.id) }
            }
            MBHaptics.play(.outcomeGood)
        }
    }

    private func companyCard(_ c: SupplierDirectorySummary.Line) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBRow(title: c.name, subtitle: c.needs.isEmpty ? "Buys nothing from suppliers" : "\(c.needs.count) \(c.needs.count == 1 ? "product" : "products") to supply",
                  leading: { MBCrestWell(art: c.crest, size: .s44, label: c.name) })
            ForEach(c.needs) { (n: SupplierDirectorySummary.Need) in
                MBHairline()
                need(c, n)
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("group-supply-company-\(c.id)")
    }

    private func need(_ c: SupplierDirectorySummary.Line, _ n: SupplierDirectorySummary.Need) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Button {
                MBHaptics.play(.tick)
                store.push(.supplier(c.id, SupplierSubject.line(n.lineID).id))
            } label: {
                MBRow(title: n.title, subtitle: n.now ?? "No supplier yet", chevron: true)
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("group-supply-line-\(n.id)")
            if n.matches.isEmpty {
                Text("No player or bot lists this yet.").mbText(.caption, color: MB.inkSoft)
            }
            ForEach(n.matches) { (m: SupplierDirectorySummary.Match) in match(c, n, m) }
        }
    }

    private func match(_ c: SupplierDirectorySummary.Line, _ n: SupplierDirectorySummary.Need, _ m: SupplierDirectorySummary.Match) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBRow(title: m.name, subtitle: m.detail.isEmpty ? nil : m.detail, leading: { SupplierLogo(logoID: m.logoID, name: m.name) })
            if m.offered {
                MBStatusPill(text: "Offer sent", state: .live)
            } else {
                Button("Send weekly offer") {
                    MBHaptics.play(.tick)
                    offering = OfferTarget(companyID: c.id, lineID: n.lineID, listingID: m.id)
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("group-supply-offer-\(c.id)-\(m.id)")
            }
        }
        .padding(.leading, MB.Space.l)
    }
}
