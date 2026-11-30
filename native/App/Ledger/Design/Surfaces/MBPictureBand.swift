import SwiftUI

/// The picture along the top of a picture card: warm graded, melting into the card, with a kind line and an optional status.
struct MBPictureBand: View {
    let art: MBArtKey?
    let kind: String
    var status: (text: String, state: MBStatusPill.State)? = nil
    let height: CGFloat

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: MB.Radius.card, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: MB.Radius.card, style: .continuous)
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay {
                if let art {
                    MBArt(art, contentMode: .fill)
                        .saturation(0.9)
                        .brightness(-0.18)
                        .colorMultiply(Color(hex: 0xFFF1DC))
                        .mask(
                            LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.35), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
                        )
                }
            }
            .overlay {
                LinearGradient(stops: [
                    .init(color: MB.ground.opacity(0.10), location: 0),
                    .init(color: .clear, location: 0.4),
                    .init(color: MB.pictureShade, location: 1),
                ], startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) {
                Text(kind)
                    .mbText(.overline, color: MB.inkOnPicture)
                    .shadow(color: Color.black.opacity(0.9), radius: 3)
                    .lineLimit(1)
                    .padding(.leading, 14)
                    .padding(.bottom, 13)
            }
            .overlay(alignment: .topTrailing) {
                if let status {
                    MBStatusPill(text: status.text, state: status.state, overPicture: true).padding(9)
                }
            }
            .clipShape(shape)
            .accessibilityElement(children: .combine)
    }
}
