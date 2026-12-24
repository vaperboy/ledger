import SwiftUI
import GameCore
import Countries
import Events
import Simulation

struct SaleSummary: ScreenSummary {
    var companyID: Int
    var name: String
    var ownership: Double
    var yourPartWorth: Double
    var worth: CompanyWorthParts?
    var isListedPublic: Bool
    var isListedInMarketplace: Bool

    static func make(_ e: GameEngine, companyID: Int) -> SaleSummary? {
        guard CompanySale.canSell(e.state, companyID: companyID), let co = e.state.company(companyID) else { return nil }
        let worth: CompanyWorthParts? = e.companyWorth(companyID: companyID)
        let value: Double = worth?.value ?? CompanySale.estimatedValue(e.state, companyID: companyID, data: e.data)
        return SaleSummary(companyID: companyID, name: co.name, ownership: co.ownership, yourPartWorth: value * co.ownership / 100, worth: worth,
                           isListedPublic: e.isListed(companyID: companyID), isListedInMarketplace: e.isListedInMarketplace(companyID: companyID))
    }
}

struct CompanySaleSection: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var marketplaceOpen = false
    @State private var publicOpen = false

    private var summary: SaleSummary? {
        let id: Int = company.id
        return (store.summary("sale.\(id)") { (e: GameEngine) -> SaleSummary? in SaleSummary.make(e, companyID: id) }) ?? nil
    }

    @ViewBuilder private var sellButtons: some View {
        Button("Sell company") { MBHaptics.play(.tick); marketplaceOpen = true }
            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            .accessibilityIdentifier("sell-open")
        Button("Go public") { MBHaptics.play(.tick); publicOpen = true }
            .buttonStyle(MBQuietButtonStyle())
            .accessibilityIdentifier("sell-open-public")
    }

    var body: some View {
        if let s = summary {
            let cur: Currency = engine.currency(for: company)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                MBHeroFigure(label: "Your part is worth about", amount: s.yourPartWorth, currency: cur,
                             deltaCaption: "\(Figures.percentPoints(s.ownership, decimals: 0)) of \(s.name)")
                if let worth = s.worth { CompanyWorthRow(worth: worth, currency: cur) }
                if s.isListedPublic {
                    PublicCompanyCard(engine: engine, company: company)
                } else if s.isListedInMarketplace {
                    Text("For sale in Marketplace. Bids arrive there.").mbText(.caption, color: MB.inkSoft)
                    Button("Open Marketplace") { MBHaptics.play(.tick); store.openApp(.marketplace) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("sell-open-marketplace")
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: MB.Space.s) { sellButtons }
                        VStack(alignment: .leading, spacing: MB.Space.s) { sellButtons }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .mbSheet(isPresented: $marketplaceOpen, title: "Sell company", detent: .full) { TradeListingEditor(target: .business(company.id), listed: {}).environment(store) }
            .mbSheet(isPresented: $publicOpen, detent: .fit) { CompanySellSheet(companyID: company.id).environment(store) }
        }
    }
}

struct CompanyWorthRow: View {
    var worth: CompanyWorthParts
    var currency: Currency

    var body: some View {
        HStack(alignment: .top, spacing: MB.Space.m) {
            figure("From profit", worth.earnings)
            figure("Equipment and stock", worth.assets)
            figure("Debts", -worth.debts)
        }
        .accessibilityIdentifier("sell-worth")
    }

    private func figure(_ label: String, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(currency.compact(value)).mbText(.rowFigure).monospacedDigit()
            Text(label).mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct CompanyBidsView: View {
    @Environment(GameStore.self) var store
    var key: String
    @State private var chosen: String?
    @State private var signing = false
    @State private var sending = false
    @State private var refusal: String?

    var body: some View {
        if let e = store.engine, let listing = e.myServerListings.first(where: { $0.key == key && $0.status == "open" }) {
            content(e, listing)
        } else {
            Text("Bids show when the server answers.").mbText(.caption, color: MB.inkSoft)
        }
    }

    private func content(_ e: GameEngine, _ listing: ServerMyListing) -> some View {
        let bid: ServerBid? = listing.bids.first { $0.id == chosen } ?? listing.bids.first
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("\(listing.name) is worth about \(store.amount(listing.value))").mbText(.cardTitle).fixedSize(horizontal: false, vertical: true)
            CompanyWorthRow(worth: listing.worth, currency: e.homeCurrency)
            if listing.bids.isEmpty {
                Text("No bids yet. Asking \(store.amount(listing.ask)).").mbText(.body, color: MB.inkSoft)
            } else {
                MBRowStack {
                    ForEach(listing.bids) { (row: ServerBid) in
                        Button { chosen = row.id } label: {
                            MBRow(title: row.name, subtitle: "Level \(row.level), \(Figures.counted(row.daysLeft, "day", "days")) left",
                                  leading: { MBIconWell(icon: row.id == bid?.id ? .signature : .people) }) {
                                Text(store.amount(row.price)).mbText(.rowFigure).monospacedDigit()
                            }
                        }
                        .buttonStyle(MBRowButtonStyle())
                        .accessibilityAddTraits(row.id == bid?.id ? .isSelected : [])
                        .accessibilityIdentifier("sell-bid-\(row.id)")
                    }
                }
                .animation(MBMotion.enter, value: listing.bids.map(\.id))
            }
            if let bid {
                if let kept = kept(e, listing, bid) {
                    Text("After fee and tax you get about \(store.amount(kept)).").mbText(.caption, color: MB.inkSoft)
                }
                if listing.worth.debts > 0 { Text("Debts of \(store.amount(listing.worth.debts)) go to the buyer.").mbText(.caption, color: MB.inkSoft) }
                Button("Sell to \(bid.name)") { MBHaptics.play(.tick); signing = true }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(sending)
                    .accessibilityIdentifier("sell-accept")
                Button("Refuse bid") { answer(bid, accept: false) }
                    .buttonStyle(MBQuietButtonStyle())
                    .disabled(sending)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("sell-refuse")
            }
            if let refusal { Text(refusal).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
        }
        .mbSheet(isPresented: $signing, detent: .fit) {
            if let bid {
                SignPopup(title: "Sell \(listing.name)", to: bid.name, note: "Staff, stock, equipment, leases, loans and unpaid tax go with it.",
                          fee: store.amount(bid.price * listing.feeRate), wait: "at once", button: "Sign and sell", closesFirst: false,
                          onSend: { signing = false; answer(bid, accept: true) }, onClose: { signing = false })
            }
        }
    }

    private func kept(_ e: GameEngine, _ listing: ServerMyListing, _ bid: ServerBid) -> Double? {
        guard let id = e.companyID(forListingKey: listing.key) else { return nil }
        let percent: Int? = listing.share >= 1 ? nil : Int(saturating: (listing.share * 100).rounded())
        return e.businessSaleQuote(companyID: id, percent: percent, price: bid.price)?.youKeepAfterTax
    }

    private func answer(_ bid: ServerBid, accept: Bool) {
        guard !sending else { return }
        sending = true
        Task { @MainActor in
            let why: String? = await PlayerMarketGateway.shared.answerBid(store: store, offerID: bid.id, accept: accept)
            sending = false
            refusal = why
            if why == nil {
                MBHaptics.play(.sealThud)
                store.show(accept ? "Sold to \(bid.name)." : "Bid refused.", tone: "good")
            } else {
                MBHaptics.play(.refuse)
            }
        }
    }
}

struct CompanyOfferSummary: View {
    var offer: ServerBusinessListing
    @Environment(GameStore.self) private var store

    var body: some View {
        if let e = store.engine {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Worth about \(store.amount(offer.value))").mbText(.cardTitle)
                CompanyWorthRow(worth: offer.worth, currency: e.homeCurrency)
                Text(offer.worth.debts > 0 ? "You take on debts of \(store.amount(offer.worth.debts))." : "No debts come with it.")
                    .mbText(.caption, color: offer.worth.debts > 0 ? MB.caution : MB.inkSoft)
                Text(offer.bidCount == 0 ? "No bids yet." : Figures.counted(offer.bidCount, "bid", "bids")).mbText(.caption, color: MB.inkSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("mk-company-worth")
        }
    }
}

struct CompanyBidBar: View {
    var listingID: String
    @Environment(GameStore.self) private var store
    @State private var price: Double = 0
    @State private var refusal: String?
    @State private var sending = false

    var body: some View {
        if let e = store.engine, let offer = e.serverListing(listingID) {
            content(e, offer)
        }
    }

    private func content(_ e: GameEngine, _ offer: ServerBusinessListing) -> some View {
        let low: Double = (offer.value * ServerBusinessListing.lowestShare).rounded(.up)
        let high: Double = max(low, (offer.value * ServerBusinessListing.highestShare).rounded(.down))
        let amount: Double = min(max(price > 0 ? price : (offer.myBid?.price ?? offer.ask), low), high)
        let step: Double = max(1, (offer.value * 0.01).rounded())
        let tax: Double = amount * offer.transferTaxRate
        let blocked: String? = e.businessBidProblem(offer, price: amount)
        return VStack(spacing: MB.Space.s) {
            HStack(spacing: MB.Space.m) {
                MBRoundButton(icon: .minus, label: "Lower bid", size: 44) { price = max(low, amount - step) }
                Text(store.amount(amount)).mbText(.cardFigure).monospacedDigit().frame(maxWidth: .infinity)
                MBRoundButton(icon: .plus, label: "Raise bid", size: 44) { price = min(high, amount + step) }
            }
            Text("Held until answered: \(store.amount(amount + tax)) with transfer tax.").mbText(.caption, color: MB.inkSoft)
            if let why = refusal ?? blocked { Text(why).mbText(.caption, color: MB.caution).multilineTextAlignment(.center).accessibilityIdentifier("mk-refusal") }
            MBConfirmButton(title: offer.myBid == nil ? "Bid \(store.amount(amount))" : "Change bid to \(store.amount(amount))", doneTitle: "Bid placed", identifier: "mk-bid",
                            awaits: true, action: { await bid(amount) })
                .disabled(blocked != nil || sending)
            if let mine = offer.myBid {
                Button("Withdraw my bid of \(store.amount(mine.price))") { withdraw(mine.id) }
                    .buttonStyle(MBQuietButtonStyle(role: .cancel))
                    .frame(minHeight: 44)
                    .disabled(sending)
                    .accessibilityIdentifier("mk-bid-withdraw")
            }
        }
    }

    @MainActor private func bid(_ amount: Double) async -> Bool {
        sending = true
        let why: String? = await PlayerMarketGateway.shared.bidOnBusiness(store: store, listingID: listingID, price: amount)
        sending = false
        refusal = why
        MBHaptics.play(why == nil ? .sealThud : .refuse)
        return why == nil
    }

    private func withdraw(_ id: String) {
        sending = true
        Task { @MainActor in
            refusal = await PlayerMarketGateway.shared.withdrawBid(store: store, offerID: id)
            sending = false
        }
    }
}
