import Foundation
import GameCore
import PlayerMarket

enum MarketFiller {
    static let owner = OwnerRef.player("cp-market")
}

extension GameState {
    mutating func applyMarketOutcome(_ outcome: MarketOutcome, world: inout MarketWorld, soldCompanyID: Int? = nil) {
        leases = outcome.state.leases
        world.market = outcome.state
        world.market.leases = []
        var arrivals: [AssetRef: Int] = [:]
        for case .deliveryScheduled(var delivery) in outcome.effects {
            delivery.exchangeRate = exchangeRate(from: delivery.fromCountryCode)
            for asset in delivery.assets { arrivals[asset] = delivery.arrivesOnDay }
            world.deliveries.append(delivery)
            if delivery.buyer == playerOwner, !delivery.assets.isEmpty { books.add("oth", CentRounding.cents(delivery.shippingCost)) }
        }
        for effect in outcome.effects {
            switch effect {
            case .money(let move):
                applyMarketMove(move, world: &world)
                bookMarketMove(move)
            case .goodsTransferred(let transfer):
                if transfer.from != MarketFiller.owner {
                    let cost = takeMarketStock(owner: transfer.from, good: transfer.good, quantity: transfer.quantity, countryCode: transfer.countryCode)
                    if transfer.from == playerOwner { books.add("cogs", cost) }
                }
            case .assetsTransferred(let transfer):
                if transfer.from == playerOwner { books.add("cogs", transfer.assets.reduce(0) { $0 + marketAssetValue($1) }) }
                moveMarketAssets(transfer, arrivals: arrivals, soldCompanyID: soldCompanyID)
            case .notice(let notice):
                world.addNotices([notice])
                tellPlayerAboutMarket(notice)
            case .deliveryScheduled, .leaseStarted, .leaseChanged, .leaseEnded, .loansRetained:
                break
            }
        }
    }

    mutating func bookMarketMove(_ move: MoneyMove) {
        let amount = CentRounding.cents(move.amount)
        if move.to == playerOwner {
            books.add("rev", amount)
        }
        guard move.from == playerOwner else { return }
        switch move.category {
        case .rent: books.add("rent", amount)
        case .saleFee: books.add("oth", amount)
        case .purchase, .shipping: break
        }
    }

    private mutating func moveMarketAssets(_ transfer: AssetsTransfer, arrivals: [AssetRef: Int], soldCompanyID: Int?) {
        for ref in transfer.assets {
            guard holdings.contains(ref) else { continue }
            if ref.kind == .employmentContract, var person = people[ref.id] {
                person.employerID = 0
                people[ref.id] = person
            }
            for i in loans.indices where loans[i].security == ref { loans[i].security = nil }
            try? holdings.transfer(ref, to: transfer.to)
            if let day = arrivals[ref] { setBuildingDetail(ref, MarketHoldingDetail.arrival, .number(Double(day))) }
        }
        guard let soldCompanyID, let ci = companyIndex(soldCompanyID) else { return }
        let end = CompanyEnd(self, companies[ci], kind: .sold)
        clearEquipmentLines(of: soldCompanyID)
        removeMarketStock(ofBusiness: soldCompanyID)
        companies[ci].status = .sold
        companies[ci].end = end
        stats.companiesSold += 1
    }

    private mutating func tellPlayerAboutMarket(_ notice: MarketNotice) {
        guard notice.recipient == playerOwner else { return }
        switch notice.kind {
        case .sold: note("One of your marketplace listings sold.", tone: "good")
        case .listingExpired: note("A marketplace listing of yours expired.", tone: "n")
        case .rentMissed: note("A tenant missed the rent.", tone: "bad")
        case .leaseNoticeGiven: note("Notice was given on a lease.", tone: "n")
        case .leaseEnded: note("A lease ended.", tone: "n")
        case .evicted: note("A tenant was evicted.", tone: "n")
        case .leaseTransferred: note("A lease moved to a new party.", tone: "n")
        }
    }
}

enum MarketHoldingDetail {
    static let arrival = "arr"
    static let model = "mk"
    static let age = "yr"
}
