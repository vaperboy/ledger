import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import LateGame
import Simulation

enum PlaceHolding {
    case empty
    case listedForRent(MarketListingRow)
    case rentedOut
    case business(Int, String)
    case listedForSale(MarketListingRow)

    @MainActor static func letting(_ ref: AssetRef, _ store: GameStore) -> PlaceHolding {
        if store.engine?.placeLease(ref) != nil { return .rentedOut }
        if let row = store.publishedListing(ref) { return .listedForRent(row) }
        if let row = store.engine?.myMarketListings().first(where: { $0.assets.contains(ref) }) { return .listedForSale(row) }
        return .empty
    }

    static func against(_ row: MarketListingRow) -> String {
        guard row.referencePrice > 0 else { return "" }
        let percent: Int = Int(((row.unitPrice / row.referencePrice - 1) * 100).rounded())
        if percent == 0 { return ", the market price" }
        return ", \(Figures.percentPoints(Double(abs(percent)), decimals: 0)) \(percent > 0 ? "above" : "below") the market"
    }
}

struct PlaceHoldingActions: View {
    var state: PlaceHolding
    @Environment(GameStore.self) private var store

    var body: some View {
        switch state {
        case .empty:
            EmptyView()
        case .listedForRent(let row):
            PublishedPlaceCard(row: row)
            hint("Want to sell it? Take it off the rent list in AirStay first.")
        case .rentedOut:
            main("See the lease", "premises-lease") { store.openApp(.airStay, request: .airStayLetting(0)) }
            hint("You can sell it when the lease is over.")
        case .business(_, let name):
            hint("To let it out or sell it, move \(name) out first.")
        case .listedForSale(let row):
            main("Open My listings", "premises-listings") { store.openApp(.marketplace, tab: .buy, request: .marketMode(.mine)) }
            hint("\(TradeWords.listingLife(days: row.daysLeft, realDays: row.realDaysLeft, onServer: false).text). Renew it or take it down there.")
        }
    }

    private func main(_ title: String, _ identifier: String, action: @escaping () -> Void) -> some View {
        Button(title) {
            MBHaptics.play(.tick)
            action()
        }
        .buttonStyle(BuildButtonStyle())
        .accessibilityIdentifier(identifier)
    }

    private func hint(_ text: String) -> some View {
        Text(text).mbFace(13, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PremisesPlace: Equatable {
    var item: PropertyItemRead
    var district: String
    var city: String

    static func find(_ ref: AssetRef, _ e: GameEngine) -> PremisesPlace? {
        for city in e.propertyMap().cities {
            for district in city.districts {
                if let item = district.items.first(where: { $0.ref == ref }) { return PremisesPlace(item: item, district: district.name, city: city.name) }
            }
        }
        return nil
    }
}

struct UnmappedPlacePage: View {
    var place: PremisesPlace
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    @State private var selling = false

    private var item: PropertyItemRead { place.item }
    private var noun: String { item.kind.title.lowercased() }

    private var current: PlaceHolding {
        let letting: PlaceHolding = PlaceHolding.letting(item.ref, store)
        if case .empty = letting {
            switch item.status {
            case .usedByBusiness(let name): return .business(store.engine?.state.holdings.record(item.ref)?.usedBy ?? 0, name)
            case .rentedOut: return .rentedOut
            default: return .empty
            }
        }
        return letting
    }

    var body: some View {
        let state: PlaceHolding = current
        VStack(alignment: .leading, spacing: MB.Space.m) {
            hero(state)
            headline(state)
            FrozenNotice(asset: item.ref)
            PlaceFacts(facts: facts)
                .padding(.vertical, MB.Space.s)
                .overlay(alignment: .top) { MBHairline() }
                .overlay(alignment: .bottom) { MBHairline() }
            rentLine
            actions(state)
            ContractRowsCard(source: .asset(item.ref))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheet(isPresented: $selling, title: "Sell the building", detent: .page) {
            TradeListingEditor(target: .property(item.ref), listed: {}).environment(store)
        }
    }

    private func hero(_ state: PlaceHolding) -> some View {
        PlaceHero(title: "Your \(noun)", subtitle: "\(item.title), \(place.city)") {
            PlaceArtLayer(key: .asset(item.ref)) {
                MBIconView(.storefront, size: MB.Icon.l, color: MB.inkSoft).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .overlay(alignment: .top) { tag(state).padding(.top, MB.Space.touch + MB.Space.xl) }
        }
    }

    @ViewBuilder private func tag(_ state: PlaceHolding) -> some View {
        switch state {
        case .listedForRent(let row): priceTag("For rent", store.buildMoney(row.unitPrice))
        case .listedForSale(let row): priceTag("For sale", store.buildMoney(row.unitPrice))
        case .empty, .rentedOut, .business: EmptyView()
        }
    }

    private func priceTag(_ title: String, _ price: String) -> some View {
        HStack(spacing: MB.Space.s) {
            Text(title).mbFace(14, 700, MB.ink)
            Text(price).mbFace(14, 800, MB.gain, .figure)
        }
        .padding(.horizontal, MB.Space.m)
        .padding(.vertical, MB.Space.s)
        .background(Capsule().fill(MBInk(MB.well)))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func headline(_ state: PlaceHolding) -> some View {
        switch state {
        case .empty:
            PlaceHeadline(title: "Your \(noun) is empty.", sentence: "It earns nothing until somebody rents it.")
        case .listedForRent(let row):
            PlaceHeadline(title: "Waiting for a tenant.", sentence: "You ask \(store.buildMoney(row.unitPrice)) a month. \(TradeWords.listingLife(days: row.daysLeft, realDays: row.realDaysLeft, onServer: false).text).")
        case .rentedOut:
            PlaceHeadline(title: "Your \(noun) is rented out.", sentence: "Somebody works here now, and pays you every month.")
        case .business(let id, let name):
            HStack(spacing: MB.Space.m) {
                if let e = store.engine, let company = e.state.company(id) {
                    let look: BusinessLook = BusinessLook.of(e, company)
                    LogoTile(logoID: look.logo, tradeID: company.type, hue: look.banner, mark: "", size: 48)
                }
                PlaceHeadline(title: "\(name) works here.", sentence: "You own the \(noun), so it pays no rent.")
            }
        case .listedForSale(let row):
            PlaceHeadline(title: "Your \(noun) is for sale.", sentence: "You ask \(store.buildMoney(row.unitPrice))\(PlaceHolding.against(row)).")
        }
    }

    private var facts: [PlaceFact] {
        var out: [PlaceFact] = [PlaceFact(value: place.district, label: "the district")]
        if item.sizeM2 > 0 { out.append(PlaceFact(value: BuildText.size(item.sizeM2), label: "floor space")) }
        out.append(PlaceFact(value: store.buildMoney(item.value), label: "worth now"))
        return out
    }

    private var rentLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text("Rent coming in a month").mbFace(15, 500, MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Text(store.buildMoney(item.monthlyRent)).mbFace(16, 800, item.monthlyRent > 0 ? MB.gain : MB.ink, .figure)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func actions(_ state: PlaceHolding) -> some View {
        switch state {
        case .empty:
            if type.isAccessibilitySize {
                VStack(spacing: MB.Space.s) { letAndSell }
            } else {
                HStack(spacing: MB.Space.s) { letAndSell }
            }
        case .business(let id, let name):
            Button("Open \(name)") {
                MBHaptics.play(.tick)
                store.openCompany(id)
            }
            .buttonStyle(BuildButtonStyle())
            .accessibilityIdentifier("premises-open-business")
            PlaceHoldingActions(state: state)
        case .listedForRent, .rentedOut, .listedForSale:
            PlaceHoldingActions(state: state)
        }
    }

    @ViewBuilder private var letAndSell: some View {
        let frozen: Bool = store.engine?.frozenReason(item.ref) != nil
        Button("Let it out in AirStay") { store.openApp(.airStay, request: .airStayLetting(AirStayLettingsPage.placeFocus(item.ref.id))) }
            .buttonStyle(BuildButtonStyle())
            .disabled(frozen)
            .accessibilityIdentifier("premises-let")
        Button("Sell it") { selling = true }
            .buttonStyle(BuildButtonStyle(kind: .outline))
            .disabled(frozen)
            .accessibilityIdentifier("premises-sell")
    }
}
