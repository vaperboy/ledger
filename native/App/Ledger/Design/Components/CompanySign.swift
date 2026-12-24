import SwiftUI
import Simulation

struct CompanySign: View {
    var name: String
    var logoID: String
    var tradeID: String
    var hue: String
    var mark: String
    var style: SignStyle
    var lettering: SignLettering

    private static let gold: UInt32 = 0xD8B46A
    private static let goldInk: UInt32 = 0xF4E3B2

    var body: some View {
        let p: CompanyPalette = CompanyPalette.of(hue: hue, tradeID: tradeID)
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        HStack(spacing: MB.Space.m) {
            LogoTile(logoID: logoID, tradeID: tradeID, hue: hue, mark: mark, size: 44)
            words(p)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, minHeight: 104)
        .background { shape.fill(Color(hex: ground(p))) }
        .overlay { shape.strokeBorder(border(p), lineWidth: style == .board ? 4 : 1.5) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sign: " + name)
        .accessibilityIdentifier("company-sign-preview")
    }

    @ViewBuilder private func words(_ p: CompanyPalette) -> some View {
        let text = Text(name)
            .font(font)
            .foregroundStyle(Color(hex: ink(p)))
            .lineLimit(2)
            .minimumScaleFactor(0.5)
            .multilineTextAlignment(.center)
        if style == .neon {
            text
                .shadow(color: Color(hex: p.accent), radius: 6)
                .shadow(color: Color(hex: p.accent, opacity: 0.7), radius: 14)
        } else {
            text
        }
    }

    private var font: Font {
        switch lettering {
        case .clean: return MBFont.fixed(size: 26, weight: 700)
        case .classic: return MBFont.classic(size: 26)
        case .hand: return MBFont.hand(size: 26)
        }
    }

    private func ground(_ p: CompanyPalette) -> UInt32 {
        switch style {
        case .board: return p.bottom
        case .painted: return CompanyCrest.plateHex
        case .neon: return LookContrast.ground
        }
    }

    private func ink(_ p: CompanyPalette) -> UInt32 {
        switch style {
        case .board: return Self.goldInk
        case .painted: return p.bottom
        case .neon: return LookContrast.white
        }
    }

    private func border(_ p: CompanyPalette) -> Color {
        switch style {
        case .board: return Color(hex: Self.gold)
        case .painted: return Color(hex: p.top)
        case .neon: return Color(hex: p.accent)
        }
    }
}

struct CompanyLookPicture: View {
    var backdropID: String
    var tradeID: String
    var hue: String
    var height: CGFloat

    var body: some View {
        let p: CompanyPalette = CompanyPalette.of(hue: hue, tradeID: tradeID)
        ZStack {
            Color(hex: p.bottom)
            CompanyBackdrop(backdropID: backdropID, tradeID: tradeID)
            LinearGradient(colors: [.clear, Color(hex: p.ground)], startPoint: .center, endPoint: .bottom)
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
        .accessibilityHidden(true)
    }
}
