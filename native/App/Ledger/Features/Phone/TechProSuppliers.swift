import SwiftUI
import GameCore
import Businesses

struct TechTile: View {
    let tile: TechTileSummary
    let action: () -> Void

    private static let pictureHeight: CGFloat = 66

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                picture
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(tile.name).mbText(.name).lineLimit(2).multilineTextAlignment(.leading)
                    Text(tile.priceLine).mbText(.rowFigure, color: tile.deal > 0 ? MB.loss : nil).lineLimit(1).minimumScaleFactor(0.7)
                }
                .padding(MB.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .mbCard(lift: .flat)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("tp-tile-\(tile.id)")
    }

    private var picture: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: MB.Radius.card, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: MB.Radius.card, style: .continuous)
        return Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: Self.pictureHeight)
            .overlay {
                GeometryReader { geo in
                    ArtImage(source: tile.photo, size: CGSize(width: geo.size.width, height: Self.pictureHeight), shape: .rounded(0)) {
                        MBIconView(tile.icon, size: 24, color: MB.brass)
                            .frame(width: geo.size.width, height: Self.pictureHeight)
                            .background(MB.well)
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                MBStatusPill(text: tile.status.text, state: tile.status.state, overPicture: true).padding(MB.Space.s)
            }
            .overlay(alignment: .topLeading) {
                if tile.deal > 0 { MBPill(text: "\u{2212}\(tile.deal)%", direction: .down).padding(MB.Space.s) }
            }
            .clipShape(shape)
    }
}
