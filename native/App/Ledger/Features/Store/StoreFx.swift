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

    private var colors: [Color] {
        switch kind {
        case .free: return [Color(hex: 0x7FC79B), Color(hex: 0x2F5A44)]
        case .cabinet: return [Color(hex: 0xD6B889), Color(hex: 0x7A5A2E)]
        case .grand: return [Color(hex: 0xB59AD6), Color(hex: 0x4B3470)]
        case .cardBasic: return [Color(hex: 0x8FB4C9), Color(hex: 0x2E4A5C)]
        case .cardPremium: return [Color(hex: 0xC9A0D6), Color(hex: 0x4A2E5C)]
        case .cardElite: return [Color(hex: 0xE6C463), Color(hex: 0x6B4E12)]
        case .elite: return [Color(hex: 0xF0CF6A), Color(hex: 0x3A2A08)]
        case .eventBasic, .eventPremium, .eventElite:
            let c: [UInt32] = EventBoxes.box(kind)?.colors ?? []
            return [Color(hex: c.first ?? 0xE5577A), Color(hex: c.count > 1 ? c[1] : 0x3A0F1E)]
        }
    }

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
            Image(systemName: "diamond.fill").font(.system(size: w * 0.2)).foregroundStyle(MB.brassInk.opacity(0.85)).offset(y: w * 0.02)
        }
        .frame(width: w * 1.04, height: w * 0.95)
        .shadow(color: colors[0].opacity(0.35), radius: 12, y: 4)
        .accessibilityHidden(true)
    }
}
