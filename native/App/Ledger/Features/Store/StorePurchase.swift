import Countries
import SwiftUI
import Simulation

enum GoldGood {
    case boxBundle(BoxBundle)
    case cosmetic(GoldCosmetic)
    case deal(StoreDeal)
    case limited(SeasonPick)
    case itemSet(ItemBundle)
    case starter(StarterPack)
    case service(String, Int)
    case username(Int)
    case moneyPack(MoneyPack)

    var price: Int {
        switch self {
        case .boxBundle(let b): return b.price
        case .cosmetic(let c): return StoreRotation.price(c) ?? 0
        case .deal(let d): return d.price
        case .limited(let p): return p.price
        case .itemSet(let b): return b.price
        case .starter(let s): return s.price
        case .service(_, let price): return price
        case .username(let price): return price
        case .moneyPack(let pack): return MoneyPacks.price(pack)
        }
    }

    var analyticsKind: String {
        switch self {
        case .boxBundle: return "boxes"
        case .cosmetic: return "cosmetic"
        case .deal: return "deal"
        case .limited: return "limited"
        case .itemSet: return "set"
        case .starter: return "starter"
        case .service: return "service"
        case .username: return "username"
        case .moneyPack: return "money"
        }
    }
}

struct GoldOffer {
    var title: String
    var effect: String
    var price: Int
    var icon: String
    var picture: Unlockable? = nil
}

enum GoldConfirmRule {
    static let largeAmount: Int = 500

    static func asks(price: Int, shownOnButton: Bool) -> Bool {
        !shownOnButton || price > largeAmount
    }
}

@MainActor
enum StorePurchase {
    private static var session: StoreSession { StoreSession.shared }

    static func offer(_ good: GoldGood) -> GoldOffer {
        switch good {
        case .boxBundle(let b):
            return GoldOffer(title: "Buy \(b.count) \(b.kind.title)es?",
                             effect: "Opens \(b.count) \(b.kind.title)es one by one now. \(Figures.percentPoints(Double(b.savingPercent), decimals: 0)) less than \(b.count) single boxes.",
                             price: b.price, icon: "art:" + BoxPicture.name(b.kind))
        case .cosmetic(let c):
            return GoldOffer(title: "Buy \(c.item.title)?", effect: "\(c.item.title) (\(c.rarity.title)). \(c.item.detail)", price: StoreRotation.price(c) ?? 0, icon: MBIcon.star.rawValue, picture: Unlockable(c))
        case .deal(let d):
            return GoldOffer(title: "Buy \(d.item.item.title)?", effect: "\(Figures.percentPoints(Double(d.percent), decimals: 0)) off, was \(d.basePrice) gold. \(d.item.item.detail)", price: d.price, icon: MBIcon.star.rawValue, picture: Unlockable(d.item))
        case .limited(let p):
            return GoldOffer(title: "Buy \(p.item.item.title)?", effect: "A season pick, on sale until the season ends. \(p.item.item.detail)", price: p.price, icon: MBIcon.star.rawValue, picture: Unlockable(p.item))
        case .itemSet(let b):
            return GoldOffer(title: "Buy the \(b.title.lowercased())?", effect: "\(b.items.map { $0.item.title }.joined(separator: ", ")). \(Figures.percentPoints(Double(b.percent), decimals: 0)) off, was \(b.singlesPrice) gold.", price: b.price, icon: MBIcon.star.rawValue, picture: b.items.first.map { (c: GoldCosmetic) -> Unlockable in Unlockable(c) })
        case .starter(let s):
            return GoldOffer(title: "Buy the starter pack?", effect: "\(boxText(s)). \(Figures.percentPoints(Double(s.percent), decimals: 0)) off, was \(s.singlesPrice) gold. One per player.", price: s.price, icon: s.boxes.first.map { (b: (kind: BoxKind, count: Int)) -> String in "art:" + BoxPicture.name(b.kind) } ?? MBIcon.gift.rawValue)
        case .service(let title, let price):
            return GoldOffer(title: title + "?", effect: "The wait is skipped.", price: price, icon: MBIcon.hourglass.rawValue)
        case .username(let price):
            return GoldOffer(title: "Change your username?", effect: "Your username changes. The old one is never given to anyone else.", price: price, icon: MBIcon.edit.rawValue)
        case .moneyPack(let pack):
            return GoldOffer(title: "Buy the \(pack.name) pack?", effect: "\(moneyText(pack)) goes into your account" + (pack.bonusPercent > 0 ? ", \(Figures.percentPoints(Double(pack.bonusPercent), decimals: 0)) more than the gold rate." : "."),
                             price: MoneyPacks.price(pack), icon: MBIcon.coinIn.rawValue)
        }
    }

    static func moneyText(_ pack: MoneyPack) -> String {
        session.money(Int((MoneyPacks.gameMoney(pack) * session.priceLevel).rounded()))
    }

    static func ask(offer: GoldOffer, pending: Binding<PendingAction?>, priceShown: Bool = false, onShort: @escaping (Int) -> Void, run: @escaping () -> Void) {
        guard offer.price > 0 else { return }
        if !session.adminPowers && session.available < offer.price { onShort(offer.price); return }
        guard GoldConfirmRule.asks(price: offer.price, shownOnButton: priceShown) else { run(); return }
        pending.wrappedValue = PendingAction(title: offer.title, message: offer.effect, button: "Buy",
                                             alwaysAsk: true, goldPrice: offer.price, tone: .investment, icon: offer.icon, picture: offer.picture, run: run)
    }

    static func ask(_ good: GoldGood, pending: Binding<PendingAction?>, priceShown: Bool = false, onShort: @escaping (Int) -> Void, begin: @escaping () -> Void = {}, then: @escaping (Bool) -> Void = { _ in }) {
        ask(offer: offer(good), pending: pending, priceShown: priceShown, onShort: onShort) {
            begin()
            Task {
                let done: Bool = await session.buy(good, paidBoxesAllowed: StoreGate.paidBoxesAllowed)
                then(done)
            }
        }
    }

    static func boxText(_ b: SeasonBundle) -> String {
        let named: String = b.boxes.map { "\($0.count) \($0.kind.title)\($0.count == 1 ? "" : "es")" }.joined(separator: " and ")
        guard !StoreGate.paidBoxesAllowed else { return named }
        let worth: Int = b.boxes.reduce(0) { $0 + $1.count * $1.kind.price }
        return StoreText.gold(worth) + " in place of " + named
    }

    static func boxText(_ s: StarterPack) -> String {
        s.boxes.map { "\($0.count) \($0.kind.title)\($0.count == 1 ? "" : "es")" }.joined(separator: " and ")
    }

    static func afterPopup(_ work: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(MBMotion.sheetOutSeconds * 1_000_000_000))
            work()
        }
    }

    static var bestPack: GoldPack? { GoldStore.packs.max { $0.gold < $1.gold } }
}

extension BoxKind {
    var blurb: String {
        switch self {
        case .free: return "A small gift: usually a cosmetic or an artifact, sometimes a little gold or cash."
        case .cabinet: return "Cosmetics, numbered artifacts you can sell for game money, and now and then a game money prize."
        case .grand: return "Better odds of rare and epic pieces, with bigger cash prizes. Gold prizes stay small."
        case .cardBasic: return "Profile cards and company cards, mostly plain colours. A rare animated card is possible but unlikely."
        case .cardPremium: return "A fair chance of rare and epic cards, and a real chance of an animated one."
        case .cardElite: return "The best odds of epic and legendary animated cards. Every card is numbered and can be sold at auction."
        case .elite: return "The best odds of any box: epic and legendary cosmetics are far more likely. Gold and cash only in the small rows."
        case .eventBasic:
            return "\(eventName): a few of the event's epic items at low odds, with the usual common and rare cosmetics. Only while the event lasts."
        case .eventPremium:
            return "\(eventName): more of the event's epic items and some of its legendary ones, at better odds. Only while the event lasts."
        case .eventElite:
            return "\(eventName): every epic and legendary item of the event at the best odds. Only while the event lasts."
        }
    }

    private var eventName: String { EventBoxes.box(self)?.setTitle ?? "This event" }
}
