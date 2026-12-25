import SwiftUI
import GameCore
import PlayerMarket
import Simulation

struct AirStayLettingsSummary: ScreenSummary {
    var places: [PlaceLettable] = []
    var listings: [MarketListingRow] = []
    var leases: [MarketLeaseRow] = []
    var homes: [Home] = []

    static func make(_ e: GameEngine) -> AirStayLettingsSummary {
        AirStayLettingsSummary(places: e.placeLettables(), listings: e.myPlaceListings(), leases: e.marketLeases(),
                               homes: e.homes().filter { (h: Home) -> Bool in h.isLuxury && !h.isMain && !h.isRented })
    }
}

struct StayLettingPick: Identifiable, Hashable {
    let id: Int
    let ref: AssetRef
}

struct AirStayLettingsPage: View {
    var focus = 0
    var letPlace: (StayLettingPick) -> Void
    var placeOpened: () -> Void = {}

    static func placeFocus(_ buildingID: Int) -> Int { -buildingID }

    @Environment(GameStore.self) private var store
    @State private var refusals: [Int: String] = [:]
    @State private var homeRefusals: [String: String] = [:]

    var body: some View {
        let summary = store.summary("stay.lettings") { AirStayLettingsSummary.make($0) }
        MBScroll {
            AirStayFloors()
            if let summary {
                if summary.places.isEmpty && summary.listings.isEmpty && summary.leases.isEmpty && summary.homes.isEmpty {
                    MBEmptyState.nothingYet(title: "You own no building to let out yet.")
                } else {
                    let picked: [MarketListingRow] = summary.listings.filter { $0.id == focus }
                    if !picked.isEmpty { listings(picked, title: "Your listing") }
                    income(summary)
                    if !summary.places.isEmpty { places(summary.places) }
                    if !summary.homes.isEmpty { guestHomes(summary.homes) }
                    let others: [MarketListingRow] = summary.listings.filter { $0.id != focus }
                    if !others.isEmpty { listings(others, title: "Waiting for a tenant") }
                    if !summary.leases.isEmpty { leases(summary.leases) }
                }
            }
        }
        .accessibilityIdentifier("stay-lettings")
        .task(id: focus) { openPlace() }
    }

    private func openPlace() {
        guard focus < 0 else { return }
        let ref = AssetRef(kind: .building, id: -focus)
        if store.engine?.rentOffer(ref) == nil { letPlace(StayLettingPick(id: -focus, ref: ref)) }
        placeOpened()
    }

    private func income(_ s: AirStayLettingsSummary) -> some View {
        let lets: [MarketLeaseRow] = s.leases.filter { (l: MarketLeaseRow) -> Bool in !l.iAmTenant }
        let monthly: Double = lets.reduce(0) { (sum: Double, l: MarketLeaseRow) -> Double in sum + l.monthlyRent }
        let counts: String = (lets.count == 1 ? "1 letting" : "\(lets.count) lettings") + (s.listings.isEmpty ? "" : ", \(s.listings.count) waiting for a tenant")
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            MBHeadline(label: "Rent you receive") {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text(store.unitPrice(monthly)).mbText(.dashFigure)
                    Text("a month").mbText(.caption, color: MB.ink)
                }
            }
            Text(counts).mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func places(_ rows: [PlaceLettable]) -> some View {
        MBCardSection("Places you can let out") {
            MBRowStack {
                ForEach(rows) { (p: PlaceLettable) in
                    Button { letPlace(StayLettingPick(id: p.id, ref: p.ref)) } label: {
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            MBRow(title: p.title, subtitle: p.usage, chevron: p.block == nil, leading: {
                                MarketThumb(source: store.engine.flatMap { MarketPictures.building(p.ref, title: p.title, $0) }, icon: .building, place: .asset(p.ref))
                            })
                            if let block = p.block { Text(block).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true) }
                        }
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .disabled(p.block != nil)
                    .accessibilityIdentifier("stay-let-\(p.id)")
                }
            }
        }
    }

    private func guestHomes(_ rows: [Home]) -> some View {
        MBCardSection("Homes you can let to guests") {
            MBRowStack(inset: 0) {
                ForEach(rows) { (h: Home) in
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        HomePhoto(source: HomePictures.photo(design: h.designID), ratio: 1.6, fills: true)
                        if case .luxuryRented(let weekly) = h.letting {
                            TradeFigure(label: h.title, value: store.unitPrice(weekly) + " a week")
                            Button("End the letting") { setLetting(h.id, on: false) }
                                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                                .accessibilityIdentifier("stay-home-end-\(h.id)")
                        } else {
                            Text(h.title).mbText(.body)
                            Button("Let it on AirStay") { setLetting(h.id, on: true) }
                                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                                .accessibilityIdentifier("stay-home-let-\(h.id)")
                        }
                        if let why = homeRefusals[h.id] { Text(why).mbText(.caption, color: MB.caution) }
                    }
                    .padding(.vertical, MB.Space.s)
                }
            }
        }
    }

    private func setLetting(_ key: String, on: Bool) {
        let result: Result<Void, HomeRefusal>? = store.act { (e: inout GameEngine) -> Result<Void, HomeRefusal> in
            on ? e.letHome(key, monthlyRent: 0) : e.stopLettingHome(key)
        }
        if case .failure(let refusal)? = result { homeRefusals[key] = refusal.message } else { homeRefusals[key] = nil; MBHaptics.play(.outcomeGood) }
    }

    private func listings(_ rows: [MarketListingRow], title: String) -> some View {
        MBCardSection(title) {
            MBRowStack(inset: 0) {
                ForEach(rows) { (row: MarketListingRow) in
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        if let home = store.engine?.home(listed: row.assets) {
                            HomePhoto(source: HomePictures.photo(design: home.designID), ratio: 1.6, fills: true)
                        } else {
                            AirStayPhoto(source: TradePicture.premises(title: row.title, seed: String(row.id)), ratio: 1.6, place: row.assets.first.map { PlacePictureKey.asset($0) })
                        }
                        TradeFigure(label: row.title, value: store.unitPrice(row.unitPrice) + " a month")
                        Text(TradeWords.daysLeft(row.daysLeft)).mbText(.caption, color: row.daysLeft <= 5 ? MB.caution : MB.inkSoft)
                        if let rule = store.engine?.guestRent(listingID: row.id) { outlook(row, rule) }
                        HStack(spacing: MB.Space.s) {
                            Button("Renew") { renew(row) }
                                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                                .accessibilityIdentifier("stay-renew-\(row.id)")
                            Button("Withdraw") { withdraw(row) }
                                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                                .accessibilityIdentifier("stay-withdraw-\(row.id)")
                        }
                        if let why = refusals[row.id] { Text(why).mbText(.caption, color: MB.caution) }
                    }
                    .padding(.vertical, MB.Space.s)
                }
            }
        }
    }

    @ViewBuilder private func outlook(_ row: MarketListingRow, _ rule: GuestRentRule) -> some View {
        GuestOutlookLine(outlook: rule.outlook(row.unitPrice))
        if !rule.accepts(row.unitPrice) {
            let top: Double = rule.highestRent.rounded(.down)
            Button("Lower the rent to \(store.unitPrice(top))") { lower(row, to: top) }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("stay-lower-\(row.id)")
        }
    }

    private func lower(_ row: MarketListingRow, to value: Double) {
        let id: Int = row.id
        refusals[id] = store.tradeAct("The rent was changed.", { (e: inout GameEngine) -> MarketActionResult in e.repriceMarketListing(id, unitPrice: value) })
    }

    private func leases(_ rows: [MarketLeaseRow]) -> some View {
        MBCardSection("Lettings") {
            MBRowStack(inset: 0) {
                ForEach(rows) { (l: MarketLeaseRow) in
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        TradeFigure(label: l.title, value: store.unitPrice(l.monthlyRent) + " a month")
                        Text((l.iAmTenant ? "You rent from " : "You let to ") + (l.counterpartKind == .government ? "the government" : l.counterpartName) + ". "
                             + StayWords.lease(noticeGiven: l.noticeGiven, endsInDays: l.endsInDays, missed: l.missedPayments, nextRentInDays: l.nextRentDueInDays, months: l.termMonths))
                            .mbText(.caption, color: l.missedPayments > 0 ? MB.caution : MB.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                        if !l.noticeGiven {
                            Button("Give notice") { giveNotice(l) }
                                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                                .accessibilityIdentifier("stay-notice-\(l.id)")
                        }
                        if let why = refusals[-l.id] { Text(why).mbText(.caption, color: MB.caution) }
                    }
                    .padding(.vertical, MB.Space.s)
                }
            }
        }
    }

    private func renew(_ row: MarketListingRow) {
        let id: Int = row.id
        Task { refusals[id] = await store.tradeActOnline("Renewed.", { await PlayerMarketGateway.shared.renew(store: store, listingID: id) }) }
    }

    private func withdraw(_ row: MarketListingRow) {
        let id: Int = row.id
        Task { refusals[id] = await store.tradeActOnline("Withdrawn.", { await PlayerMarketGateway.shared.withdraw(store: store, listingID: id) }) }
    }

    private func giveNotice(_ lease: MarketLeaseRow) {
        let id: Int = lease.id
        refusals[-id] = store.tradeAct("Notice given.", { (e: inout GameEngine) -> MarketActionResult in e.giveMarketLeaseNotice(leaseID: id) })
    }
}
