import SwiftUI

struct ProductPicture: View {
    var keys: [String]
    var name: String
    var size: CGFloat = MBRowMetrics.slot

    private var box: RoundedRectangle { RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous) }

    var body: some View {
        ArtLoaded(source: ArtLibrary.productSource(keys), size: CGSize(width: size, height: size)) { phase in
            switch phase {
            case .image(let img):
                img.resizable().interpolation(.high).scaledToFill().frame(width: size, height: size).clipped()
                    .clipShape(box).overlay(box.strokeBorder(MB.hairStrong, lineWidth: 1))
            case .loading:
                ArtPlaceholder(shape: .rounded(0.22)).frame(width: size, height: size)
            case .missing:
                Text(ArtLibrary.initials(name)).mbText(.name, color: MB.brass)
                    .frame(width: size, height: size).mbFixedWell(radius: MB.Radius.slot)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
