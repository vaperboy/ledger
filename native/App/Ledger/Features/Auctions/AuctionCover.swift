import SwiftUI
import Simulation

enum AuctionPicture {
    static func card(_ item: ArtifactItem) -> CardDef? { CardCatalog.def(forItem: item.id) ?? CardCatalog.def(item.defID) }

    static func art(_ item: ArtifactItem) -> ArtSource? {
        ArtLibrary.catalogueSource(.artifact, card(item)?.id ?? item.defID)
    }

    static func backdrop(_ item: ArtifactItem) -> ArtSource? {
        let collection: String = ArtifactCatalog.def(item.defID)?.collection ?? ""
        let base: String = String(collection.prefix { $0 != "." })
        return ArtAsset.source("collection." + base) ?? ArtAsset.source("collection.archive")
    }
}

struct AuctionCover: View {
    var item: ArtifactItem

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            ZStack {
                if let card = AuctionPicture.card(item) {
                    cardCover(card, geo.size)
                } else {
                    pieceCover(geo.size)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .accessibilityHidden(true)
    }

    private func cardCover(_ card: CardDef, _ size: CGSize) -> some View {
        ZStack {
            ArtImage(source: AuctionPicture.art(item), size: size, shape: .rounded(0)) {
                CardFace(def: card, radius: 0, live: false)
            }
            if !card.logo.isEmpty {
                MBSymbolView(card.logo, size: min(size.width, size.height) * 0.28, weight: .semibold)
                    .foregroundStyle(MB.glint.opacity(0.92))
                    .mbDrop(0.5, radius: 4, y: 1)
            }
        }
    }

    private func pieceCover(_ size: CGSize) -> some View {
        let side: CGFloat = min(size.width, size.height) * 0.9
        return ZStack {
            BrandPhoto(source: AuctionPicture.backdrop(item), size: size, icon: .diamond)
            MB.scrim.opacity(0.35)
            ArtImage(source: AuctionPicture.art(item), size: CGSize(width: side, height: side), contentMode: .fit, shape: .rounded(0)) {
                MBIconView(.diamond, size: side * 0.4, color: MB.glint)
            }
            .mbDrop(0.6, radius: 8, y: 4)
        }
    }
}
