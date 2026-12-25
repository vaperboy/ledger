import SwiftUI
import Countries
import Businesses
import PlayerMarket

enum MarketPhoto {
    static let goodProducts: [String: [String]] = SupplierArt.all

    static func good(_ id: String, name: String) -> ArtSource? {
        return ArtLibrary.productSource(goodProducts[id] ?? ProductArt.keys(tradeID: "", name: name, brand: ""))
    }

    static func source(listing: MarketListing) -> ArtSource? {
        if listing.kind == .goods { return good(listing.family, name: listing.title) }
        let key: String = ArtAsset.exists(ArtAsset.equipment(listing.family, trade: listing.tradeID)) ? "" : (ArtLibrary.itemKey(group: "", familyKey: listing.family, seed: listing.id) ?? "")
        return ArtLibrary.cellSource(.items, key) ?? ArtAsset.source(ArtAsset.equipment(listing.family, trade: listing.tradeID))
    }

    static func source(family: String, art: String, seed: String) -> ArtSource? {
        let key: String = art.isEmpty ? ListingFormat.photoKey(family, seed) : ArtLibrary.vehicleCell(art)
        return ArtLibrary.cellSource(.items, key) ?? ArtAsset.source(ListingFormat.photo(family))
    }

    private static let fallbackCells: [String: [String]] = [
        "car": ["car_compact", "car_estate", "car_suv", "car_luxury"], "van": ["van_l", "van_box", "truck_s", "truck_h", "pickup"],
        "plane": ["plane_s"], "boat": ["ship_s", "ship_l", "ferry"],
        "equipment": ["handyman_tool_kit", "construction", "factory", "kiosk_counter", "restaurant", "hardware"],
    ]

    private static let luxuryFallback: [String] = ["watches-1", "watches-2", "jewellery-1", "art-1", "yachtjet-1", "homes-2"]

    static func player(kind: String, family: String, ref: String, seed: String, title: String = "") -> ArtSource? {
        for id in [ref, family] where Luxury.item(id) != nil {
            if let found = ArtLibrary.luxurySource(itemID: id) { return found }
        }
        if kind == "luxury" {
            for id in [ref, family] where !id.isEmpty {
                if let found = ArtLibrary.luxurySource(itemID: id) { return found }
            }
            return ArtLibrary.cellSource(.luxury, luxuryFallback[Int(ArtLibrary.stableHash(seed) % UInt64(luxuryFallback.count))])
        }
        if let model = MarketModelPictures.cell(kind: kind, title: title), let found = ArtLibrary.cellSource(.items, model) { return found }
        let group: String = ["car", "van", "plane", "boat"].contains(kind) ? "vehicle" : ""
        for name in [family, ref, family.lowercased()] where !name.isEmpty {
            let wholeKind: Bool = (kind == "boat" || kind == "plane") && name.lowercased() == kind
            if !wholeKind, let found = ArtAsset.source(ArtAsset.equipment(name)) { return found }
            if let key = ArtLibrary.itemKey(group: group, familyKey: name, seed: seed), let found = ArtLibrary.cellSource(.items, key) { return found }
            if let direct = ArtLibrary.cellSource(.items, name) { return direct }
        }
        let pool: [String] = fallbackCells[kind] ?? fallbackCells["equipment"] ?? []
        guard !pool.isEmpty else { return nil }
        return ArtLibrary.cellSource(.items, pool[Int(ArtLibrary.stableHash(seed) % UInt64(pool.count))])
    }

    static func engineEquipment(family: String, trade: String = "", isVehicle: Bool, seed: String, title: String = "") -> ArtSource? {
        if isVehicle, let model = MarketModelPictures.named(title), let found = ArtLibrary.cellSource(.items, model) { return found }
        if !trade.isEmpty, let own = ArtAsset.source(ArtAsset.equipment(family, trade: trade)) { return own }
        return source(family: family, art: "", seed: seed) ?? player(kind: isVehicle ? "van" : "equipment", family: "", ref: "", seed: seed)
    }

    static func business(seed: String) -> ArtSource? {
        let variant: Int = 1 + Int(ArtLibrary.stableHash(seed) % 12)
        return ArtLibrary.premisesSource(ArtLibrary.premisesKey(kind: "shop", squareMetres: nil, variant: variant))
    }
}

struct MarketCard: View {
    @Environment(\.mbPalette) private var palette
    let item: MarketItem

    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Color.clear
                .aspectRatio(167.0 / 122.0, contentMode: .fit)
                .overlay { GeometryReader { (geo: GeometryProxy) in PlaceArtLayer(key: item.place) { BrandPhoto(source: item.photo, size: geo.size, icon: MarketCard.icon(item.category), iconSize: 40) } } }
                .clipShape(RoundedRectangle(cornerRadius: palette.look.radii.photo, style: .continuous))
                .overlay(alignment: .topLeading) { badge.padding(MB.Space.s) }
                .padding(.bottom, MB.Space.snug)
            Text(item.title).marketType(15, 600).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Text(item.mine ? "You" : item.seller).marketType(13, 400, MB.inkSoft).lineLimit(1)
            MarketPriceTag(price: store.unitPrice(item.amount), usual: item.off > 0 ? store.unitPrice(item.usual) : nil)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(item.subline)
    }

    @ViewBuilder private var badge: some View {
        if item.off > 0 {
            Text("\u{2212}" + Figures.percentPoints(Double(item.off), decimals: 0))
                .marketType(12, 700, MB.glint)
                .padding(.horizontal, MB.Space.s)
                .padding(.vertical, MB.Space.xxs)
                .background(Capsule().fill(palette.look.loss))
                .accessibilityLabel(item.tag ?? "")
        } else if let tag = item.tag {
            MBPhotoTag(text: tag)
        }
    }

    static func icon(_ category: MarketCategory) -> MBIcon {
        switch category {
        case .materials: return .cart
        case .machines: return .wrench
        case .vehicles: return .truck
        case .places: return .building
        case .businesses: return .storefront
        case .luxury: return .diamond
        case .homes: return .building
        case .looks: return .tag
        }
    }
}

struct MarketPriceTag: View {
    let price: String
    var usual: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
            Text(price).marketType(16, 700).mbOneLine(shrinkTo: 0.6)
            if let usual {
                Text(usual).marketType(13, 400, MB.inkSoft).strikethrough().mbOneLine(shrinkTo: 0.6)
                    .accessibilityLabel("Usually " + usual)
            }
        }
    }
}
