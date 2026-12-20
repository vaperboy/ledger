import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import PlayerMarket
import Simulation

enum MarketSeller {
    static func sellerFace(_ name: String) -> FaceKey {
        let hash: Int = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
        return FaceKey(sheet: .casual, cell: hash % FaceSheetID.casual.cellCount)
    }

    static func art(_ name: String) -> MBArtKey { .face(sellerFace(name).string) }
}

enum MarketPurchase {
    @MainActor static func buy(_ store: GameStore, listing: MarketListing, cur: Currency) async -> MarketActionResult {
        let r: MarketActionResult = await store.marketBuy(listing: listing)
        guard !r.isRefused else { return r }
        let dateText: String = store.engine.map { (e: GameEngine) -> String in BrandMoney.dateText(week: e.state.week, day: 0) } ?? ""
        MBReceiptCenter.shared.show(MBReceiptSummary(id: "mk." + listing.id, app: .marketplace, brand: "Marketplace",
                                                     lines: [MBReceiptLine(id: listing.id, name: listing.title, amount: listing.askingPrice)], total: listing.askingPrice,
                                                     totalCaption: "Paid to " + listing.sellerName, currencyCode: cur.country.currencyCode,
                                                     dateText: dateText, reference: "MK-" + listing.id, targetID: "mk-tab-sell"))
        return r
    }
}

struct MarketplaceListingPage: View {
    @Environment(GameStore.self) var store
    var listing: MarketListing
    var cur: Currency
    var companyID: Int
    var onBought: () -> Void
    @State private var refusal: String?

    private var yardLot: UsedCarLot? {
        guard let e = store.engine, let co = e.state.company(companyID), co.type == UsedCarDealer.tradeID else { return nil }
        let cat: MarketplaceApp.Filter = MarketplaceApp.category(listing.family)
        guard cat == .cars || cat == .vans else { return nil }
        return e.usedCarLot(companyID: companyID)
    }

    private var reason: String? {
        guard let lot = yardLot, lot.free == 0 else { return nil }
        return lot.spaces == 0 ? "These premises have no space for cars. You cannot buy this one." : "The lot is full. Sell a car before you buy this one."
    }

    var body: some View {
        let photo: ArtSource? = MarketPhoto.source(listing: listing)
        return MBScroll {
            BrandHero(source: photo, fallbackIcon: .cart)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                MBMoney(amount: listing.askingPrice, currency: cur, role: .heroFigure, kind: .cost, countsUp: true).mbStagger(0)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(listing.title).mbText(.screenTitle).fixedSize(horizontal: false, vertical: true)
                    Text("\(listing.sellerName) \u{00B7} \(listing.daysLeft) days left").mbText(.caption)
                }
                .mbStagger(1)
                VStack(spacing: MB.Space.xs) {
                    MBRow(title: listing.kind == .goods ? "Quantity" : "Available") { Text("\(listing.quantity)").mbText(.rowFigure) }
                    MBRow(title: "Price each") { Text(MBMoneyFormat.price(listing.unitPrice, cur).text).mbText(.rowFigure) }
                    MBRow(title: "Market price") { Text(MBMoneyFormat.price(listing.referencePrice, cur).text).mbText(.rowFigure) }
                    MBRow(title: "Usual range") { Text(MBMoneyFormat.price(listing.lowestPrice, cur).text + " to " + MBMoneyFormat.price(listing.highestPrice, cur).text).mbText(.rowFigure) }
                }
                .padding(.vertical, MB.Space.s)
                .mbCard()
                .accessibilityIdentifier("mk-prices")
                .mbStagger(2)
                if let lot = yardLot {
                    VStack(spacing: MB.Space.xs) {
                        MBRow(title: "Spaces used") { Text("\(lot.used) of \(lot.spaces)").mbText(.rowFigure) }
                        MBRow(title: "Free spaces") { Text("\(lot.free)").mbText(.rowFigure, color: lot.free == 0 ? MB.caution : MB.ink) }
                    }
                    .padding(.vertical, MB.Space.s)
                    .mbCard()
                    .accessibilityIdentifier("mk-lot")
                    .mbStagger(3)
                }
            }
            .padding(.horizontal, MB.Space.page)
        }
        .accessibilityIdentifier("mk-listing")
        .safeAreaInset(edge: .bottom, spacing: 0) { buyBar }
    }

    private func buy() {
        refusal = nil
        Task {
            let r: MarketActionResult = await MarketPurchase.buy(store, listing: listing, cur: cur)
            if case .refused(let why) = r {
                MBHaptics.play(.refuse)
                refusal = why
                return
            }
            onBought()
        }
    }

    private func buyOnTerms(_ payment: MachinePayment) {
        refusal = nil
        let r: MarketActionResult = store.marketBuyMachine(listing: listing, payment: payment)
        if case .refused(let why) = r {
            MBHaptics.play(.refuse)
            refusal = why
            return
        }
        MBHaptics.play(.outcomeGood)
        onBought()
    }

    @ViewBuilder private func termsButtons(_ quote: MachineQuote) -> some View {
        HStack(spacing: MB.Space.s) {
            Button("Finance \u{00B7} " + cur.compact(quote.downPayment) + " now") { buyOnTerms(.finance) }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .disabled(quote.financeRefusal != nil)
                .accessibilityIdentifier("mk-finance")
            Button("Lease \u{00B7} " + cur.compact(quote.leaseMonthly) + " a month") { buyOnTerms(.lease) }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .disabled(quote.leaseRefusal != nil)
                .accessibilityIdentifier("mk-lease")
        }
        Text("Finance: " + cur.compact(quote.financeMonthly) + " a month for \(quote.termMonths) months, secured on the machine. Lease: \(quote.termMonths) months, buy it out for " + cur.compact(quote.buyout) + ".")
            .mbText(.micro, color: MB.inkFaint)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var buyBar: some View {
        let why: String? = reason
        return VStack(spacing: MB.Space.s) {
            if let refusal {
                Text(refusal)
                    .mbText(.caption, color: MB.caution)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("mk-refusal")
            }
            MBConfirmButton(title: "Buy \u{00B7} " + cur.compact(listing.askingPrice), doneTitle: "Bought", identifier: "mk-buy", action: buy)
                .disabled(why != nil)
                .guarded(why, store: store)
            if why == nil, let quote = store.machineQuote(listing: listing) { termsButtons(quote) }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.m)
        .background(MB.ground)
    }
}

private extension View {
    func guarded(_ why: String?, store: GameStore) -> some View {
        overlay {
            if let why {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        MBSound.play(.refuse)
                        store.show(why, tone: "warn")
                    }
            }
        }
    }
}
