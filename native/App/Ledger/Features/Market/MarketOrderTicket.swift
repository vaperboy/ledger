import SwiftUI

enum MarketOrderKind: Hashable, Identifiable {
    case buyAsset(assetID: String?)
    case sellPosition(positionID: String)
    case exchange(instrumentID: String)
    case live(listingID: String)
    case fundCommit(offerID: String)
    case fundSale(fundID: Int)

    var id: String {
        switch self {
        case .buyAsset(let a): return "buy." + (a ?? "none")
        case .sellPosition(let p): return "sell." + p
        case .exchange(let i): return "xch." + i
        case .live(let l): return "live." + l
        case .fundCommit(let o): return "commit." + o
        case .fundSale(let f): return "fundsale.\(f)"
        }
    }

    var title: String {
        switch self {
        case .buyAsset: return "Buy"
        case .sellPosition: return "Sell"
        case .exchange, .live: return "Order"
        case .fundCommit: return "Commit to a fund"
        case .fundSale: return "Sell a fund stake"
        }
    }
}

struct MarketOrderTicket: View {
    var kind: MarketOrderKind

    var body: some View {
        switch kind {
        case .buyAsset(let a): MarketTradeFlow(side: .buy, assetID: a, owner: .player, positionID: nil)
        case .sellPosition(let p): MarketTradeFlow(side: .sell, assetID: nil, owner: nil, positionID: p)
        case .fundCommit(let o): FundCommitSheet(offerID: o)
        case .fundSale(let f): FundSellSheet(fundID: f)
        case .exchange, .live: EmptyView()
        }
    }
}
