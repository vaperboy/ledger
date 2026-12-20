import Countries
import Foundation
import Simulation

struct OfferSummary: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case pass
        case passOpen
        case bundle
        case none
    }

    var kind: Kind = .none
    var title = ""
    var fact = ""
    var art = ""
    var bundle: BoxBundle? = nil
    var back: String? = nil
    var ends: Date? = nil
    var progress = 0.0
    var ready = 0
}

struct BundleSummary: Equatable, Sendable, Identifiable {
    var bundle: BoxBundle
    var title: String
    var fact: String
    var counter: String
    var back: String?
    var wide: Bool
    var id: String { bundle.id }
}

struct MoneySummary: Equatable, Sendable, Identifiable {
    var id: String
    var pack: MoneyPack
    var isFree: Bool
    var name: String
    var fact: String
    var counter: String
    var tag: String?
    var back: String?
    var open: Bool
}

struct StoreSummary: ScreenSummary {
    var offer = OfferSummary()
    var stock: [BoxKind] = []
    var boxes: [BoxKind] = []
    var eventBoxes: [EventBox] = []
    var eventEnds: Date? = nil
    var bundles: [BundleSummary] = []
    var money: [MoneySummary] = []
    var cardPacks: [BoxKind] = []
    var firstPurchaseOpen = false
    var paidBoxesAllowed = false

    @MainActor
    static func make(session: StoreSession, season: SeasonModel, purchases: PurchaseManager, ads: AdCoordinator, premium: Bool, paidBoxesAllowed: Bool) -> StoreSummary {
        _ = purchases.catalogLoaded
        var out = StoreSummary()
        out.paidBoxesAllowed = paidBoxesAllowed
        out.firstPurchaseOpen = !session.state.firstPurchaseDone
        out.stock = BoxKind.allCases.filter { session.state.count($0) > 0 && (!$0.isPaid || paidBoxesAllowed) }
        out.boxes = BoxKind.standard.filter { $0.isPaid }
        out.cardPacks = BoxKind.cardPacks
        out.eventBoxes = session.eventBoxes
        out.eventEnds = session.eventBoxes.isEmpty ? nil : session.eventsEnd
        out.offer = offer(session: session, season: season, premium: premium)
        out.bundles = bundles(session: session)
        out.money = money(session: session, ads: ads)
        return out
    }

    @MainActor
    private static func offer(session: StoreSession, season: SeasonModel, premium: Bool) -> OfferSummary {
        let pass: SeasonPass = season.pass
        let left: Int = pass.daysLeft(today: season.today)
        let title: String = "Season \(pass.seasonNumber) Pass"
        if left > 0 {
            let ends: Date? = Calendar.current.date(byAdding: .day, value: max(1, left), to: Calendar.current.startOfDay(for: Date()))
            if premium {
                let ready: Int = pass.claimableCount(isPlus: true)
                let progress: Double = pass.isComplete ? 1 : (Double(pass.tier) + pass.tierProgress) / Double(SeasonPass.tierCount)
                let days: String = left == 1 ? "1 day left" : "\(left) days left"
                return OfferSummary(kind: .passOpen, title: title, fact: "Tier \(pass.tier) of \(SeasonPass.tierCount) \u{00B7} " + days, art: "offer.battlepass", ends: ends, progress: progress, ready: ready)
            }
            return OfferSummary(kind: .pass, title: title, fact: "One season. Nothing renews.", art: "offer.battlepass", ends: ends)
        }
        guard let b = session.featuredBundle else { return OfferSummary() }
        let limit: ServerStoreInfo.OfferLimit? = session.offerLimit("bundle", b.id)
        let closed: Bool = limit?.soldOut ?? false
        return OfferSummary(kind: .bundle, title: "\(b.count) \(b.kind.title) boxes", fact: "\(Figures.percentPoints(Double(b.savingPercent), decimals: 0)) off", art: b.offerArt, bundle: b,
                            back: closed ? limit?.back : nil, ends: closed ? nil : limit?.resets)
    }

    @MainActor
    private static func bundles(session: StoreSession) -> [BundleSummary] {
        let featured: String? = session.featuredBundle?.id
        let rest: [BoxBundle] = GoldStore.boxBundles.filter { $0.id != featured }.sorted { $0.price > $1.price }
        let hasLead: Bool = rest.count % 2 == 1
        return rest.enumerated().map { (i: Int, b: BoxBundle) -> BundleSummary in
            let limit: ServerStoreInfo.OfferLimit? = session.offerLimit("bundle", b.id)
            let closed: Bool = limit?.soldOut ?? false
            return BundleSummary(bundle: b, title: "\(b.count) \(b.kind.title) boxes", fact: "\(Figures.percentPoints(Double(b.savingPercent), decimals: 0)) off",
                                 counter: limit.map { (l: ServerStoreInfo.OfferLimit) -> String in "\(max(0, l.left)) of \(l.cap) left" } ?? "",
                                 back: closed ? limit?.back : nil, wide: hasLead && i == 0)
        }
    }

    @MainActor
    private static func money(session: StoreSession, ads: AdCoordinator) -> [MoneySummary] {
        let cash: Bool = session.canSellForCash
        var out: [MoneySummary] = []
        if ads.showsFreePack {
            let pack: MoneyPack = MoneyPacks.free
            let left: Int = ads.freeMoneyLeft
            out.append(MoneySummary(id: pack.id, pack: pack, isFree: true, name: "Free pack", fact: cash ? StorePurchase.moneyText(pack) : "",
                                    counter: "\(left) of \(MoneyPacks.freePerDay) left", tag: "Watch an ad", back: nil,
                                    open: cash && ads.canOfferFreeMoney && left > 0))
        }
        for pack in MoneyPacks.packs {
            let limit: ServerStoreInfo.OfferLimit? = session.offerLimit("money", pack.id)
            let closed: Bool = limit?.soldOut ?? false
            out.append(MoneySummary(id: pack.id, pack: pack, isFree: false, name: pack.name, fact: cash ? StorePurchase.moneyText(pack) : "",
                                    counter: limit.map { (l: ServerStoreInfo.OfferLimit) -> String in "\(max(0, l.left)) of \(l.cap) left" } ?? "",
                                    tag: pack.bonusPercent > 0 ? "\(Figures.percentChange(Double(pack.bonusPercent) / 100, decimals: 0))" : nil, back: closed ? limit?.back : nil,
                                    open: cash && !closed))
        }
        return out
    }
}
