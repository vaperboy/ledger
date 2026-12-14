import SwiftUI
import Businesses
import PlayerMarket

struct MarketTile: Equatable, Identifiable, Sendable {
    var id: String
    var title: String
    var kindLine: String
    var online: Bool? = nil
    var amount: Double
    var currencyCode: String
    var detailLine: String
    var seller: String
    var initials: String
    var colour: Int
    var isGovernment = false
    var fresh = false
    var note = ""
    var photo: ArtSource? = nil
}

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
}

struct MarketCard: View {
    static let bandHeight: CGFloat = 104

    let tile: MarketTile

    @Environment(GameStore.self) private var store
    @Environment(\.mbAccent) private var accent

    private var status: (text: String, state: MBStatusPill.State)? {
        guard let online = tile.online else { return nil }
        return online ? (text: "Online", state: .live) : (text: "Offline", state: .closed)
    }

    var body: some View {
        let currency = MBReceiptMoney.currency(tile.currencyCode, store)
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: Self.bandHeight)
                .overlay {
                    GeometryReader { geo in
                        BrandPhoto(source: tile.photo, size: geo.size, icon: .cart, iconSize: 24)
                    }
                }
                .clipped()
                .overlay { MBPictureBand(art: nil, kind: tile.kindLine, status: status, height: Self.bandHeight) }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                if let currency {
                    MBMoney(amount: tile.amount, currency: currency, role: .cardFigure, kind: .cost)
                }
                Text(tile.title).mbText(.name).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if !tile.detailLine.isEmpty {
                    Text(tile.detailLine).mbText(.caption).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                HStack(alignment: .top, spacing: MB.Space.xs) {
                    if tile.isGovernment {
                        MBIconView(.building, size: 20, color: MB.brass).frame(width: 24, height: 24)
                    } else {
                        PlayerAvatar(colour: tile.colour, size: 24, seed: tile.initials)
                    }
                    Text(tile.seller).mbText(.caption, color: MB.ink).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                if !tile.note.isEmpty {
                    Text(tile.note).mbText(.caption, color: MB.caution).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .mbCard(lift: .flat)
        .overlay(alignment: .bottom) { Rectangle().fill(accent.color).frame(height: 2) }
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
        .overlay(alignment: .topLeading) {
            if tile.fresh { MBNewDot().padding(MB.Space.s) }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
    }
}
