import SwiftUI
import GameCore
import Countries
import PlayerMarket
import Simulation

enum PlayerTradeWords {
    static func first(_ name: String) -> String {
        name.split(separator: " ").first.map(String.init) ?? name
    }

    static func facts(_ l: PlayerListing) -> [MBFact] {
        var facts: [MBFact] = [MBFact(value: ListingFormat.condition(of: l), label: "condition")]
        let age: Int = l.item["age"].int
        if age > 0 { facts.append(MBFact(value: age == 1 ? "1 year" : "\(age) years", label: "old")) }
        let km: Int = l.item["km"].int
        if km > 0 { facts.append(MBFact(value: km.whole + " km", label: "driven")) }
        return facts
    }

    static func detail(_ l: PlayerListing) -> [String] {
        let age: Int = l.item["age"].int
        let km: Int = l.item["km"].int
        let first: String = ListingFormat.condition(of: l) + (age > 0 ? ", " + TradeWords.age(age) : "")
        return [first, km > 0 ? km.whole + " km driven" : ""]
    }

    static func ago(_ at: Double, now: Double) -> String {
        let days: Int = max(0, Int((now - at) / PlayerDealClock.secondsPerDay))
        if days == 0 { return "today" }
        if days == 1 { return "yesterday" }
        return RealTimeWords.days(days) + " ago"
    }

    static func toAnswer(_ d: MarketDeal, now: Double) -> Int {
        PlayerDealClock.answerDaysLeft(askedAt: d.createdAt, now: now)
    }
}

extension GameStore {
    func dealAmount(_ v: Double, code: String) -> Double { engine.map { (e: GameEngine) -> Double in e.internalAmount(v, currency: code) } ?? v }

    func dealMoney(_ v: Double, code: String) -> String { unitPrice(dealAmount(v, code: code)) }

    func dealShare(_ d: MarketDeal) -> (held: Double, more: Double, total: Double) {
        let total: Double = dealAmount(d.specialPrice ?? d.price, code: d.currency)
        let held: Double = engine?.inventoryHeld(dealID: d.id) ?? 0
        return (min(held, total), max(0, total - held), total)
    }
}

struct PlayerFaceName: Equatable {
    var id: String
    var name: String
    var colour: Int?

    var identity: PlayerIdentity {
        PlayerIdentity(id: id, name: name, isYou: false, face: .seeded(colour: colour ?? AvatarCatalog.colour(for: name), seed: ArtLibrary.initials(name), look: nil))
    }
}

struct PlayerBoughtReceipt: Equatable {
    var title: String
    var seller: String
    var held: Double
    var paid: Double
    var total: Double
    var reference: String
}

struct PlayerReceiptPage: View {
    let receipt: PlayerBoughtReceipt
    var picture: ArtSource?
    var seeThings: () -> Void
    var done: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        MBScroll {
            MarketHero(source: picture, fallbackIcon: .cart)
            MarketPageTitle(title: "The " + receipt.title.lowercased() + " is yours", line: "It is with your things now.")
            VStack(alignment: .leading, spacing: 0) {
                MarketLines {
                    if receipt.held > 0 { MarketLine(label: "Held from your offer", value: store.unitPrice(receipt.held)) }
                    if receipt.held > 0 { MarketLine(label: "Paid now", value: store.unitPrice(receipt.paid)) }
                    MarketLine(label: "Paid to " + receipt.seller, value: store.unitPrice(receipt.total), strong: true)
                }
                Text(store.marketDate() + ". Receipt " + receipt.reference).marketType(12, 400, MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, MB.Space.s)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("mk-receipt")
        }
        .marketBottom {
            Button("See it in Things you own", action: seeThings)
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("mk-receipt-things")
            Button("Done", action: done)
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .accessibilityIdentifier("mk-receipt-done")
        }
    }
}

struct PlayerListingPage: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject var model: PlayerMarketModel
    let listing: PlayerListing
    var picture: ArtSource?
    var onClose: () -> Void
    var onOwned: () -> Void
    var onDeal: (MarketDeal) -> Void

    @State private var talking = false
    @State private var profile: MarketSellerPick?
    @State private var pending: PendingAction?
    @State private var receipt: PlayerBoughtReceipt?

    private var now: Double { Date().timeIntervalSince1970 }
    private var sellerFirst: String { PlayerTradeWords.first(listing.sellerName) }

    private var offer: MarketDeal? {
        model.state.incoming.first { (d: MarketDeal) -> Bool in d.listingID == listing.id && d.isOpen }
    }

    var body: some View {
        if let receipt {
            PlayerReceiptPage(receipt: receipt, picture: picture, seeThings: onOwned, done: onClose)
        } else if listing.status != "active" && !listing.mine && listing.openDeal == nil {
            gone
        } else {
            page
        }
    }

    private var gone: some View {
        MBScroll {
            MarketHero(source: picture, fallbackIcon: .cart)
                .saturation(0)
                .opacity(0.5)
            MarketPageTitle(title: "This listing is gone", line: "Someone else bought it, or it was taken down.")
            Button("See other listings", action: onClose)
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
        }
        .mbLivePulse(model.soldAway.contains(listing.id))
    }

    private var page: some View {
        MBScroll {
            MarketHero(source: picture, fallbackIcon: .cart)
                .overlay(alignment: .bottomTrailing) {
                    if listing.status == "sold" { MBPhotoTag(text: "Sold").padding(MB.Space.m) }
                }
            title
            MBFacts(facts: PlayerTradeWords.facts(listing))
                .accessibilityIdentifier("mk-prices")
            MBHairline()
            if listing.mine {
                if let offer { offerRow(offer) }
            } else {
                sellerRow
            }
            MBHairline()
            moneyLine
        }
        .accessibilityIdentifier("mk-player-listing")
        .marketBottom { buttons }
        .mbConfirm($pending)
        .marketReportable(listing.mine ? nil : ContentAuthor(kind: .player, ref: listing.sellerID, name: listing.sellerName, about: listing.title))
        .navigationDestination(item: $profile) { (p: MarketSellerPick) in
            PlayerProfileView(playerID: p.id, knownName: p.name)
                .environment(store)
                .environment(online)
        }
        .navigationDestination(isPresented: $talking) {
            SellerTalkPage(model: model, listing: listing, picture: picture, onClose: { talking = false })
                .environment(store)
                .environment(online)
                .mbPhoneStyle(PhoneApp.marketplace.look)
        }
    }

    @ViewBuilder private var title: some View {
        if listing.mine {
            MarketPageTitle(title: "You ask " + store.dealMoney(listing.price, code: listing.currency),
                            line: "Posted " + PlayerTradeWords.ago(listing.postedAt, now: now) + ", "
                                + Figures.counted(PlayerDealClock.listingDaysLeft(postedAt: listing.postedAt, now: now), "day", "days") + " left", mark: .real)
        } else if let d = listing.openDeal {
            if d.status == "discussing", let special = d.specialPrice {
                MarketPageTitle(title: "Yours for " + store.dealMoney(special, code: d.currency),
                                line: "Only for you. " + RealTimeWords.daysLeft(PlayerTradeWords.toAnswer(d, now: now)) + " to answer", mark: .real, tone: MB.caution)
            } else {
                MarketPageTitle(title: sellerFirst + (d.kind == "offer" ? " has your offer" : " has your request"),
                                line: sellerFirst + " has " + RealTimeWords.days(PlayerTradeWords.toAnswer(d, now: now)) + " to answer", mark: .real)
            }
        } else {
            MarketPageTitle(title: sellerFirst + " asks " + store.dealMoney(listing.price, code: listing.currency),
                            line: "Posted " + PlayerTradeWords.ago(listing.postedAt, now: now), mark: .real)
        }
    }

    private var sellerRow: some View {
        var parts: [String] = ["Selling this."]
        let status: String = listing.sellerOnline ? "online now" : ListingFormat.lastSeen(listing.sellerLastSeen, online: false)
        parts.append(listing.sellerLevel.map { "Level \($0), " + String(status.prefix(1)).lowercased() + String(status.dropFirst()) } ?? status)
        let face = PlayerFaceName(id: listing.sellerID, name: listing.sellerName, colour: listing.avatarColour)
        return Button {
            MBHaptics.play(.tick)
            profile = MarketSellerPick(id: listing.sellerID, name: listing.sellerName)
        } label: {
            person(face, title: listing.sellerName, line: parts.joined(separator: " "))
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("mk-seller-card")
    }

    private func offerRow(_ d: MarketDeal) -> some View {
        Button {
            MBHaptics.play(.tick)
            onDeal(d)
        } label: {
            person(PlayerFaceName(id: d.otherID, name: d.otherName, colour: nil), title: d.otherName + " offers " + store.dealMoney(d.price, code: d.currency),
                   line: RealTimeWords.daysLeft(PlayerTradeWords.toAnswer(d, now: now)) + " to answer")
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("mk-own-offer")
    }

    private func person(_ face: PlayerFaceName, title: String, line: String) -> some View {
        HStack(spacing: MB.Space.m) {
            PlayerFace(identity: face.identity, size: 44)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).marketType(15, 600).fixedSize(horizontal: false, vertical: true)
                Text(line).marketType(13, 400, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: MB.Space.s)
            MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var moneyLine: some View {
        if listing.mine {
            let asked: Double = store.dealAmount(listing.price, code: listing.currency)
            MarketLine(label: "You get if it sells at your price", value: store.unitPrice(asked - (store.engine?.marketSaleFee(on: asked) ?? 0)))
        } else if let d = listing.openDeal {
            if d.status == "discussing" {
                MarketLine(label: "Held from your offer", value: store.unitPrice(store.dealShare(d).held))
            } else {
                MarketLine(label: d.kind == "offer" ? "You offered" : "You pay", value: store.dealMoney(d.price, code: d.currency))
            }
        } else {
            MarketLine(label: "You have in the bank", value: store.unitPrice(store.engine?.state.cash ?? 0))
        }
    }

    @ViewBuilder private var buttons: some View {
        if listing.mine {
            if let offer {
                Button("Answer " + PlayerTradeWords.first(offer.otherName)) { onDeal(offer) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("mk-own-answer")
            }
            Button { askTakeDown() } label: { MarketBusyLabel(title: "Withdraw listing", busy: model.sending.contains(listing.id)) }
                .buttonStyle(MBNegativeButtonStyle(size: .large))
                .disabled(model.sending.contains(listing.id))
                .accessibilityIdentifier("mk-take-down-\(listing.id)")
        } else if let d = listing.openDeal {
            if d.status == "discussing" {
                let share = store.dealShare(d)
                MarketNote(text: "Say no thanks, and you get the " + store.unitPrice(share.held) + " back.")
                PlayerAcceptButton(model: model, deal: d, identifier: "mk-player-accept") { (r: PlayerBoughtReceipt) in receipt = r }
                Button { run("Not buying it.") { await model.answer(d, accept: false, store: store, online: online) } } label: {
                    MarketBusyLabel(title: "No thanks", busy: model.busy)
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .disabled(model.busy)
                .accessibilityIdentifier("mk-player-decline")
            } else {
                MarketNote(text: "The " + store.dealMoney(d.price, code: d.currency) + " is held until " + sellerFirst + " answers.\nIf " + sellerFirst + " says no, you get it back.")
                Button { run("Request withdrawn. Your money is back.") { await model.withdraw(d, store: store, online: online) } } label: {
                    MarketBusyLabel(title: "Withdraw request", busy: model.busy)
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .disabled(model.busy)
                .accessibilityIdentifier("mk-player-withdraw")
            }
        } else if listing.status == "active" {
            Button("Talk to " + listing.sellerName) {
                MBHaptics.play(.tick)
                talking = true
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("mk-player-talk")
        }
    }

    private func askTakeDown() {
        let l: PlayerListing = listing
        pending = PendingAction(title: "Withdraw listing", message: "The item goes back to your inventory. Open requests on it are closed and the money goes back to the buyers.", button: "Withdraw") {
            Task { @MainActor in
                switch await model.cancel(l, store: store, online: online) {
                case .refused(let why):
                    MBHaptics.play(.refuse)
                    store.show(why, tone: "bad")
                case .done:
                    store.show("Withdrawn. It is back in your inventory.", tone: "n")
                    onClose()
                case .answered:
                    break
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
                store.show(success, tone: "good")
            case .answered:
                break
            }
        }
    }
}

struct PlayerAcceptButton: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject var model: PlayerMarketModel
    var deal: MarketDeal
    var identifier: String
    var bought: (PlayerBoughtReceipt) -> Void

    var body: some View {
        let share = store.dealShare(deal)
        Button {
            buy(share)
        } label: {
            MarketBusyLabel(title: share.held > 0 ? "Buy it, pay " + store.unitPrice(share.more) + " more" : "Buy it for " + store.unitPrice(share.total), busy: model.busy)
        }
        .buttonStyle(MBPrimaryButtonStyle(size: .large))
        .disabled(model.busy)
        .accessibilityIdentifier(identifier)
    }

    private func buy(_ share: (held: Double, more: Double, total: Double)) {
        let d: MarketDeal = deal
        Task { @MainActor in
            switch await model.answer(d, accept: true, store: store, online: online) {
            case .refused(let why):
                MBHaptics.play(.refuse)
                store.show(why, tone: "bad")
            case .done:
                MBHaptics.play(.sealThud)
                bought(PlayerBoughtReceipt(title: d.title, seller: d.otherName, held: share.held, paid: share.more, total: share.total, reference: "MK-" + d.id))
            case .answered:
                break
            }
        }
    }
}
