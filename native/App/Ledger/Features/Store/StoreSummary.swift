import Countries
import Foundation
import Simulation
import GameCore

struct OfferSummary: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case pass
        case passOpen
        case none
    }

    var kind: Kind = .none
    var title = ""
    var fact = ""
    var progress = 0.0
    var ready = 0
}

struct BundleSummary: Equatable, Sendable, Identifiable {
    var bundle: BoxBundle
    var title: String
    var fact: String
    var counter: String
    var back: String?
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

@MainActor
enum StoreSummary {
    @MainActor
    static func offer(session: StoreSession, season: SeasonModel, premium: Bool) -> OfferSummary {
        let pass: SeasonPass = season.pass
        let left: Int = pass.daysLeft(today: season.today)
        let title: String = "Season \(pass.seasonNumber) Pass"
        guard left > 0 else { return OfferSummary() }
        if premium {
            let ready: Int = pass.claimableCount(isPlus: true)
            let progress: Double = pass.isComplete ? 1 : (Double(pass.tier) + pass.tierProgress) / Double(SeasonPass.tierCount)
            let days: String = RealTimeWords.daysLeft(left)
            return OfferSummary(kind: .passOpen, title: title, fact: "Step \(pass.tier) of \(SeasonPass.tierCount). " + days, progress: progress, ready: ready)
        }
        return OfferSummary(kind: .pass, title: title, fact: RealTimeWords.daysLeft(left) + " in this season")
    }

    @MainActor
    static func bundles(session: StoreSession) -> [BundleSummary] {
        GoldStore.boxBundles.sorted { $0.price > $1.price }.map { (b: BoxBundle) -> BundleSummary in
            let limit: ServerStoreInfo.OfferLimit? = session.offerLimit("bundle", b.id)
            let closed: Bool = limit?.soldOut ?? false
            return BundleSummary(bundle: b, title: "\(b.count) \(b.kind.title)es", fact: "\(Figures.percentPoints(Double(b.savingPercent), decimals: 0)) less",
                                 counter: limit.map { (l: ServerStoreInfo.OfferLimit) -> String in "\(max(0, l.left)) of \(l.cap) left" } ?? "",
                                 back: closed ? limit?.back : nil)
        }
    }

    @MainActor
    static func money(session: StoreSession, ads: AdCoordinator) -> [MoneySummary] {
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
