import SwiftUI
import Property

enum FundingColours {
    static let government = Color(hex: 0x8FB4FF)
    static let plaqueInk = Color(hex: 0x3A2A0C)
    static let plaque = LinearGradient(colors: [Color(hex: 0xF1D592), Color(hex: 0xC89B45)], startPoint: .topLeading, endPoint: .bottomTrailing)

    static func medal(_ tier: CityFunderBadge.Tier) -> [Color] {
        switch tier {
        case .bronze: return [Color(hex: 0xD89A68), Color(hex: 0x8E5230)]
        case .silver: return [Color(hex: 0xE6EAF0), Color(hex: 0x8D97A6)]
        case .gold: return [Color(hex: 0xF7D77C), Color(hex: 0xB8862B)]
        }
    }
}

struct FunderMedal: View {
    var tier: CityFunderBadge.Tier
    var size: CGFloat = 36
    var earned = true

    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: FundingColours.medal(tier), startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().strokeBorder(Color.white.opacity(0.55), lineWidth: max(1, size * 0.05)).padding(size * 0.1)
            MBIconView(.building, size: size * 0.45, color: .white)
        }
        .frame(width: size, height: size)
        .opacity(earned ? 1 : 0.35)
        .accessibilityLabel(FundingWords.funderTitle(tier))
    }
}
