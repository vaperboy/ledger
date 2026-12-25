import SwiftUI
import Simulation

struct LookListingPage: View {
    let id: String
    let done: () -> Void
    @Environment(GameStore.self) private var store
    private let model = LookMarketModel.shared
    private let session = StoreSession.shared
    @State private var amount: Double = 0
    @State private var pending: PendingAction?

    init(id: String, done: @escaping () -> Void) {
        self.id = id
        self.done = done
    }

    var body: some View {
        Group {
            if let l = model.listing(id) {
                page(l)
            } else {
                MBEmptyState.nothingFound(title: "This look is no longer for sale.", actionTitle: "Back", action: done)
            }
        }
        .task {
            model.clearProblem()
            await model.refresh()
            if let look = model.listing(id)?.look { await model.loadPrice(look) }
        }
        .mbLive(topics: [.auctions], screen: .auctions) { await model.refresh() }
        .mbConfirm($pending)
        .accessibilityIdentifier("look-listing-page")
    }

    private func page(_ l: LookListing) -> some View {
        let live: Bool = l.isLive(at: model.now)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            LookHero(look: l.look)
                .overlay(alignment: .topLeading) { MBPhotoTag(text: LookMarketWords.rarity(l.look).title).padding(MB.Space.m) }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(LookMarketWords.title(l.look)).marketSerif(24).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(l.mine ? "Your listing" : "Sold by " + model.name(l.seller)).mbText(.body, color: MB.inkSoft)
            }
            HStack(alignment: .bottom, spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(priceLabel(l)).mbText(.caption, color: MB.inkSoft)
                    Text(StoreText.gold(l.price)).mbText(.heroFigure).lineLimit(1).minimumScaleFactor(0.5)
                }
                Spacer(minLength: MB.Space.s)
                if live && l.isAuction { AuctionClock(endsAt: l.endsAt, role: .cardFigure) }
                if !live { Text(LookMineSection.standing(l).text).mbText(.name) }
            }
            .mbWell()
            LookPriceCard(read: model.prices[l.look], yours: nil)
            if l.isAuction {
                AuctionLadder(rungs: rungs(l), meID: model.read?.me ?? "", currency: nil, startText: StoreText.gold(l.start), amountText: { (v: Double) -> String in StoreText.gold(Int(v)) }).equatable()
            }
            if let why = model.problem { Text(why).mbText(.body, color: MB.loss).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("look-problem") }
            if live { actions(l) }
        }
    }

    private func priceLabel(_ l: LookListing) -> String {
        if l.status == "sold" { return "Sold for" }
        if !l.isAuction { return "Price" }
        return l.bids == 0 ? "Starting bid" : "Current bid"
    }

    private func rungs(_ l: LookListing) -> [AuctionRung] {
        let me: String = model.read?.me ?? ""
        return l.ladder.enumerated().map { (i: Int, b: LookListing.Bid) -> AuctionRung in
            AuctionRung(id: b.bidder + String(b.at), name: b.bidder == me ? "You" : model.name(b.bidder), amount: Double(b.amount), isMe: b.bidder == me, isTop: i == 0, ago: AuctionLook.ago(model.now - b.at))
        }
    }

    @ViewBuilder private func actions(_ l: LookListing) -> some View {
        if l.mine {
            if l.bids == 0 {
                MBConfirmButton(title: "Take it back", doneTitle: "Taken back", tone: .danger, identifier: "look-cancel", awaits: true, action: { await takeBack(l) })
            } else {
                Text("It has bids, so it runs to the end.").mbText(.caption, color: MB.inkSoft)
            }
        } else if SeasonModel.shared.owns(l.look) {
            Text("You already have this look.").mbText(.body, color: MB.inkSoft).accessibilityIdentifier("look-owned")
        } else if l.isAuction {
            bidding(l)
        } else {
            let short: Int = max(0, l.price - session.available)
            Button("Buy for \(StoreText.gold(l.price))") { askBuy(l) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .environment(\.mbButtonLoading, model.busy)
                .disabled(model.busy || short > 0)
                .mbBlockedReason(short > 0 ? "You are \(StoreText.gold(short)) short." : nil)
                .accessibilityIdentifier("look-buy")
        }
    }

    @ViewBuilder private func bidding(_ l: LookListing) -> some View {
        let minimum: Int = l.minimum ?? l.start
        let top: Int = max(minimum, l.maximum ?? minimum)
        let offered: Int = min(max(Int(amount), minimum), top)
        let short: Int = max(0, offered - session.available)
        if l.leading {
            Text("You lead. \(StoreText.gold(l.price)) is held and is free again if you are outbid.").mbText(.body, color: MB.gain).fixedSize(horizontal: false, vertical: true)
        } else if l.bids > 0 && minimum <= l.price || minimum > (l.maximum ?? Int.max) {
            Text("The highest bid allowed for this look has been placed.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        } else {
            HStack {
                Text("Your bid").mbText(.caption, color: MB.inkSoft)
                Spacer()
                MBStepper(value: Binding<Double>(get: { Double(offered) }, set: { (v: Double) in amount = v }), range: Double(minimum)...Double(top), step: 1, label: "Bid in gold").disabled(model.busy)
            }
            Text("Lowest bid now: \(StoreText.gold(minimum)). A bid in the last two minutes adds 15 seconds.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Button("Bid \(StoreText.gold(offered))") { askBid(l, offered) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .environment(\.mbButtonLoading, model.busy)
                .disabled(model.busy || short > 0)
                .mbBlockedReason(short > 0 ? "You are \(StoreText.gold(short)) short." : nil)
                .accessibilityIdentifier("look-bid")
        }
    }

    private func askBuy(_ l: LookListing) {
        pending = PendingAction(title: "Buy the \(LookMarketWords.title(l.look))?", message: "It is yours to use right away.", button: "Buy", alwaysAsk: true, goldPrice: l.price, run: {
            Task {
                guard await model.buy(l) else { return }
                celebrate("The \(LookMarketWords.title(l.look)) is yours.")
                done()
            }
        })
    }

    private func askBid(_ l: LookListing, _ offered: Int) {
        pending = PendingAction(title: "Bid on the \(LookMarketWords.title(l.look))?", message: "The gold is held until the auction ends or someone outbids you.", button: "Bid", alwaysAsk: true, goldPrice: offered, run: {
            Task { if await model.bid(l, amount: offered) { celebrate("You lead the auction.") } }
        })
    }

    private func celebrate(_ text: String) {
        MBHaptics.play(.sealThud)
        store.show(text, tone: "good")
    }

    @MainActor private func takeBack(_ l: LookListing) async -> Bool {
        guard await model.cancel(l.id) else { return false }
        store.show("The \(LookMarketWords.title(l.look)) is back with you.", tone: "good")
        return true
    }
}
