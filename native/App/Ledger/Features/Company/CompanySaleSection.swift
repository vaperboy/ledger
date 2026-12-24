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
    var value: Double
    var worth: CompanyWorthParts?
    var isListedPublic: Bool
    var isListedInMarketplace: Bool

    static func make(_ e: GameEngine, companyID: Int) -> SaleSummary? {
        guard CompanySale.canSell(e.state, companyID: companyID), let co = e.state.company(companyID) else { return nil }
        let worth: CompanyWorthParts? = e.companyWorth(companyID: companyID)
        let value: Double = worth?.value ?? CompanySale.estimatedValue(e.state, companyID: companyID, data: e.data)
        return SaleSummary(companyID: companyID, name: co.name, ownership: co.ownership, yourPartWorth: value * co.ownership / 100, value: value, worth: worth,
                           isListedPublic: e.isListed(companyID: companyID), isListedInMarketplace: e.isListedInMarketplace(companyID: companyID))
    }
}

struct CompanySaleSection: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var publicOpen = false

    private var summary: SaleSummary? {
        let id: Int = company.id
        return (store.summary("sale.\(id)") { (e: GameEngine) -> SaleSummary? in SaleSummary.make(e, companyID: id) }) ?? nil
    }

    @ViewBuilder private var sellButtons: some View {
        NavigationLink {
            CompanySalePage(companyID: company.id).environment(store)
        } label: {
            Text("Sell company")
        }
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
            .mbSheet(isPresented: $publicOpen, detent: .fit) { CompanySellSheet(companyID: company.id).environment(store) }
        }
    }
}

struct CompanySalePage: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    @State private var publicOpen = false

    private var summary: SaleSummary? {
        let id: Int = companyID
        return (store.summary("sale.\(id)") { (e: GameEngine) -> SaleSummary? in SaleSummary.make(e, companyID: id) }) ?? nil
    }

    var body: some View {
        MBTaskPage(title: "Sell", subtitle: store.engine?.state.company(companyID)?.name ?? "") {
            if let e = store.engine, let co = e.state.company(companyID), let s = summary {
                content(e, co, s)
            } else {
                Text("This company cannot be sold now.").mbText(.body, color: MB.inkSoft)
            }
        }
        .modifier(CompanyColours(companyID: companyID))
        .mbSheet(isPresented: $publicOpen, detent: .fit) { CompanySellSheet(companyID: companyID).environment(store) }
    }

    private func content(_ e: GameEngine, _ co: Company, _ s: SaleSummary) -> some View {
        let cur: Currency = e.currency(for: co)
        let low: String = Figures.percent(ServerBusinessListing.lowestShare, decimals: 0)
        let high: String = Figures.percent(ServerBusinessListing.highestShare, decimals: 0)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            CompanyPageHero(engine: e, company: co)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Worth about \(cur.amount(s.value))").mbText(.momentTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Text("Only real buyers. Prices stay between \(low) and \(high) of the value.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if s.ownership < 99.99 {
                    Text("Your \(Figures.percentPoints(s.ownership, decimals: 0)) is worth about \(cur.amount(s.yourPartWorth)).").mbText(.caption, color: MB.inkSoft)
                }
            }
            if let worth = s.worth { CompanyWorthRow(worth: worth, currency: cur) }
            if s.isListedPublic {
                PublicCompanyCard(engine: e, company: co)
            } else if s.isListedInMarketplace {
                Text("For sale in Marketplace. Bids arrive there.").mbText(.body, color: MB.inkSoft)
                Button("Open Marketplace") { MBHaptics.play(.tick); store.openApp(.marketplace) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("sell-open-marketplace")
            } else {
                MBRowStack {
                    MBRow(title: "Your team", subtitle: "A buyer can promise to keep them 90 days", leading: { MBIconView(.team, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
                    MBRow(title: "Money is held safely", subtitle: "A bid is held until you answer", leading: { MBIconView(.lock, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
                }
                TradeListingEditor(target: .business(co.id), listed: {}, heading: false)
                Button("Go public") { MBHaptics.play(.tick); publicOpen = true }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("sell-page-public")
            }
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
                            MBRow(title: row.name, subtitle: "Level \(row.level), \(Figures.counted(row.daysLeft, "day", "days")) left" + (row.keepsTeam ? ", team stays" : ""),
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
                NavigationLink {
                    CompanyDealPage(key: key, offerID: bid.id, name: bid.name).environment(store)
                } label: {
                    Text("Deal with \(bid.name)")
                }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("sell-accept")
            }
        }
    }

    private func kept(_ e: GameEngine, _ listing: ServerMyListing, _ bid: ServerBid) -> Double? {
        guard let id = e.companyID(forListingKey: listing.key) else { return nil }
        let percent: Int? = listing.share >= 1 ? nil : Int(saturating: (listing.share * 100).rounded())
        return e.businessSaleQuote(companyID: id, percent: percent, price: bid.price)?.youKeepAfterTax
    }
}

struct CompanyDealPage: View {
    @Environment(\.dismiss) private var dismiss
    var key: String
    var offerID: String
    var name: String

    var body: some View {
        MBTaskPage(title: "Deal with \(name)") {
            CompanyDealScreen(key: key, offerID: offerID, onClose: { dismiss() })
                .padding(.horizontal, -MB.Space.page)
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
    @State private var keepsTeam = false
    @State private var refusal: String?
    @State private var sending = false
    @State private var signing = false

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
        let rounds: Int? = offer.myBid?.roundsLeft
        let blocked: String? = rounds == 0 ? "No price rounds left." : e.businessBidProblem(offer, price: amount)
        return VStack(spacing: MB.Space.s) {
            if let mine = offer.myBid, mine.counter > 0 {
                Text("Seller asks \(store.amount(mine.counter))" + (mine.counterKeepsTeam ? " and the team stays 90 days" : "")).mbText(.cardTitle).multilineTextAlignment(.center)
                Button("Accept \(store.amount(mine.counter))") { MBHaptics.play(.tick); signing = true }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(sending || e.businessBidProblem(offer, price: mine.counter) != nil)
                    .accessibilityIdentifier("mk-counter-accept")
            }
            HStack(spacing: MB.Space.m) {
                MBRoundButton(icon: .minus, label: "Lower bid", size: 44) { price = max(low, amount - step) }
                Text(store.amount(amount)).mbText(.cardFigure).monospacedDigit().frame(maxWidth: .infinity)
                MBRoundButton(icon: .plus, label: "Raise bid", size: 44) { price = min(high, amount + step) }
            }
            if offer.isWhole {
                MBRow(title: "Team stays 90 days") { MBSwitch(isOn: $keepsTeam, label: "Team stays 90 days").accessibilityIdentifier("mk-keep-team") }
            }
            Text("Held until answered: \(store.amount(amount + tax)) with transfer tax.").mbText(.caption, color: MB.inkSoft)
            if let rounds, rounds > 0 { Text("\(Figures.counted(rounds, "price round", "price rounds")) left").mbText(.caption, color: MB.inkSoft) }
            if let why = refusal ?? blocked { Text(why).mbText(.caption, color: MB.caution).multilineTextAlignment(.center).accessibilityIdentifier("mk-refusal") }
            MBConfirmButton(title: offer.myBid == nil ? "Bid \(store.amount(amount))" : "Change bid to \(store.amount(amount))", doneTitle: "Bid placed", identifier: "mk-bid",
                            awaits: true, action: { await bid(amount, keepsTeam: keepsTeam) })
                .disabled(blocked != nil || sending)
            if let mine = offer.myBid {
                Button("Withdraw my bid of \(store.amount(mine.price))") { withdraw(mine.id) }
                    .buttonStyle(MBQuietButtonStyle(role: .cancel))
                    .frame(minHeight: 44)
                    .disabled(sending)
                    .accessibilityIdentifier("mk-bid-withdraw")
            }
        }
        .onAppear { keepsTeam = offer.myBid?.keepsTeam ?? false }
        .modifier(MBPopupModifier(key: "mk-counter-sign", priority: .confirm, active: signing,
                                  draw: .drawer(title: "", detent: .fit, bleed: false, paper: false),
                                  onClose: { signing = false }, onDismiss: nil, card: { signCard(offer) }))
    }

    @ViewBuilder private func signCard(_ offer: ServerBusinessListing) -> some View {
        if let mine = offer.myBid, mine.counter > 0 {
            SignPopup(title: "Buy \(offer.name)", to: offer.sellerName,
                      note: mine.counterKeepsTeam ? "You keep the whole team for 90 days. The sale is final." : "The sale is final once you sign.",
                      fee: store.amount(mine.counter * offer.transferTaxRate), wait: "at once", button: "Sign and buy", closesFirst: false,
                      onSend: { signing = false; Task { @MainActor in _ = await bid(mine.counter, keepsTeam: mine.counterKeepsTeam) } },
                      onClose: { signing = false })
        }
    }

    @MainActor private func bid(_ amount: Double, keepsTeam: Bool) async -> Bool {
        sending = true
        let why: String? = await PlayerMarketGateway.shared.bidOnBusiness(store: store, listingID: listingID, price: amount, keepsTeam: keepsTeam)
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
