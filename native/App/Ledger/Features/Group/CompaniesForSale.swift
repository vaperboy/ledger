import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct CompaniesForSaleSummary: ScreenSummary {
    struct Item: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var tradeID: String
        var tradeName: String
        var place: String
        var owner: String
        var isFriend: Bool
        var linked: Bool
        var offered: Bool
        var share: Double
        var isStake: Bool
        var ask: Double
        var yearlyRevenue: Double
        var yearlyProfit: Double
        var staff: Int
        var daysLeft: Int
    }

    var items: [Item]

    @MainActor static func make(_ e: GameEngine, deals: PlayerDealsStore) -> CompaniesForSaleSummary {
        let today: Int = PlayerDeals.today(e.state)
        let items: [Item] = deals.companyOffers(e).map { (l: PlayerDeals.CompanyListing) -> Item in
            Item(id: l.id, name: l.companyName, tradeID: l.tradeID, tradeName: e.data.catalog[l.tradeID]?.name ?? l.tradeID,
                 place: e.data.countries.city(l.cityID, preferring: l.countryCode)?.city.name ?? "", owner: l.ownerName, isFriend: l.isFriend,
                 linked: deals.service.buyerLinkKeys.contains(l.linkKey), offered: deals.service.offeredListings.contains(l.id),
                 share: l.share, isStake: l.isStake, ask: l.askPrice, yearlyRevenue: l.yearlyRevenue, yearlyProfit: l.yearlyProfit, staff: l.staff,
                 daysLeft: max(1, l.expiresDay - today + 1))
        }
        return CompaniesForSaleSummary(items: items)
    }
}

struct CompanyForSalePick: Identifiable, Equatable {
    var id: String
}

struct CompaniesForSaleView: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var deals: PlayerDealsStore = PlayerDealsStore.shared
    @State private var picked: CompanyForSalePick?
    @State private var opened: (deal: String, name: String)?

    private var summary: CompaniesForSaleSummary? {
        let shared: PlayerDealsStore = deals
        return store.summary("companiesForSale.\(shared.revision)") { (e: GameEngine) -> CompaniesForSaleSummary in
            MainActor.assumeIsolated { CompaniesForSaleSummary.make(e, deals: shared) }
        }
    }

    var body: some View {
        MBScroll {
            if let e = store.engine, let s = summary {
                if s.items.isEmpty {
                    MBEmptyState.nothingYet(title: "No player is selling a company or a stake right now. Listings appear here when they go up.")
                        .accessibilityIdentifier("company-market-empty")
                }
                LazyVStack(spacing: MB.Space.s) {
                    ForEach(s.items) { (i: CompaniesForSaleSummary.Item) in card(e.homeCurrency, i) }
                }
            }
        }
        .task { deals.sync(store) }
        .mbSheet(item: $picked, onDismiss: {
            if let o = opened { store.push(.dealChat(o.deal, o.name), here: true); opened = nil }
        }) { (p: CompanyForSalePick) in
            CompanyOfferSheet(listingID: p.id, onSent: { (deal: String, name: String) in
                if !deal.isEmpty { opened = (deal, name) }
                picked = nil
            })
            .environment(store)
        }
        .mbScreen(title: "Companies for sale", showsBack: true)
    }

    private func figure(_ label: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(label).mbText(.micro, color: MB.inkFaint)
            Text(text).mbText(.smallFigure).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func card(_ cur: Currency, _ i: CompaniesForSaleSummary.Item) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                MBCrestWell(art: EmpireArt.trade(i.tradeID), size: .s44, label: i.name)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(i.name).mbText(.name).lineLimit(2)
                    Text([i.tradeName, i.place, "sold by \(i.owner)"].filter { !$0.isEmpty }.joined(separator: " \u{00B7} "))
                        .mbText(.caption, color: MB.inkSoft).lineLimit(2)
                }
                Spacer(minLength: 0)
                if i.isStake { MBStatusPill(text: NumberStyle.home.percent(i.share, decimals: 0) + " stake", state: .live) }
                else if i.isFriend { MBStatusPill(text: "Friend", state: .ok) }
            }
            HStack(alignment: .top) {
                figure("Asking", cur.short(i.ask))
                figure("Takings a year", cur.short(i.yearlyRevenue))
                figure("Profit a year", cur.short(i.yearlyProfit))
            }
            if i.linked {
                Text("Not available: linked account").mbText(.caption, color: MB.loss)
            } else if i.offered {
                Text("Your offer is with \(i.owner).").mbText(.caption, color: MB.inkSoft)
            } else {
                Button("Make an offer") { picked = CompanyForSalePick(id: i.id) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityIdentifier("company-offer-\(i.id)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("company-listing-\(i.id)")
    }
}

struct CompanyOfferSheet: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var deals: PlayerDealsStore = PlayerDealsStore.shared
    var listingID: String
    var onSent: (String, String) -> Void
    @State private var multiple: Double = 1
    @State private var sending = false
    @State private var message: String?

    private static let transferTax = 0.02

    private var listing: PlayerDeals.CompanyListing? {
        guard let e = store.engine else { return nil }
        return deals.companyOffers(e).first { (l: PlayerDeals.CompanyListing) -> Bool in l.id == listingID }
    }

    var body: some View {
        if let e = store.engine, let l = listing {
            content(e, l)
        } else {
            Text("This listing has closed.").mbText(.caption, color: MB.inkSoft)
                .mbSheetTitle("Make an offer")
        }
    }

    private func bounds(_ l: PlayerDeals.CompanyListing) -> ClosedRange<Double> {
        guard l.askPrice > 0, l.reportedValue > 0 else { return 0.8...1.1 }
        let lo: Double = 0.81 * l.reportedValue / l.askPrice
        return lo...max(lo + 0.01, 1.24 * l.reportedValue / l.askPrice)
    }

    private func price(_ l: PlayerDeals.CompanyListing) -> Double {
        let r: ClosedRange<Double> = bounds(l)
        return max(1, (l.askPrice * min(max(multiple, r.lowerBound), r.upperBound)).rounded())
    }

    private func line(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).mbText(.body, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Text(value).mbText(.bodyStrong).monospacedDigit()
        }
    }

    @ViewBuilder private func content(_ e: GameEngine, _ l: PlayerDeals.CompanyListing) -> some View {
        let cur: Currency = e.homeCurrency
        let offer: Double = price(l)
        let tax: Double = (offer * Self.transferTax).rounded()
        let plan: PlayerDeals.BuyPlan? = l.isStake ? nil : e.playerCompanyBuyPlan(l, price: offer)
        let need: Double = (plan?.cashNeeded ?? offer) + tax
        let cash: Double = e.liquidCash
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("\(e.data.catalog[l.tradeID]?.name ?? l.tradeID) \u{00B7} sold by \(l.ownerName)").mbText(.caption, color: MB.inkSoft)
            if l.isStake {
                line("Stake", NumberStyle.home.percent(l.share, decimals: 0))
            }
            line("Asking", cur.short(l.askPrice))
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Your offer").mbText(.micro, color: MB.inkFaint)
                Text(cur.short(offer)).mbText(.bigFigure).monospacedDigit()
                Text(NumberStyle.home.percent(offer / max(1, l.askPrice), decimals: 0) + " of what they ask").mbText(.caption, color: MB.inkSoft)
            }
            MBSlider(value: $multiple, range: bounds(l), step: 0.01, label: "Offer as a share of the asking price")
            if let plan {
                line("Set-up money for the new company", cur.short(plan.startupMoney))
                line("Merging suppliers and systems", cur.short(plan.integration))
            }
            line("Transfer tax", cur.short(tax))
            line("In all", cur.short(need))
            line("You have", cur.short(cash))
            Text(l.isStake ? "If \(l.ownerName) accepts, the stake is yours and the price leaves your cash."
                           : "If \(l.ownerName) accepts, the company opens as yours and the price leaves your cash.")
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if need > cash { Text("You are \(cur.short(need - cash)) short.").mbText(.caption, color: MB.loss) }
            if let message { Text(message).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetTitle(l.isStake ? "Offer for a stake in \(l.companyName)" : "Offer for \(l.companyName)")
        .mbSheetFooter {
            Button("Send offer") { send(l, offer) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .environment(\.mbButtonLoading, sending)
                .disabled(sending || need > cash)
                .accessibilityIdentifier("company-offer-send")
        }
        .onAppear { multiple = min(max(1, bounds(l).lowerBound), bounds(l).upperBound) }
    }

    private func send(_ l: PlayerDeals.CompanyListing, _ offer: Double) {
        guard !sending, let e = store.engine else { return }
        sending = true
        message = nil
        Task { @MainActor in
            defer { sending = false }
            do {
                let deal: String = try await deals.sendOffer(e, listing: l, price: offer)
                MBHaptics.play(.stamp)
                store.show("Offer sent to \(l.ownerName).", tone: "good")
                onSent(deal, l.ownerName)
            } catch {
                MBHaptics.play(.refuse)
                message = (error as? OnlineError)?.errorDescription ?? "The offer could not be sent. Check your connection and try again."
            }
        }
    }
}
