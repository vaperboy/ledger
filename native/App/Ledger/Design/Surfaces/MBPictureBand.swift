import SwiftUI

struct MBPictureBand: View {
    let art: MBArtKey?
    let kind: String
    var status: (text: String, state: MBStatusPill.State)? = nil
    let height: CGFloat
    var captionInset: CGFloat = 14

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
                        .accessibilityHidden(true)
                }
            }
            .overlay {
                LinearGradient(stops: [
                    .init(color: MB.ground.opacity(0.10), location: 0),
                    .init(color: .clear, location: 0.4),
                    .init(color: MB.pictureShade, location: 1),
                ], startPoint: .top, endPoint: .bottom)
                .accessibilityHidden(true)
            }
            .overlay(alignment: .bottomLeading) {
                if !kind.isEmpty {
                    Text(kind)
                        .mbText(.overline, color: MB.ink)
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(MB.picturePlate, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .padding(.leading, captionInset - 6)
                        .padding(.bottom, 11)
                }
            }
            .overlay(alignment: .topTrailing) {
                if let status {
                    MBStatusPill(text: status.text, state: status.state, overPicture: true).padding(9)
                }
            }
            .clipShape(shape)
            .mbOverPicture()
    }
}
