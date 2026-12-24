import SwiftUI
import GameCore
import PlayerMarket
import Simulation

enum GroupAddDestination: String, Identifiable, Hashable {
    case newCompany, market, friend
    var id: String { rawValue }
    var route: NavRoute? {
        switch self {
        case .newCompany: return .newCompany
        case .market, .friend: return nil
        }
    }
}

struct GroupGrowSummary: ScreenSummary {
    var forSale: Int

    static func make(_ e: GameEngine) -> GroupGrowSummary {
        let rows: [MarketListingRow] = e.marketListings(kind: .wholeBusiness, countryCode: e.state.homeCountryCode)
        return GroupGrowSummary(forSale: rows.filter { (r: MarketListingRow) -> Bool in !r.isMine && r.sellerKind == .player }.count)
    }

    static func buyLine(_ forSale: Int) -> String {
        switch forSale {
        case 0: return "See what players are selling"
        case 1: return "1 for sale by a player today"
        default: return "\(forSale) for sale by players today"
        }
    }
}

struct GroupGrowPage: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    var onPick: (GroupAddDestination) -> Void
    @State private var partnersOpen = false

    var body: some View {
        let sum: GroupGrowSummary? = store.summary("groupGrow") { (e: GameEngine) -> GroupGrowSummary in GroupGrowSummary.make(e) }
        MBTaskPage(title: "Grow the group", subtitle: store.engine?.groupName ?? "") {
            GroupAddMenu(onPick: { (d: GroupAddDestination) in
                if d == .friend { partnersOpen = true } else { onPick(d) }
            }, forSale: sum?.forSale ?? 0)
        }
        .navigationDestination(isPresented: $partnersOpen) { PartnersPage().environment(store).environment(online) }
    }
}

struct GroupAddMenu: View {
    var onPick: (GroupAddDestination) -> Void
    var only: [GroupAddDestination] = [.newCompany, .market, .friend]
    var forSale: Int = 0
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(spacing: MB.Space.m) {
            if only.contains(.newCompany) {
                tile(.newCompany, kind: "shop", metres: 100, base: 0xC9674A, title: "Start a new company", line: "Any trade. Own name or a known brand", id: "group-add-company")
            }
            if only.contains(.market) {
                tile(.market, kind: "hotel", metres: 500, base: 0xC08A3E, title: "Buy a company", line: GroupGrowSummary.buyLine(forSale), id: "group-add-buy")
            }
            if only.contains(.friend) {
                tile(.friend, kind: "industrial", metres: 500, base: 0x4E8A68, title: "Open with a friend", line: "Share cost, profit and votes", id: "group-add-friend")
            }
        }
    }

    private func tile(_ d: GroupAddDestination, kind: String, metres: Double, base: UInt32, title: String, line: String, id: String) -> some View {
        Button { MBHaptics.play(.tick); onPick(d) } label: {
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text(title).mbText(.storyTitle, color: TradeTint.ink)
                    Text(line).mbText(.body, color: TradeTint.soft)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                if !type.isAccessibilitySize {
                    MBArt(TradeArt.hero(tradeID: "", premisesKind: kind, squareMetres: metres, companyID: 0))
                        .frame(width: 112, height: 128)
                        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                        .accessibilityHidden(true)
                }
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, minHeight: 164, alignment: .leading)
            .background(TradeTint.pale(base).color)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle(scale: 0.98))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}
