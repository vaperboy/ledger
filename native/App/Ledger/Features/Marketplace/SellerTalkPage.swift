import SwiftUI
import GameCore
import Countries
import PlayerMarket
import Simulation

enum SellerTalkState: Equatable {
    case choose, offering, used, short

    static func of(offering: Bool, offerUsed: Bool, canPay: Bool) -> SellerTalkState {
        if offering && !offerUsed { return .offering }
        if !canPay { return .short }
        return offerUsed ? .used : .choose
    }
}

struct MarketBubble: View {
    let label: String
    let figure: String
    var mine = false
    var face: PlayerFaceName? = nil
    @Environment(\.mbPalette) private var palette

    var body: some View {
        HStack(alignment: .bottom, spacing: MB.Space.s) {
            if mine { Spacer(minLength: MB.Space.xxl) }
            if let face, !mine { PlayerFace(identity: face.identity, size: 30) }
            VStack(alignment: .leading, spacing: 0) {
                Text(label).marketType(13, 400, MB.inkSoft)
                Text(figure).marketType(22, 700).monospacedDigit()
            }
            .padding(.horizontal, MB.Space.l)
            .padding(.vertical, MB.Space.s)
            .background(RoundedRectangle(cornerRadius: palette.look.radii.photo, style: .continuous).fill(mine ? palette.look.selected : palette.surface))
            if !mine { Spacer(minLength: MB.Space.xxl) }
        }
        .accessibilityElement(children: .combine)
    }
}

struct SellerTalkPage: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.mbPalette) private var palette
    @Environment(\.dynamicTypeSize) private var type
    @ObservedObject var model: PlayerMarketModel
    let listing: PlayerListing
    var picture: ArtSource?
    var onClose: () -> Void

    @State private var offering = false
    @State private var share: Int?

    private static let shares: [Int] = [50, 60, 70, 80, 90]

    private var first: String { PlayerTradeWords.first(listing.sellerName) }
    private var cash: Double { store.engine?.state.cash ?? 0 }
    private var asked: Double { store.dealAmount(listing.price, code: listing.currency) }
    private var face: PlayerFaceName { PlayerFaceName(id: listing.sellerID, name: listing.sellerName, colour: listing.avatarColour) }

    private func price(_ percent: Int) -> Double { (listing.price * Double(percent) / 100).rounded() }
    private func amount(_ percent: Int) -> Double { store.dealAmount(price(percent), code: listing.currency) }

    private var state: SellerTalkState { SellerTalkState.of(offering: offering, offerUsed: listing.offerUsed, canPay: cash >= asked) }

    var body: some View {
        MBScroll {
            MarketThingHead(source: picture, icon: .cart, title: listing.title, lines: PlayerTradeWords.detail(listing))
            title
            MarketBubble(label: first + " asks", figure: store.unitPrice(asked), face: face)
            if state == .used, let d = listing.myDeal, d.kind == "offer" {
                MarketBubble(label: "You offered", figure: store.dealMoney(d.price, code: d.currency), mine: true)
                if d.status == "declined" { MarketBubble(label: first + " said", figure: "No", face: face) }
            }
            if state == .offering {
                if let share { MarketBubble(label: "You offer", figure: store.unitPrice(amount(share)), mine: true) }
                choices
                if let share { MarketLine(label: "Less than " + first + " asks", value: store.unitPrice(asked - amount(share))) }
            } else if state == .choose || state == .short {
                MarketLines {
                    MarketLine(label: "You have in the bank", value: store.unitPrice(cash))
                    if state == .choose { MarketLine(label: "Left if you buy it", value: store.unitPrice(cash - asked)) }
                }
            }
        }
        .marketBottom { buttons }
        .marketReportable(ContentAuthor(kind: .player, ref: listing.sellerID, name: listing.sellerName, about: listing.title))
        .marketScreen(title: "Talk to " + first)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mk-talk")
    }

    @ViewBuilder private var title: some View {
        switch state {
        case .choose: MarketPageTitle(title: "Buy it, or offer less", line: first + " has " + RealTimeWords.days(PlayerDealClock.answerDays) + " to answer.")
        case .offering: MarketPageTitle(title: "How much do you offer?", line: "You can make one offer, so pick well.")
        case .used: MarketPageTitle(title: "You can still buy it", line: "You have already made your one offer.")
        case .short: MarketPageTitle(title: listing.offerUsed ? "You cannot buy it now" : "You can offer less", line: "The full price is more than you have.")
        }
    }

    private var choices: some View {
        VStack(spacing: MB.Space.s) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.xs), count: type.isAccessibilitySize ? 2 : Self.shares.count), spacing: MB.Space.xs) {
                ForEach(Self.shares, id: \.self) { (p: Int) in choice(p) }
            }
            MarketNote(text: amount(Self.shares.last ?? 90) > cash ? "You have " + store.unitPrice(cash) + ". The pale ones cost more." : "Part of the price " + first + " asks.")
        }
    }

    private func choice(_ percent: Int) -> some View {
        let on: Bool = share == percent
        let can: Bool = amount(percent) <= cash
        return Button {
            MBHaptics.play(.select)
            share = percent
        } label: {
            VStack(spacing: 0) {
                Text(Figures.percentPoints(Double(percent), decimals: 0)).marketType(15, 700)
                Text(store.unitPrice(amount(percent))).marketType(11, 400, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.5)
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.row)
            .background(RoundedRectangle(cornerRadius: palette.look.radii.control, style: .continuous).fill(on ? palette.look.selected : palette.well))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .disabled(!can)
        .opacity(can ? 1 : 0.4)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("mk-offer-\(percent)")
    }

    @ViewBuilder private var buttons: some View {
        if state == .offering {
            held
            Button { sendOffer() } label: { MarketBusyLabel(title: "Send offer", busy: model.busy) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(share == nil || model.busy)
                .accessibilityIdentifier("mk-player-send")
        } else if state == .short {
            if !listing.offerUsed {
                Button("Make an offer") { offering = true }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("mk-player-offer")
            }
            Button("Buy now for " + store.unitPrice(asked)) {}
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .disabled(true)
                .accessibilityIdentifier("mk-player-buy")
        } else {
            held
            MBConfirmButton(title: "Buy now for " + store.unitPrice(asked), doneTitle: "Sent", identifier: "mk-player-buy", awaits: true, action: { await buy() })
            if state == .choose {
                Button("Make an offer") { offering = true }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("mk-player-offer")
            }
        }
    }

    private var held: some View {
        MarketNote(text: "Your money is held until " + first + " answers.\nIf " + first + " says no, you get it back.")
    }

    @MainActor private func buy() async -> Bool {
        finish(await model.buy(listing, store: store, online: online), "Request sent. \(store.unitPrice(asked)) is held until \(listing.sellerName) answers.")
    }

    private func sendOffer() {
        guard let share else { return }
        let value: Double = price(share)
        let shown: String = store.unitPrice(amount(share))
        Task { @MainActor in
            _ = finish(await model.offer(listing, price: value, store: store, online: online), "Offer sent. \(shown) is held until \(listing.sellerName) answers.")
        }
    }

    private func finish(_ result: MarketWrite, _ success: String) -> Bool {
        switch result {
        case .refused(let why):
            MBHaptics.play(.refuse)
            store.show(why, tone: "bad")
            return false
        case .done:
            store.show(success, tone: "good")
        case .answered:
            break
        }
        onClose()
        return true
    }
}
