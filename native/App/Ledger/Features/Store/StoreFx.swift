import SwiftUI
import Simulation

struct BoxArt: View {
    var kind: BoxKind
    var size: CGFloat = 84

    var body: some View {
        ArtLoaded(source: StoreArt.source(BoxPicture.name(kind)), size: CGSize(width: size * 1.1, height: size * 1.1)) { phase in
            switch phase {
            case .image(let picture): picture.resizable().scaledToFit().frame(width: size * 1.1, height: size * 1.1).accessibilityHidden(true)
            case .loading: ArtPlaceholder(shape: .rounded(0.22)).frame(width: size * 1.1, height: size * 1.1)
            case .missing: BoxDrawing(kind: kind, size: size)
            }
        }
    }
}

private struct BoxDrawing: View {
    var kind: BoxKind
    var size: CGFloat = 84

    private var colors: [Color] { kind.drawingColors }

    var body: some View {
        let w: CGFloat = size
        ZStack {
            RoundedRectangle(cornerRadius: w * 0.1, style: .continuous)
                .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                .frame(width: w, height: w * 0.62)
                .offset(y: w * 0.14)
            RoundedRectangle(cornerRadius: w * 0.1, style: .continuous)
                .fill(LinearGradient(colors: [colors[0].opacity(0.95), colors[0].opacity(0.7)], startPoint: .top, endPoint: .bottom))
                .frame(width: w * 1.04, height: w * 0.3)
                .offset(y: -w * 0.18)
            Rectangle().fill(MB.brassHi.opacity(0.85)).frame(width: w * 0.14, height: w * 0.62).offset(y: w * 0.14)
            MBSymbolView("diamond.fill", size: w * 0.2).foregroundStyle(MB.brassInk.opacity(0.85)).offset(y: w * 0.02)
        }
        .frame(width: w * 1.04, height: w * 0.95)
        .mbGlow(colors[0].opacity(0.35), radius: 12, y: 4)
        .accessibilityHidden(true)
    }
}
