import SwiftUI
import Businesses
import PlayerMarket

enum MarketPhoto {
    static let goodProducts: [String: [String]] = [
        "grain": ["wheat_and_barley_tonne"], "malt": ["wheat_and_barley_tonne"], "grapes": ["fresh_fruit_and_vegetables"],
        "olives": ["fresh_fruit_and_vegetables"], "milk": ["milk_and_dairy_1_000_litres"], "cheese": ["dairy_and_eggs"],
        "logs": ["timber_and_sheet_materials"], "timber": ["timber_and_sheet_materials"], "cocoa": ["tea_and_hot_chocolate"],
        "chocolate": ["tea_and_hot_chocolate"], "bread": ["bread_rolls"], "flour": ["bread_rolls"], "beer": ["beer_wine_and_spirits"],
        "wine": ["wine"], "fabric": ["clothing_and_goods_range"], "cotton": ["clothing_and_goods_range"], "clothes": ["everyday_clothing"],
        "furniture": ["furniture.classic"], "steel": ["fixings_and_ironmongery"], "ironOre": ["fixings_and_ironmongery"],
        "livestock": ["meat_and_fish_counter"], "meat": ["seasonal_meat"], "salmon": ["whole_fresh_salmon"], "soap": ["eco_cleaning_products"],
        "medsupplies": ["dental_products"], "paper": ["newspapers_and_magazines"], "fuel": ["premium_fuel_grade"], "car": ["cardealer.everyday_range"],
        "van": ["vans_and_light_commercials"], "truck": ["trucking.standard_run"], "legal": ["legal_templates_pack"], "accounting": ["annual_accounts_and_tax"],
        "marketing": ["event_marketing"], "tempstaff": ["temp_staffing"], "guards": ["guarding_contract"], "power": ["power.standard_supply"],
    ]

    static func source(listing: MarketListing) -> ArtSource? {
        if listing.kind == .goods {
            return ArtLibrary.productSource(goodProducts[listing.family] ?? ProductArt.keys(tradeID: "", name: listing.title, brand: ""))
        }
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

    static func player(kind: String, family: String, ref: String, seed: String) -> ArtSource? {
        if kind == "luxury" {
            for id in [ref, family] where !id.isEmpty {
                if let found = ArtLibrary.luxurySource(itemID: id) { return found }
            }
            return ArtLibrary.cellSource(.luxury, luxuryFallback[Int(ArtLibrary.stableHash(seed) % UInt64(luxuryFallback.count))])
        }
        for name in [family, ref, family.lowercased()] where !name.isEmpty {
            if let found = ArtAsset.source(ArtAsset.equipment(name)) { return found }
            if let key = ArtLibrary.itemKey(group: "", familyKey: name, seed: seed), let found = ArtLibrary.cellSource(.items, key) { return found }
            if let direct = ArtLibrary.cellSource(.items, name) { return direct }
        }
        let pool: [String] = fallbackCells[kind] ?? fallbackCells["equipment"] ?? []
        guard !pool.isEmpty else { return nil }
        return ArtLibrary.cellSource(.items, pool[Int(ArtLibrary.stableHash(seed) % UInt64(pool.count))])
    }

    static func engineEquipment(family: String, isVehicle: Bool, seed: String) -> ArtSource? {
        source(family: family, art: "", seed: seed) ?? player(kind: isVehicle ? "van" : "equipment", family: "", ref: "", seed: seed)
    }

    static func business(seed: String) -> ArtSource? {
        let variant: Int = 1 + Int(ArtLibrary.stableHash(seed) % 12)
        return ArtLibrary.premisesSource(ArtLibrary.premisesKey(kind: "shop", squareMetres: nil, variant: variant))
    }
}

struct MarketCard: View {
    let item: MarketItem

    @Environment(GameStore.self) private var store

    private static let square: CGFloat = 1

    private var chipColour: Color { item.inStock ? MB.gain : MB.inkSoft }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Color.clear
                .aspectRatio(Self.square, contentMode: .fit)
                .overlay { GeometryReader { geo in BrandPhoto(source: item.photo, size: geo.size, icon: MarketCard.icon(item.category), iconSize: 40) } }
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(item.mine ? MB.brass : MB.hair, lineWidth: item.mine ? MB.Stroke.rim : MB.Stroke.hair))
                .overlay(alignment: .topLeading) {
                    if item.mine { MarketYourListingTag().padding(MB.Space.s) }
                }
            Text(item.title).mbText(.name).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Text(store.unitPrice(item.amount)).mbText(.cardFigure, color: MB.inkBright)
            Text(item.whereLine).mbText(.caption, color: MB.inkSoft).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Text(item.chip).mbText(.micro, color: chipColour)
                .padding(.horizontal, MB.Space.s)
                .padding(.vertical, MB.Space.xxs)
                .background(Capsule().fill(item.inStock ? MB.gain.opacity(0.16) : MB.well))
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    static func icon(_ category: MarketCategory) -> MBIcon {
        switch category {
        case .machines: return .wrench
        case .vehicles: return .truck
        case .places: return .building
        case .businesses: return .storefront
        case .luxury: return .diamond
        }
    }
}

struct MarketYourListingTag: View {
    var body: some View {
        Text("Your listing")
            .mbText(.micro, color: MB.ground)
            .padding(.horizontal, MB.Space.s)
            .padding(.vertical, MB.Space.xxs)
            .background(Capsule().fill(MB.brass))
    }
}
