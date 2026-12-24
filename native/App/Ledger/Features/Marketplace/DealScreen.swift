import SwiftUI
import GameCore
import Countries
import Simulation

struct DealScreen: View {
    var dealID: String
    @ObservedObject var model: PlayerMarketModel
    var onClose: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var counter: Double = 0
    @State private var countering = false
    @State private var signing = false
    @State private var talking = false

    private var deal: MarketDeal? { (model.state.incoming + model.state.outgoing).first { $0.id == dealID } }

    var body: some View {
        if let d = deal {
            content(d)
        } else {
            MBEmptyState.nothingFound(title: "This deal is closed.", actionTitle: "Back", action: onClose)
        }
    }

    private func money(_ value: Double, _ d: MarketDeal) -> String { store.marketShort(value, code: d.currency) }

    private func content(_ d: MarketDeal) -> some View {
        let ask: Double = d.finalPrice ?? d.specialPrice ?? d.listingPrice
        let offer: Double = d.finalPrice ?? d.price
        let gap: Double = max(0, ask - offer)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            faces(d)
            Text(gap < 0.005 ? "You agree on \(money(ask, d))" : "You are \(money(gap, d)) apart").mbText(.cardTitle)
                .accessibilityAddTraits(.isHeader)
            MBProgressBar(fraction: ask > 0 ? min(1, offer / ask) : 0, height: 8)
                .accessibilityHidden(true)
            HStack(alignment: .top, spacing: MB.Space.m) {
                side(d.isBuyer ? "You offer" : "They offer", money(offer, d))
                side(d.isBuyer ? "They ask" : "You ask", money(ask, d))
            }
            MBRowStack(inset: 0) {
                MBRow(title: d.title, subtitle: "Listed at \(money(d.listingPrice, d))", leading: { MarketThumb(source: MarketPictures.deal(d, listings: model.listings), icon: .cart) }) { EmptyView() }
                MBRow(title: "Money", subtitle: "Held until there is an answer") { Text(money(offer, d)).mbText(.rowFigure) }
                if let special = d.specialPrice { MBRow(title: "Price just for this deal") { Text(money(special, d)).mbText(.rowFigure) } }
            }
            Button { talking = true } label: { Text("Chat with \(d.otherName)").frame(maxWidth: .infinity) }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("deal-open-chat")
            actions(d, ask: ask)
        }
        .padding(MB.Space.page)
        .mbSheet(isPresented: $talking, detent: .full) { DealChatHost(deal: d.id, otherName: d.otherName) }
        .mbSheet(isPresented: $signing, detent: .fit) {
            SignPopup(title: "Sell \(d.title)", to: d.otherName, note: "The sale is final once you sign.",
                      fee: money((store.engine?.marketFeeRate ?? 0) * d.price, d), wait: "at once", button: "Sign and sell", closesFirst: false,
                      onSend: { signing = false; run("Sold to \(d.otherName).") { await model.respond(d, reply: .accept, price: nil, store: store, online: online) } },
                      onClose: { signing = false })
        }
        .accessibilityIdentifier("deal-screen")
    }

    private func faces(_ d: MarketDeal) -> some View {
        HStack(spacing: MB.Space.s) {
            PlayerFace(identity: PlayerIdentity(id: d.otherName, name: d.otherName, isYou: false,
                                                face: .seeded(colour: AvatarCatalog.colour(for: d.otherName), seed: ArtLibrary.initials(d.otherName), look: nil)), size: 44)
            Text("Deal with \(d.otherName)").mbText(.name)
            Spacer(minLength: 0)
            MBStatusPill(text: d.otherOnline ? "Online" : "Offline", state: d.otherOnline ? .live : .closed)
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

    @ViewBuilder private func actions(_ d: MarketDeal, ask: Double) -> some View {
        if !d.isBuyer && d.status == "pending" {
            Button("Accept \(money(d.price, d))") { signing = true }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(model.busy)
                .accessibilityIdentifier("deal-accept")
            if countering {
                MarketPriceField(symbol: MBReceiptMoney.currency(d.currency, store)?.country.currencySymbol ?? "", value: $counter)
                Button("Send price") {
                    let price: Double = counter
                    countering = false
                    run("Price sent to \(d.otherName).") { await model.respond(d, reply: .discuss, price: price, store: store, online: online) }
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .marketBlocked(counter <= d.price || counter >= d.listingPrice ? "Name a price between their offer and yours." : nil, store: store)
            } else {
                HStack(spacing: MB.Space.s) {
                    Button("Name a price") {
                        counter = ((d.price + d.listingPrice) / 2).rounded()
                        countering = true
                    }
                    .buttonStyle(MBQuietButtonStyle())
                    Button("Decline") { run("Declined.") { await model.respond(d, reply: .decline, price: nil, store: store, online: online) } }
                        .buttonStyle(MBQuietButtonStyle(role: .cancel))
                }
                .frame(minHeight: 44)
                .disabled(model.busy)
            }
        } else if d.isBuyer && d.status == "discussing" {
            MarketAcceptBar(model: model, deal: d, identifier: "mk-deal-accept-\(d.id)")
            Button("No thanks") { run("Not buying it.") { await model.answer(d, accept: false, store: store, online: online) } }
                .buttonStyle(MBQuietButtonStyle(role: .cancel))
                .frame(minHeight: 44)
                .disabled(model.busy)
        } else if d.isBuyer && d.isOpen {
            Button("Withdraw offer") { run("Request withdrawn. Your money is back.") { await model.withdraw(d, store: store, online: online) } }
                .buttonStyle(MBQuietButtonStyle(role: .cancel))
                .frame(minHeight: 44)
                .disabled(model.busy)
        }
    }

    private func run(_ success: String, _ work: @escaping () async -> MarketWrite) {
        Task { @MainActor in
            switch await work() {
            case .refused(let why):
                MBHaptics.play(.refuse)
                store.show(why, tone: "bad")
            case .done:
                MBHaptics.play(.sealThud)
                store.show(success, tone: "good")
            case .answered:
                break
            }
        }
    }
}
