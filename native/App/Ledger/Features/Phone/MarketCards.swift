import SwiftUI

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
    var fresh = false
    var note = ""
    var photo: ArtSource? = nil
}

enum MarketPhoto {
    static func source(family: String, art: String, seed: String) -> ArtSource? {
        let key: String = art.isEmpty ? ListingFormat.photoKey(family, seed) : ArtLibrary.vehicleCell(art)
        return ArtLibrary.cellSource(.items, key) ?? ArtAsset.source(ListingFormat.photo(family))
    }
}

struct MarketCard: View {
    static let bandHeight: CGFloat = 104

    let tile: MarketTile
    let namespace: Namespace.ID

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
                        ArtImage(source: tile.photo, size: geo.size, shape: .rounded(0)) {
                            MBIconView(.cart, size: 24, color: MB.inkFaint)
                                .frame(width: geo.size.width, height: geo.size.height)
                        }
                    }
                }
                .clipped()
                .matchedGeometryEffect(id: "mk-photo-" + tile.id, in: namespace, isSource: true)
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
                    PlayerAvatar(colour: tile.colour, size: 24, seed: tile.initials)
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
