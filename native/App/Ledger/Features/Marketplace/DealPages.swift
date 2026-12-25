import SwiftUI
import GameCore
import Countries
import PlayerMarket
import Simulation

enum DealWords {
    static func needsAnswer(_ d: MarketDeal) -> Bool {
        d.isBuyer ? d.status == "discussing" : d.status == "pending"
    }

    static func headline(_ waiting: Int) -> String {
        if waiting == 0 { return "Nothing needs your answer" }
        return waiting == 1 ? "1 deal needs your answer" : "\(waiting) deals need your answer"
    }

    static func status(_ d: MarketDeal) -> (text: String, color: Color) {
        switch d.status {
        case "accepted": return ("Accepted", MB.gain)
        case "declined", "withdrawn": return ("Declined", MB.inkSoft)
        case "expired": return ("Expired", MB.inkSoft)
        case "discussing": return d.isBuyer ? ("Price offered", MB.caution) : ("Waiting", MB.inkSoft)
        default: return d.isBuyer ? ("Waiting", MB.inkSoft) : ("Price offered", MB.caution)
        }
    }

    static func watch(_ title: String) -> String { "See the " + title.lowercased() }

    static func ordered(_ deals: [MarketDeal]) -> [MarketDeal] {
        deals.filter(needsAnswer) + deals.filter { (d: MarketDeal) -> Bool in !needsAnswer(d) }
    }
}

struct MarketDealsView: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.mbPalette) private var palette
    @ObservedObject var model: PlayerMarketModel
    var open: (MarketDeal, Bool) -> Void
    var seeForSale: () -> Void
    var seeOwned: () -> Void
    var seeListing: (String) -> Void
    @State private var chosen: String?

    private var incoming: [MarketDeal] { DealWords.ordered(model.state.incoming) }
    private var outgoing: [MarketDeal] { DealWords.ordered(model.state.outgoing) }
    private var openID: String { chosen ?? (incoming + outgoing).first(where: DealWords.needsAnswer)?.id ?? "" }

    var body: some View {
        MBScroll {
            if model.state.incoming.isEmpty && model.state.outgoing.isEmpty {
                MarketPageTitle(title: "No deals yet", line: "Ask to buy something, or list something to sell. The answers come here.")
                Button("See what is for sale", action: seeForSale)
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
            } else {
                MarketPageTitle(title: DealWords.headline((incoming + outgoing).filter(DealWords.needsAnswer).count))
                if !incoming.isEmpty {
                    Text("Wants to buy from you").marketType(14, 700, MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(incoming) { (d: MarketDeal) in entry(d) }
                }
                if !outgoing.isEmpty {
                    Text("Your requests").marketType(14, 700, MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(outgoing) { (d: MarketDeal) in entry(d) }
                }
            }
        }
        .refreshable { await model.refresh(online) }
        .mbLive(topics: [.market], screen: .marketOrExchange) { await model.refresh(online) }
        .task { if let me = online.accountID { ChatUnreadCounts.shared.start(accountID: me) } }
        .onChange(of: model.state.incoming.map(\.id)) { (old: [String], new: [String]) in
            guard !old.isEmpty || model.loaded, !Set(new).subtracting(old).isEmpty else { return }
            MBHaptics.play(.tick)
            MBSound.play(.toast)
        }
        .accessibilityIdentifier("mk-deals")
    }

    private func shown(_ d: MarketDeal) -> String { store.dealMoney(d.finalPrice ?? d.specialPrice ?? d.price, code: d.currency) }

    private func thumb(_ d: MarketDeal, _ size: CGFloat) -> some View {
        MarketThumb(source: MarketPictures.deal(d, listings: model.listings), icon: .cart, width: size, height: size)
    }

    private func entry(_ d: MarketDeal) -> some View {
        Group {
            if d.id == openID { card(d) } else { row(d) }
        }
        .mbPending(model.sending.contains(d.id))
        .mbLivePulse(!d.isBuyer && d.status == "pending")
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(d.isBuyer ? "mk-outgoing-\(d.id)" : "mk-incoming-\(d.id)")
    }

    private func row(_ d: MarketDeal) -> some View {
        let status = DealWords.status(d)
        return VStack(spacing: 0) {
            Button {
                MBHaptics.play(.tick)
                withAnimation(MBMotion.enter) { chosen = d.id }
            } label: {
                HStack(spacing: MB.Space.m) {
                    thumb(d, 50)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(d.title).marketType(15, 600).lineLimit(2)
                        Text(d.otherName).marketType(13, 400, MB.inkSoft).lineLimit(1)
                    }
                    Spacer(minLength: MB.Space.s)
                    VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                        Text(shown(d)).marketType(15, 700).lineLimit(1).minimumScaleFactor(0.6)
                        Text(status.text).marketType(13, 700, status.color)
                    }
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint).rotationEffect(.degrees(90))
                }
                .padding(.vertical, MB.Space.xs)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(MBRowButtonStyle())
            MBHairline()
        }
    }

    private func card(_ d: MarketDeal) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Button { open(d, false) } label: { head(d) }
                .buttonStyle(MBPressStyle())
                .accessibilityHint("Opens the deal")
            if let line = sentence(d) {
                Text(line).marketType(13, 400, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            actions(d)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func head(_ d: MarketDeal) -> some View {
        HStack(alignment: .center, spacing: MB.Space.m) {
            thumb(d, 90)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                HStack(spacing: MB.Space.xs) {
                    PlayerFace(identity: PlayerFaceName(id: d.otherID, name: d.otherName, colour: nil).identity, size: 22)
                    Text(d.otherName + (d.otherOnline ? ", online" : ", offline")).marketType(14, 600).lineLimit(1).minimumScaleFactor(0.7)
                }
                Text(shown(d)).marketSerif(22).lineLimit(1).minimumScaleFactor(0.6)
                Text(under(d)).marketType(13, 400, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func under(_ d: MarketDeal) -> String {
        if !d.isBuyer && d.status == "pending" { return d.title + ". You ask " + store.dealMoney(d.listingPrice, code: d.currency) }
        if d.isBuyer && d.status == "discussing" { return d.title + ". " + store.unitPrice(store.dealShare(d).held) + " is held" }
        return d.title + ". " + DealWords.status(d).text
    }

    private func sentence(_ d: MarketDeal) -> String? {
        let first: String = PlayerTradeWords.first(d.otherName)
        switch d.status {
        case "pending": return d.isBuyer ? first + " has " + RealTimeWords.daysLeft(PlayerTradeWords.toAnswer(d, now: Date().timeIntervalSince1970)) + " to answer." : nil
        case "discussing": return d.isBuyer ? nil : first + " has your price."
        case "accepted": return d.isBuyer ? "It is yours, and with your things." : "Sold to " + d.otherName + "."
        case "declined", "withdrawn", "expired": return d.isBuyer ? "You got your " + store.dealMoney(d.price, code: d.currency) + " back." : "It is closed."
        default: return nil
        }
    }

    private func talk(_ d: MarketDeal) -> some View {
        Button("Talk to " + PlayerTradeWords.first(d.otherName)) { open(d, false) }
            .buttonStyle(MBSecondaryButtonStyle(size: .large))
            .overlay(alignment: .topTrailing) {
                let n: Int = ChatUnreadCounts.shared.count(.deal(d.id))
                if n > 0 { MBBadge(count: n).allowsHitTesting(false) }
            }
    }

    @ViewBuilder private func actions(_ d: MarketDeal) -> some View {
        if !d.isBuyer && d.status == "pending" {
            Button("Accept") { open(d, true) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(model.busy)
            HStack(spacing: MB.Space.s) {
                Button("Discuss") { open(d, false) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                Button("Decline") { run("Declined.") { await model.respond(d, reply: .decline, price: nil, store: store, online: online) } }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .disabled(model.busy)
            }
        } else if d.isBuyer && d.status == "discussing" {
            PlayerAcceptButton(model: model, deal: d, identifier: "mk-deal-accept-\(d.id)") { (_: PlayerBoughtReceipt) in
                store.show(d.title + " is yours. It is with your things now.", tone: "good")
            }
            HStack(spacing: MB.Space.s) {
                talk(d)
                Button { run("Not buying it.") { await model.answer(d, accept: false, store: store, online: online) } } label: {
                    MarketBusyLabel(title: "No thanks", busy: model.busy)
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .disabled(model.busy)
            }
        } else {
            HStack(spacing: MB.Space.s) {
                talk(d)
                if d.isBuyer && d.status == "pending" {
                    Button { run("Request withdrawn. Your money is back.") { await model.withdraw(d, store: store, online: online) } } label: {
                        MarketBusyLabel(title: "Withdraw", busy: model.busy)
                    }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .disabled(model.busy)
                } else if d.isBuyer && d.status == "accepted" {
                    Button(DealWords.watch(d.title), action: seeOwned)
                        .buttonStyle(MBSecondaryButtonStyle(size: .large))
                } else if d.isBuyer && d.listingStatus == "active" {
                    Button("See the listing") { seeListing(d.listingID) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .large))
                }
            }
        }
    }

    private func run(_ success: String, _ work: @escaping () async -> MarketWrite) {
        Task { @MainActor in
            switch await work() {
            case .refused(let why):
                MBHaptics.play(.refuse)
                store.show(why, tone: "bad")
            case .done:
                store.show(success, tone: "n")
            case .answered:
                break
            }
        }
    }
}
