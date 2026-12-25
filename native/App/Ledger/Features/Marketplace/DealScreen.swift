import SwiftUI
import GameCore
import Countries
import Simulation

struct DealSides: View {
    var other: String
    var online: Bool?
    var gapText: String
    var fraction: Double
    var leftLabel: String
    var left: String
    var rightLabel: String
    var right: String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.s) {
                PlayerFace(identity: PlayerIdentity(id: other, name: other, isYou: false,
                                                    face: .seeded(colour: AvatarCatalog.colour(for: other), seed: ArtLibrary.initials(other), look: nil)), size: 44)
                Text("Deal with \(other)").mbText(.name)
                Spacer(minLength: 0)
                if let online { MBStatusPill(text: online ? "Online" : "Offline", state: online ? .live : .closed) }
            }
            Text(gapText).mbText(.cardTitle).accessibilityAddTraits(.isHeader)
            MBProgressBar(fraction: fraction, height: 8).accessibilityHidden(true)
            HStack(alignment: .top, spacing: MB.Space.m) {
                side(leftLabel, left)
                side(rightLabel, right)
            }
        }
    }

    private func side(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            Text(value).mbText(.cardFigure).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct CompanyDealScreen: View {
    var key: String
    var offerID: String
    var onClose: () -> Void
    @Environment(GameStore.self) private var store
    @State private var counter: Double = 0
    @State private var countering = false
    @State private var signing = false
    @State private var sending = false
    @State private var refusal: String?

    var body: some View {
        if let e = store.engine, let listing = e.myServerListings.first(where: { $0.key == key && $0.status == "open" }), let bid = listing.bids.first(where: { $0.id == offerID }) {
            content(e, listing, bid)
        } else {
            MBEmptyState.nothingFound(title: "This deal is closed.", actionTitle: "Back", action: onClose)
        }
    }

    private func content(_ e: GameEngine, _ listing: ServerMyListing, _ bid: ServerBid) -> some View {
        let ask: Double = bid.counter > 0 ? bid.counter : listing.ask
        let gap: Double = max(0, ask - bid.price)
        let high: Double = (listing.value * ServerBusinessListing.highestShare).rounded(.down)
        let whole: Bool = listing.share >= 1
        let counterProblem: String? = counter > bid.price && counter <= high ? nil : "Name a price between \(store.amount(bid.price)) and \(store.amount(high))."
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            DealSides(other: bid.name, online: nil, gapText: gap < 0.005 ? "You agree on \(store.amount(bid.price))" : "You are \(store.amount(gap)) apart",
                      fraction: ask > 0 ? min(1, bid.price / ask) : 0, leftLabel: "They offer", left: store.amount(bid.price), rightLabel: "You ask", right: store.amount(ask))
            MBRowStack(inset: 0) {
                if whole {
                    MBRow(title: "Team stays 90 days", subtitle: "The buyer cannot lay them off before then") {
                        MBStatusPill(text: "Included", state: .ok)
                    }
                }
                MBRow(title: "Pay on signing", subtitle: "Their money is already held") { MBStatusPill(text: "Agreed", state: .ok) }
                if listing.worth.debts > 0 { MBRow(title: "Debts go with it") { Text(store.amount(listing.worth.debts)).mbText(.rowFigure) } }
            }
            Button("Accept \(store.amount(bid.price))") { MBHaptics.play(.tick); signing = true }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(sending)
                .accessibilityIdentifier("deal-accept")
            if countering {
                MarketPriceField(symbol: e.homeCurrency.country.currencySymbol, value: $counter)
                if let counterProblem { Text(counterProblem).mbText(.caption, color: MB.inkSoft) }
                Button("Send price") { send(bid) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .disabled(sending || counterProblem != nil)
                    .accessibilityIdentifier("deal-counter-send")
            } else {
                HStack(spacing: MB.Space.s) {
                    if bid.roundsLeft > 0 {
                        Button("Name a price") {
                            counter = min(high, max(bid.price, ((bid.price + listing.ask) / 2).rounded()))
                            countering = true
                        }
                        .buttonStyle(MBQuietButtonStyle())
                        .accessibilityIdentifier("deal-counter")
                    }
                    Button("Refuse bid") { answer(bid, accept: false) }
                        .buttonStyle(MBQuietButtonStyle(role: .cancel))
                        .accessibilityIdentifier("sell-refuse")
                }
                .frame(minHeight: 44)
                .disabled(sending)
            }
            Text("\(Figures.counted(bid.roundsLeft, "price round", "price rounds")) left").mbText(.caption, color: MB.inkSoft)
            if let refusal { Text(refusal).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(MB.Space.page)
        .navigationDestination(isPresented: $signing) {
            PaperSignPage(title: "Sale contract", heading: "Sell \(listing.name)") {
                SignPopup(title: "Sell \(listing.name)", to: bid.name, note: "Staff, stock, equipment, leases, loans and unpaid tax go with it. The buyer cannot lay the team off for 90 days.",
                          fee: store.amount(bid.price * listing.feeRate), wait: "at once", button: "Sign and sell", closesFirst: false,
                          onSend: { signing = false; answer(bid, accept: true) }, onClose: { signing = false })
            }
            .environment(store)
        }
        .accessibilityIdentifier("company-deal-screen")
    }

    private func send(_ bid: ServerBid) {
        let price: Double = counter
        run("Price sent to \(bid.name).") { await PlayerMarketGateway.shared.counterBid(store: store, offerID: bid.id, price: price, keepsTeam: true) }
        countering = false
    }

    private func answer(_ bid: ServerBid, accept: Bool) {
        run(accept ? "Sold to \(bid.name)." : "Bid refused.") { await PlayerMarketGateway.shared.answerBid(store: store, offerID: bid.id, accept: accept) }
    }

    private func run(_ success: String, _ work: @escaping () async -> String?) {
        guard !sending else { return }
        sending = true
        Task { @MainActor in
            let why: String? = await work()
            sending = false
            refusal = why
            if why == nil {
                MBHaptics.play(.sealThud)
                store.show(success, tone: "good")
            } else {
                MBHaptics.play(.refuse)
            }
        }
    }
}
