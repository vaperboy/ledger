import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

enum SupplyDealWords {
    static let deliveryRealDays = 7
    static var every: String { "Every \(deliveryRealDays) real days" }
    static var unitsEvery: String { "Units every \(deliveryRealDays) real days" }
    static func row(_ quantity: Int, _ good: String, to buyer: String) -> String { "\(quantity) \(good) every \(deliveryRealDays) real days, to \(buyer)" }

    static func next(_ seconds: Double?, now: Date = Date()) -> String {
        guard let seconds else { return "" }
        return "Next in \(RoadText.wait(until: seconds, now: now)), \(RealTimeWords.when(Date(timeIntervalSince1970: seconds)))"
    }

    static func goodName(_ good: String, _ e: GameEngine) -> String {
        e.goodTitle(GoodID(rawValue: good))
    }

    static func date(_ seconds: Double?) -> String {
        guard let seconds else { return "" }
        return Date(timeIntervalSince1970: seconds).formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }
}

struct SupplyDealsScreen: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var deals = GoodsDealsStore.shared

    private func load() async {
        if let service = ServerWorldStore.shared.service { await deals.sync(store: store, service: service) }
    }

    var body: some View {
        MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let e = store.engine, let box = deals.inbox {
                    group("Offers to you", box.toAnswer, e)
                    group("You buy", box.buying, e)
                    group("You supply", box.selling, e)
                    group("Waiting for an answer", box.sent, e)
                    if box.toAnswer.isEmpty && box.buying.isEmpty && box.selling.isEmpty && box.sent.isEmpty {
                        MBEmptyState.nothingYet(title: "No supply deals yet.")
                    }
                    NavigationLink { SupplyOfferScreen() } label: { Text("Offer to supply a business").frame(maxWidth: .infinity) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .large))
                        .accessibilityIdentifier("supply-offer-new")
                } else if let problem = deals.problem {
                    DeliveryUnavailable(problem: problem) { Task { await load() } }
                } else {
                    MBSkeletonCard(kind: .half)
                }
            }
            .padding(.bottom, MB.Space.l)
        }
        .accessibilityIdentifier("supply-deals")
        .mbScreen(title: "Supply deals")
        .task { await load() }
    }

    @ViewBuilder private func group(_ title: String, _ list: [GoodsDealWire], _ e: GameEngine) -> some View {
        if !list.isEmpty {
            Text(title).mbText(.cardTitle).accessibilityAddTraits(.isHeader)
            MBRowStack {
                ForEach(list) { (d: GoodsDealWire) in
                    NavigationLink { SupplyDealScreen(dealID: d.id) } label: {
                        MBRow(title: d.sellerName ?? d.sellerPlayer ?? "", subtitle: SupplyDealWords.row(d.quantity, SupplyDealWords.goodName(d.good, e).lowercased(), to: d.buyerName ?? ""), chevron: true, leading: {
                            SupplierGoodPicture(good: GoodID(rawValue: d.good), name: SupplyDealWords.goodName(d.good, e))
                        })
                        .subtitleClock(.real)
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("supply-deal-\(d.id)")
                }
            }
        }
    }
}

struct SupplyDealScreen: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var deals = GoodsDealsStore.shared
    var dealID: String
    @State private var pending: PendingAction?

    private var all: [GoodsDealWire] {
        guard let box = deals.inbox else { return [] }
        return box.toAnswer + box.buying + box.selling + box.sent
    }

    var body: some View {
        if let e = store.engine, let d = all.first(where: { (x: GoodsDealWire) -> Bool in x.id == dealID }) {
            let buying: Bool = !((deals.inbox?.selling ?? []) + (deals.inbox?.sent ?? [])).contains(where: { (x: GoodsDealWire) -> Bool in x.id == d.id })
            let good = GoodID(rawValue: d.good)
            let name: String = SupplyDealWords.goodName(d.good, e)
            let other: String = (buying ? d.sellerPlayer : d.buyerPlayer) ?? ""
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    NavigationLink { PlayerProfileView(playerID: buying ? d.sellerID : d.buyerID, knownName: other) } label: {
                        HStack(spacing: MB.Space.m) {
                            PlayerFace(identity: PlayerIdentity(id: other, name: other, isYou: false), size: 64)
                            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                                Text((buying ? d.sellerName : d.buyerName) ?? other).mbText(.screenTitle, color: MB.inkBright).lineLimit(2).minimumScaleFactor(0.8)
                                Text([other, d.sellerCity.map { (c: String) -> String in "player in \(c)" } ?? "player"].joined(separator: ", ")).mbText(.body, color: MB.ink)
                            }
                        }
                    }
                    .buttonStyle(MBPressStyle())
                    HStack(spacing: MB.Space.m) {
                        SupplierGoodPicture(good: good, name: name, size: 84)
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text("\(d.quantity) \(name.lowercased())").mbText(.cardTitle)
                            RealTimeLabel(SupplyDealWords.every, role: .body, color: MB.ink)
                            Text(DeliveryMoney.server(d.unitPrice, code: d.currency, e) + " " + SupplierListModel.perUnit(e.goodUnit(good)) + ", at most").mbText(.caption, color: MB.inkSoft)
                        }
                    }
                    .mbCard()
                    SupplyMarketCard(good: good, paid: d.unitPrice * OnlineSettlements.gameRate(d.currency, e.state, e.data), buying: buying)
                    facts(d, buying: buying, other: other)
                    buttons(d, buying: buying)
                }
                .padding(.bottom, MB.Space.l)
            }
            .accessibilityIdentifier("supply-deal")
            .mbScreen(title: "Supply deal", subtitle: (buying ? d.buyerName : d.sellerName) ?? "")
            .mbConfirm($pending)
        } else if deals.inbox == nil {
            Group {
                if let problem = deals.problem {
                    DeliveryUnavailable(problem: problem) { Task { await load() } }
                } else {
                    MBSkeletonCard(kind: .half)
                }
            }
            .mbScreen(title: "Supply deal")
            .task { await load() }
        } else {
            MBEmptyState(drawing: .emptySupply, title: "This deal is over.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .mbScreen(title: "Supply deal")
        }
    }

    private func load() async {
        if let service = ServerWorldStore.shared.service { await deals.sync(store: store, service: service) }
    }

    private func facts(_ d: GoodsDealWire, buying: Bool, other: String) -> some View {
        let offered: String = d.status == "offered" ? (buying ? "\(other) offered, waiting for you" : "You offered, waiting for \(other)") : (buying ? "\(other) offered, you accepted" : "You offered, \(other) accepted")
        let count: String = d.deliveries == 1 ? "1 delivery" : "\(d.deliveries) deliveries"
        let record: String = d.missedTotal == 0 ? "\(count), all on time" : "\(count), \(d.missedTotal) missed"
        return MBRowStack {
            MBRow(title: offered, subtitle: d.answeredAt == nil ? nil : "On \(SupplyDealWords.date(d.answeredAt))", leading: { MBIconView(.check, size: 18, color: MB.brass) })
            if d.status == "live" {
                MBRow(title: record, subtitle: SupplyDealWords.next(d.nextDue), leading: { MBIconView(.truck, size: 18, color: MB.brass) })
                    .subtitleClock(.real)
            }
            MBRow(title: d.ending ? "Ends after the next delivery" : "Runs until one of you ends it", subtitle: d.ending ? nil : "The next delivery still comes",
                  leading: { MBIconView(.document, size: 18, color: MB.brass) })
        }
    }

    @ViewBuilder private func buttons(_ d: GoodsDealWire, buying: Bool) -> some View {
        if d.status == "offered" && buying {
            HStack(spacing: MB.Space.s) {
                Button("No thanks") { run { try await $0.goodsDealAnswer(d.id, accept: false) } }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                MBConfirmButton(title: "Accept", doneTitle: "Accepted", identifier: "supply-deal-accept") { run { try await $0.goodsDealAnswer(d.id, accept: true) } }
                    .direct()
            }
        } else if !d.ending {
            Button {
                pending = PendingAction(title: "End this deal?", message: d.status == "live" ? "The next delivery still comes." : "The offer is withdrawn.", button: "End the deal", destructive: true) {
                    run { try await $0.goodsDealStop(d.id) }
                }
            } label: { Text("End the deal").frame(maxWidth: .infinity) }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .accessibilityIdentifier("supply-deal-end")
        }
    }

    private func run(_ work: @escaping @Sendable (SupabaseOnlineService) async throws -> Void) {
        guard let service = ServerWorldStore.shared.service else { return }
        Task {
            do { try await work(service) } catch { store.show(GoodsDealsStore.refusal(error), tone: "warn") }
            await deals.sync(store: store, service: service)
        }
    }
}

struct SupplyMarketCard: View {
    @Environment(GameStore.self) var store
    var good: GoodID
    var paid: Double
    var buying: Bool

    var body: some View {
        if let e = store.engine, let market = e.averagePrice(good: good), market.price > 0 {
            let gap = Int(((paid / market.price - 1) * 100).rounded())
            let verb: String = buying ? "You pay" : "You get"
            let against: String = gap == 0 ? "\(verb) the same." : "\(verb) \(Figures.percentPoints(Double(abs(gap)), decimals: 0)) \(gap < 0 ? "less" : "more")."
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Market price right now").mbText(.caption, color: MB.inkBright)
                Text(DeliveryMoney.text(market.price, DeliveryMoney.home(e))).mbText(.bigFigure, color: MB.inkBright)
                MBHairline()
                Text("\(market.estimated ? "Estimate from the game's goods market." : "From the goods market in your country.") \(against)")
                    .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityIdentifier("supply-deal-market")
        }
    }
}

struct SupplyOfferScreen: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    @State private var listings: [ServerListingWire]?
    @State private var prospectsFailure: String?
    @State private var problem: ServerFeatureProblem?
    @State private var listing: ServerListingWire?
    @State private var prospects: [GoodsDealProspect] = []
    @State private var prospect: String?
    @State private var company: Int?
    @State private var quantity: Double = 1

    var body: some View {
        MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let problem {
                    DeliveryUnavailable(problem: problem) { Task { await load() } }
                } else if let e = store.engine, let listings {
                    if listings.isEmpty {
                        MBEmptyState.nothingYet(title: "List goods on the marketplace first.")
                    } else {
                        Text("What you supply").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                        ForEach(listings, id: \.id) { (l: ServerListingWire) in
                            MBChoiceRow(title: SupplyDealWords.goodName(l.good ?? "", e), subtitle: "\(l.quantity) listed", selected: l.id == listing?.id) { pick(l) }
                        }
                        if let listing, let prospectsFailure { MBEmptyState.error(title: prospectsFailure, retry: { pick(listing) }) }
                        if let listing { form(listing, e) }
                    }
                } else {
                    MBSkeletonCard(kind: .half)
                }
            }
            .padding(.bottom, MB.Space.l)
        }
        .accessibilityIdentifier("supply-offer")
        .mbScreen(title: "Offer to supply")
        .task { await load() }
    }

    @ViewBuilder private func form(_ l: ServerListingWire, _ e: GameEngine) -> some View {
        if prospects.isEmpty {
            MBEmptyState.nothingYet(title: "No player business uses this yet.")
        } else {
            Text("Who to").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
            ForEach(prospects) { (p: GoodsDealProspect) in
                MBChoiceRow(title: p.name, subtitle: p.city, selected: p.id == prospect) { prospect = p.id }
            }
            Text("From").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
            ForEach(e.state.companies.filter { (c: Company) -> Bool in c.status == .open }, id: \.id) { (c: Company) in
                MBChoiceRow(title: c.name, selected: c.id == company) { company = c.id }
            }
            RealTimeLabel(SupplyDealWords.every, role: .cardTitle, color: MB.ink)
            MBStepper(value: $quantity, range: 1 ... Double(max(1, l.quantity)), label: SupplyDealWords.unitsEvery)
            MBConfirmButton(title: "Send offer", doneTitle: "Sent", identifier: "supply-offer-send") { send(l) }
                .direct()
                .disabled(prospect == nil || company == nil)
        }
    }

    private func load() async {
        problem = nil
        guard let service = ServerWorldStore.shared.service else {
            problem = .missing
            return
        }
        do { listings = try await service.playerMarketBrowse(country: nil, kind: "goods").filter { (l: ServerListingWire) -> Bool in l.mine } }
        catch { problem = GoodsDealsStore.problem(error) }
    }

    private func pick(_ l: ServerListingWire) {
        listing = l
        prospects = []
        prospect = nil
        prospectsFailure = nil
        quantity = min(quantity, Double(max(1, l.quantity)))
        guard let service = ServerWorldStore.shared.service else { return }
        Task {
            do {
                let found: [GoodsDealProspect] = try await service.goodsDealProspects(listing: l.id)
                if listing?.id == l.id { prospects = found }
            } catch {
                if listing?.id == l.id { prospectsFailure = GoodsDealsStore.refusal(error) }
            }
        }
    }

    private func send(_ l: ServerListingWire) {
        guard let service = ServerWorldStore.shared.service, let company, let to = prospects.first(where: { (p: GoodsDealProspect) -> Bool in p.id == prospect }) else { return }
        let units = Int(quantity)
        Task {
            do {
                try await service.goodsDealOffer(company: "own.\(company)", to: to.ownerID, theirCompany: to.company, listing: l.id, quantity: units)
                await GoodsDealsStore.shared.sync(store: store, service: service)
                dismiss()
            } catch {
                store.show(GoodsDealsStore.refusal(error), tone: "warn")
            }
        }
    }
}
